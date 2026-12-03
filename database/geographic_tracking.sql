begin;

create table public.delivery_tracking (
  delivery_id uuid primary key references public.deliveries on delete cascade,
  origin_lat double precision check (origin_lat between -90 and 90),
  origin_lng double precision check (origin_lng between -180 and 180),
  destination_lat double precision check (destination_lat between -90 and 90),
  destination_lng double precision check (destination_lng between -180 and 180),
  route_points jsonb,
  eta_at timestamptz,
  plan_updated_at timestamptz,
  latest_lat double precision check (latest_lat between -90 and 90),
  latest_lng double precision check (latest_lng between -180 and 180),
  accuracy_m double precision check (accuracy_m > 0 and accuracy_m <= 2000),
  captured_at timestamptz,
  received_at timestamptz,
  check ((origin_lat is null) = (origin_lng is null)),
  check ((destination_lat is null) = (destination_lng is null)),
  check ((latest_lat is null) = (latest_lng is null))
);

create table public.delivery_location_samples (
  delivery_id uuid not null references public.deliveries on delete cascade,
  recorded_by uuid not null references public.profiles,
  captured_at timestamptz not null,
  received_at timestamptz not null default now(),
  latitude double precision not null check (latitude between -90 and 90),
  longitude double precision not null check (longitude between -180 and 180),
  accuracy_m double precision not null check (accuracy_m > 0 and accuracy_m <= 2000),
  primary key (delivery_id, captured_at)
);

alter table public.delivery_tracking enable row level security;
alter table public.delivery_location_samples enable row level security;
revoke all on public.delivery_tracking,public.delivery_location_samples from public,anon,authenticated;
grant select on public.delivery_tracking to authenticated;

create policy delivery_tracking_read on public.delivery_tracking for select to authenticated using (
  exists (select 1 from public.deliveries d where d.id=delivery_id)
);

create function public.save_delivery_tracking_plan(
  p_delivery_id uuid,
  p_origin_lat double precision,p_origin_lng double precision,
  p_destination_lat double precision,p_destination_lng double precision,
  p_via jsonb default null,
  p_eta timestamptz default null,
  p_expected_updated_at timestamptz default null
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_delivery public.deliveries%rowtype;
  v_updated timestamptz;
  v_route jsonb;
begin
  if not exists(select 1 from public.profiles p where p.id=auth.uid()
    and p.role in ('despachante','supervisor') and p.is_active for share)
  then raise exception 'Somente a equipe operacional pode definir o plano'; end if;

  select * into v_delivery from public.deliveries where id=p_delivery_id for update;
  if not found then raise exception 'Entrega não encontrada'; end if;
  if v_delivery.status in ('entregue','cancelado') then raise exception 'Esta entrega já foi encerrada'; end if;

  select plan_updated_at into v_updated from public.delivery_tracking where delivery_id=p_delivery_id;
  if v_updated is distinct from p_expected_updated_at then
    raise exception 'O plano mudou. Atualize o mapa antes de salvar';
  end if;
  if ((p_origin_lat is null) <> (p_origin_lng is null))
    or ((p_destination_lat is null) <> (p_destination_lng is null))
    or p_origin_lat not between -90 and 90 or p_destination_lat not between -90 and 90
    or p_origin_lng not between -180 and 180 or p_destination_lng not between -180 and 180
  then raise exception 'Informe pares válidos de latitude e longitude'; end if;
  if p_eta is not null and (p_eta <= now() or p_eta > now()+interval '365 days'
    or v_delivery.mode='pombo_correio' or p_destination_lat is null)
  then raise exception 'A previsão exige um destino e um horário futuro em uma entrega operacional'; end if;

  if p_via is not null then
    if jsonb_typeof(p_via) <> 'array' or p_origin_lat is null or p_destination_lat is null then
      raise exception 'A rota planejada exige origem e destino';
    end if;
    if jsonb_array_length(p_via) > 200 then
      raise exception 'Informe no máximo 200 pontos de passagem';
    end if;
    if exists (
      select 1 from jsonb_array_elements(p_via) waypoint(p)
      where case
        when jsonb_typeof(waypoint.p) <> 'array' then true
        when jsonb_array_length(waypoint.p) <> 2 then true
        when jsonb_typeof(waypoint.p->0) <> 'number' or jsonb_typeof(waypoint.p->1) <> 'number' then true
        else (waypoint.p->>0)::numeric not between -90 and 90
          or (waypoint.p->>1)::numeric not between -180 and 180
      end
    ) then raise exception 'Revise as coordenadas da rota planejada'; end if;
    v_route := jsonb_build_array(jsonb_build_array(p_origin_lat,p_origin_lng)) || p_via ||
      jsonb_build_array(jsonb_build_array(p_destination_lat,p_destination_lng));
  end if;

  insert into public.delivery_tracking(delivery_id,origin_lat,origin_lng,destination_lat,destination_lng,
    route_points,eta_at,plan_updated_at)
  values(p_delivery_id,p_origin_lat,p_origin_lng,p_destination_lat,p_destination_lng,v_route,p_eta,clock_timestamp())
  on conflict(delivery_id) do update set
    origin_lat=excluded.origin_lat,origin_lng=excluded.origin_lng,
    destination_lat=excluded.destination_lat,destination_lng=excluded.destination_lng,
    route_points=excluded.route_points,eta_at=excluded.eta_at,plan_updated_at=excluded.plan_updated_at;
end;
$$;

create function public.record_delivery_location(
  p_delivery_id uuid,p_lat double precision,p_lng double precision,
  p_accuracy_m double precision,p_captured_at timestamptz
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_delivery public.deliveries%rowtype;
  v_last public.delivery_tracking%rowtype;
begin
  if not exists(select 1 from public.profiles p where p.id=v_actor and p.is_active
     and p.role in ('motorista','despachante','supervisor') for share)
  then raise exception 'Sem permissão para registrar localização'; end if;

  select * into v_delivery from public.deliveries
    where id=p_delivery_id and driver_id=v_actor for update;
  if not found then raise exception 'Somente o responsável atual pode registrar localização'; end if;
  if v_delivery.status in ('entregue','cancelado') then raise exception 'Esta entrega já foi encerrada'; end if;
  if v_delivery.mode='pombo_correio' then raise exception 'A modalidade demonstrativa não utiliza GPS'; end if;

  if p_lat is null or p_lng is null or p_accuracy_m is null
    or p_lat not between -90 and 90 or p_lng not between -180 and 180
    or p_accuracy_m <= 0 or p_accuracy_m > 2000
  then raise exception 'O dispositivo não forneceu uma localização válida'; end if;
  if p_captured_at is null or p_captured_at > now()+interval '30 seconds'
    or p_captured_at < now()-interval '2 minutes'
  then raise exception 'Capture uma localização atual com a data do dispositivo correta'; end if;

  if exists(select 1 from public.delivery_location_samples s where s.delivery_id=p_delivery_id
    and s.captured_at=p_captured_at and s.recorded_by=v_actor
    and s.latitude=p_lat and s.longitude=p_lng and s.accuracy_m=p_accuracy_m)
  then return; end if;

  select * into v_last from public.delivery_tracking where delivery_id=p_delivery_id;
  if p_captured_at <= v_last.captured_at then raise exception 'Já existe uma localização mais recente'; end if;
  if v_last.received_at > now()-interval '15 seconds' then
    raise exception 'Aguarde alguns segundos antes de enviar outra localização';
  end if;

  insert into public.delivery_location_samples(delivery_id,recorded_by,captured_at,latitude,longitude,accuracy_m)
  values(p_delivery_id,v_actor,p_captured_at,p_lat,p_lng,p_accuracy_m);
  insert into public.delivery_tracking(delivery_id,latest_lat,latest_lng,accuracy_m,captured_at,received_at)
    values(p_delivery_id,p_lat,p_lng,p_accuracy_m,p_captured_at,now())
    on conflict(delivery_id) do update set latest_lat=excluded.latest_lat,latest_lng=excluded.latest_lng,
      accuracy_m=excluded.accuracy_m,captured_at=excluded.captured_at,received_at=excluded.received_at;
end;
$$;

create function rota_private.clear_tracking_on_reassignment() returns trigger
language plpgsql set search_path = '' as $$
begin
  update public.delivery_tracking set latest_lat=null,latest_lng=null,accuracy_m=null,
    captured_at=null,received_at=null where delivery_id=new.id and captured_at is not null;
  return new;
end;
$$;
revoke execute on function rota_private.clear_tracking_on_reassignment() from public,anon,authenticated;
create trigger tracking_reassignment after update of driver_id on public.deliveries for each row
  when (old.driver_id is distinct from new.driver_id)
  execute function rota_private.clear_tracking_on_reassignment();

revoke execute on function public.save_delivery_tracking_plan(uuid,double precision,double precision,double precision,double precision,jsonb,timestamptz,timestamptz),
  public.record_delivery_location(uuid,double precision,double precision,double precision,timestamptz)
  from public,anon,authenticated;
grant execute on function public.save_delivery_tracking_plan(uuid,double precision,double precision,double precision,double precision,jsonb,timestamptz,timestamptz),
  public.record_delivery_location(uuid,double precision,double precision,double precision,timestamptz)
  to authenticated;

do $$
begin
  if exists(select 1 from pg_publication where pubname='supabase_realtime' and not puballtables)
    and not exists(select 1 from pg_publication_tables where pubname='supabase_realtime'
      and schemaname='public' and tablename='delivery_tracking')
  then alter publication supabase_realtime add table public.delivery_tracking; end if;
end;
$$;

commit;

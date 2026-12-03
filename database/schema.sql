create table public.profiles (
  id uuid primary key references auth.users on delete cascade,
  name text not null check (char_length(name) between 2 and 80),
  role text not null default 'motorista' check (role in ('motorista','despachante','supervisor','cliente'))
);
create function public.create_profile() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles(id,name) values (new.id, case when char_length(trim(new.raw_user_meta_data->>'name')) between 2 and 80 then trim(new.raw_user_meta_data->>'name') else 'Motorista' end);
  return new;
end $$;
revoke execute on function public.create_profile() from public;
create trigger rota_profile after insert on auth.users for each row execute function public.create_profile();

create table public.deliveries (
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null references public.profiles,
  destination text not null check (char_length(trim(destination)) between 3 and 180),
  vehicle text not null check (char_length(trim(vehicle)) between 2 and 30),
  due_at timestamptz not null,
  status text not null default 'pendente' check (status in ('pendente','carregado','em_rota','entregue','cancelado')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index on public.deliveries(driver_id,due_at);
create table public.delivery_events (
  id bigint generated always as identity primary key,
  delivery_id uuid not null references public.deliveries on delete cascade,
  actor uuid not null references public.profiles,
  kind text not null check (kind in ('criacao','situacao','ocorrencia')),
  status text,
  note text,
  occurred_at timestamptz not null default now()
);
create index on public.delivery_events(delivery_id,occurred_at desc,id desc);

alter table public.profiles enable row level security;
alter table public.deliveries enable row level security;
alter table public.delivery_events enable row level security;
revoke all on public.profiles, public.deliveries, public.delivery_events from anon, authenticated;
grant select on public.profiles, public.deliveries, public.delivery_events to authenticated;

create policy profile_read on public.profiles for select to authenticated using (id = (select auth.uid()));
create policy delivery_read on public.deliveries for select to authenticated using (
  driver_id = (select auth.uid()) or exists (
    select from public.profiles where id = (select auth.uid()) and role in ('despachante','supervisor','cliente')
  )
);
create policy event_read on public.delivery_events for select to authenticated using (
  exists (select from public.deliveries d where d.id = delivery_id)
);

create view public.delivery_overview with (security_invoker = true) as
select d.*, (d.due_at < now() and d.status not in ('entregue','cancelado')) as late
from public.deliveries d;
revoke all on public.delivery_overview from anon, authenticated;
grant select on public.delivery_overview to authenticated;

create function public.create_delivery(p_destination text,p_vehicle text,p_due_at timestamptz,p_driver_id uuid default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_actor uuid := auth.uid(); v_role text; v_id uuid;
begin
  select role into v_role from public.profiles where id=v_actor;
  if v_role is null or v_role = 'cliente' then raise exception 'Sem permissão para cadastrar entregas'; end if;
  if p_driver_id is not null and p_driver_id <> v_actor and v_role not in ('despachante','supervisor') then
    raise exception 'Sem permissão para atribuir entrega';
  end if;
  if p_due_at is null or p_due_at <= now() then raise exception 'O prazo precisa ser futuro'; end if;
  insert into public.deliveries(driver_id,destination,vehicle,due_at)
  values(coalesce(p_driver_id,v_actor),trim(p_destination),upper(trim(p_vehicle)),p_due_at) returning id into v_id;
  insert into public.delivery_events(delivery_id,actor,kind,status) values(v_id,v_actor,'criacao','pendente');
  return v_id;
end $$;

create function public.record_delivery_event(p_delivery_id uuid,p_status text default null,p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_actor uuid := auth.uid(); v_role text; v_delivery public.deliveries%rowtype;
begin
  select role into v_role from public.profiles where id=v_actor;
  select * into v_delivery from public.deliveries where id=p_delivery_id for update;
  if v_role is null or v_role = 'cliente' or v_delivery.id is null
     or (v_role = 'motorista' and v_delivery.driver_id <> v_actor) then
    raise exception 'Sem permissão para alterar esta entrega';
  end if;
  if v_delivery.status in ('entregue','cancelado') then raise exception 'Esta entrega já foi encerrada'; end if;
  if p_status is null then
    if p_note is null or char_length(trim(p_note)) not between 5 and 500 then
      raise exception 'Descreva a ocorrência com 5 a 500 caracteres';
    end if;
    insert into public.delivery_events(delivery_id,actor,kind,note) values(p_delivery_id,v_actor,'ocorrencia',trim(p_note));
    update public.deliveries set updated_at=now() where id=p_delivery_id;
  else
    if not ((v_delivery.status='pendente' and p_status='carregado')
      or (v_delivery.status='carregado' and p_status='em_rota')
      or (v_delivery.status='em_rota' and p_status='entregue')
      or (p_status='cancelado' and v_role in ('despachante','supervisor'))) then
      raise exception 'Mudança de situação inválida';
    end if;
    update public.deliveries set status=p_status,updated_at=now() where id=p_delivery_id;
    insert into public.delivery_events(delivery_id,actor,kind,status) values(p_delivery_id,v_actor,'situacao',p_status);
  end if;
end $$;
revoke execute on function public.create_delivery(text,text,timestamptz,uuid) from public, anon;
revoke execute on function public.record_delivery_event(uuid,text,text) from public, anon;
grant execute on function public.create_delivery(text,text,timestamptz,uuid) to authenticated;
grant execute on function public.record_delivery_event(uuid,text,text) to authenticated;

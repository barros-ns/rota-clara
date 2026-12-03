begin;

create domain public.transport_mode as text
  check (value in ('rodoviario','aereo','maritimo','ferroviario','pombo_correio'));

create table public.transport_requests (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references public.profiles,
  title text not null check (char_length(title) between 3 and 120),
  cargo text not null check (char_length(cargo) between 5 and 500),
  origin text not null check (char_length(origin) between 3 and 180),
  destination text not null check (char_length(destination) between 3 and 180),
  mode public.transport_mode not null,
  desired_at timestamptz not null,
  recipient text not null check (char_length(recipient) between 2 and 180),
  weight_kg numeric(12,3) check (weight_kg > 0),
  dimensions text check (char_length(dimensions) <= 100),
  observations text check (char_length(observations) <= 500),
  priority text not null check (priority in ('normal','alta')),
  status text not null default 'solicitada'
    check (status in ('solicitada','aprovada','rejeitada','cancelada')),
  revision integer not null default 1,
  created_at timestamptz not null default now()
);
create index transport_requests_client_idx on public.transport_requests(client_id, created_at desc);
create index transport_requests_status_idx on public.transport_requests(status, created_at desc);

create table public.request_events (
  id bigint generated always as identity primary key,
  request_id uuid not null references public.transport_requests,
  actor uuid not null references public.profiles,
  actor_name text not null,
  stage text not null check (stage in ('solicitada','editada','aprovada','rejeitada','cancelada')),
  note text,
  occurred_at timestamptz not null default now()
);
create index request_events_timeline_idx on public.request_events(request_id, id);

alter table public.transport_requests enable row level security;
alter table public.request_events enable row level security;
revoke all on public.transport_requests, public.request_events from public, anon, authenticated;
grant select on public.transport_requests, public.request_events to authenticated;

create policy request_read on public.transport_requests for select to authenticated using (
  exists (select 1 from public.profiles p where p.id = (select auth.uid())
    and p.is_active and (p.role in ('despachante','supervisor')
      or (p.role='cliente' and p.id=client_id)))
);
create policy request_event_read on public.request_events for select to authenticated using (
  exists (select 1 from public.transport_requests r where r.id=request_id)
);

alter table public.deliveries
  add column mode public.transport_mode not null default 'rodoviario',
  add column origin text check (char_length(origin) between 3 and 180),
  add column transport_operator text check (char_length(transport_operator) <= 120),
  add column request_id uuid unique references public.transport_requests,
  add column delivered_at timestamptz,
  add column deadline_at_delivery timestamptz;
alter table public.deliveries drop constraint deliveries_status_check;
alter table public.deliveries add constraint deliveries_status_check
  check (status in ('pendente','em_preparacao','carregado','em_rota','entregue','cancelado'));

alter table public.delivery_events add column actor_name text;
alter table public.delivery_events drop constraint delivery_events_kind_check;
alter table public.delivery_events add constraint delivery_events_kind_check
  check (kind in ('criacao','situacao','ocorrencia','reatribuicao',
    'solicitacao_enviada','solicitacao_aprovada'));

update public.delivery_events e set actor_name=p.name
  from public.profiles p where p.id=e.actor;
update public.deliveries d set delivered_at=(
  select min(e.occurred_at) from public.delivery_events e
  where e.delivery_id=d.id and e.kind='situacao' and e.status='entregue'
), deadline_at_delivery=d.due_at where d.status='entregue';

create function rota_private.snapshot_delivery_actor() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.actor_name is null then
    select p.name into new.actor_name from public.profiles p where p.id=new.actor;
  end if;
  return new;
end;
$$;
revoke execute on function rota_private.snapshot_delivery_actor() from public;
create trigger snapshot_delivery_actor before insert on public.delivery_events
  for each row execute function rota_private.snapshot_delivery_actor();

create or replace view public.delivery_overview with (security_invoker = true) as
select d.id, d.driver_id, d.destination, d.vehicle, d.due_at, d.status, d.created_at, d.updated_at,
  (d.due_at < now() and d.status not in ('entregue','cancelado')) as late,
  d.client_id, d.mode, d.origin, d.transport_operator, d.request_id, d.delivered_at,
  (d.delivered_at > d.deadline_at_delivery) as completed_late
from public.deliveries d;

create function public.create_modal_delivery(
  p_destination text, p_vehicle text, p_due_at timestamptz,
  p_mode public.transport_mode, p_origin text, p_operator text
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_id uuid;
begin
  if p_mode is null then raise exception 'Selecione uma modalidade'; end if;
  v_id := public.create_delivery(p_destination,p_vehicle,p_due_at);
  update public.deliveries set mode=p_mode, origin=nullif(trim(p_origin),''),
    transport_operator=nullif(trim(p_operator),'') where id=v_id;
  return v_id;
end;
$$;

create function public.save_transport_request(
  p_fields jsonb, p_id uuid default null, p_revision integer default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_name text;
  v_existing public.transport_requests%rowtype;
  v_data public.transport_requests%rowtype;
  v_id uuid;
begin
  select p.name into v_name from public.profiles p
    where p.id=v_actor and p.role='cliente' and p.is_active for share;
  if not found then raise exception 'Somente clientes ativos podem enviar solicitações'; end if;
  if p_id is not null then
    select * into v_existing from public.transport_requests
      where id=p_id and client_id=v_actor for update;
    if not found then raise exception 'Solicitação não encontrada'; end if;
    if v_existing.status <> 'solicitada' or v_existing.revision is distinct from p_revision then
      raise exception 'A solicitação mudou. Atualize a tela antes de editar';
    end if;
  end if;

  v_data := jsonb_populate_record(null::public.transport_requests,p_fields);
  if v_data.desired_at is null or v_data.desired_at <= now() then
    raise exception 'Informe um prazo desejado futuro';
  end if;
  if p_id is null then
    insert into public.transport_requests(client_id,title,cargo,origin,destination,mode,
      desired_at,recipient,weight_kg,dimensions,observations,priority)
    values(v_actor,trim(v_data.title),trim(v_data.cargo),trim(v_data.origin),
      trim(v_data.destination),v_data.mode,v_data.desired_at,trim(v_data.recipient),
      v_data.weight_kg,nullif(trim(v_data.dimensions),''),nullif(trim(v_data.observations),''),
      v_data.priority)
    returning id into v_id;
  else
    update public.transport_requests set title=trim(v_data.title),cargo=trim(v_data.cargo),
      origin=trim(v_data.origin),destination=trim(v_data.destination),mode=v_data.mode,
      desired_at=v_data.desired_at,recipient=trim(v_data.recipient),weight_kg=v_data.weight_kg,
      dimensions=nullif(trim(v_data.dimensions),''),
      observations=nullif(trim(v_data.observations),''),priority=v_data.priority,
      revision=revision+1 where id=p_id;
    v_id := p_id;
  end if;
  insert into public.request_events(request_id,actor,actor_name,stage)
    values(v_id,v_actor,v_name,case when p_id is null then 'solicitada' else 'editada' end);
  return v_id;
end;
$$;

create function public.request_transport_drivers()
returns table(id uuid, name text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.profiles p where p.id=auth.uid()
    and p.is_active and p.role in ('despachante','supervisor'))
  then raise exception 'Acesso restrito à equipe operacional'; end if;

  return query select p.id,p.name from public.profiles p
    where p.is_active and p.role='motorista' order by p.name,p.id;
end;
$$;

create function public.decide_transport_request(
  p_id uuid, p_revision integer, p_action text, p_note text default null,
  p_driver_id uuid default null, p_due_at timestamptz default null,
  p_vehicle text default null, p_operator text default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_role text;
  v_name text;
  v_request public.transport_requests%rowtype;
  v_submission public.request_events%rowtype;
  v_delivery uuid;
begin
  select p.role,p.name into v_role,v_name from public.profiles p
    where p.id=v_actor and p.is_active for share;
  if not found or p_action is null
    or not ((v_role in ('despachante','supervisor') and p_action in ('aprovada','rejeitada'))
         or (v_role='cliente' and p_action='cancelada'))
  then raise exception 'Sem permissão para decidir esta solicitação'; end if;

  select * into v_request from public.transport_requests where id=p_id for update;
  if not found or (v_role='cliente' and v_request.client_id <> v_actor) then
    raise exception 'Solicitação não encontrada';
  end if;
  if v_request.status <> 'solicitada' or v_request.revision is distinct from p_revision then
    raise exception 'A solicitação mudou. Atualize a tela antes de decidir';
  end if;
  if char_length(coalesce(trim(p_note),'')) > 500
    or (p_action='rejeitada' and char_length(coalesce(trim(p_note),'')) < 5)
  then raise exception 'Informe uma justificativa de 5 a 500 caracteres para rejeitar'; end if;

  if p_action='aprovada' then
    if p_due_at is null or p_due_at <= now() then raise exception 'Informe um prazo operacional futuro'; end if;
    if not exists (select 1 from public.profiles p where p.id=p_driver_id
      and p.role='motorista' and p.is_active for share)
    then raise exception 'Selecione um responsável ativo'; end if;
    if char_length(coalesce(trim(p_vehicle),'')) not between 2 and 30
    then raise exception 'Informe uma identificação de transporte de 2 a 30 caracteres'; end if;

    insert into public.deliveries(client_id,driver_id,request_id,destination,origin,mode,
      vehicle,transport_operator,due_at)
    values(v_request.client_id,p_driver_id,p_id,v_request.destination,v_request.origin,
      v_request.mode,upper(trim(p_vehicle)),nullif(trim(p_operator),''),p_due_at)
    returning id into v_delivery;

    select * into v_submission from public.request_events
      where request_id=p_id and stage='solicitada' order by id limit 1;
    insert into public.delivery_events(delivery_id,actor,actor_name,kind,status,note,occurred_at)
    values(v_delivery,v_submission.actor,v_submission.actor_name,'solicitacao_enviada',null,null,v_submission.occurred_at),
      (v_delivery,v_actor,v_name,'solicitacao_aprovada',null,nullif(trim(p_note),''),now()),
      (v_delivery,v_actor,v_name,'criacao','pendente',null,now());
  end if;

  update public.transport_requests set status=p_action,revision=revision+1 where id=p_id;
  insert into public.request_events(request_id,actor,actor_name,stage,note)
    values(p_id,v_actor,v_name,p_action,nullif(trim(p_note),''));
  return v_delivery;
end;
$$;

create or replace function public.record_delivery_event(p_delivery_id uuid,p_status text default null,p_note text default null)
returns void language plpgsql security definer set search_path = '' as $$
declare v_actor uuid := auth.uid(); v_role text; v_delivery public.deliveries%rowtype;
begin
  select role into v_role from public.profiles where id=v_actor and is_active for share;
  select * into v_delivery from public.deliveries where id=p_delivery_id for update;
  if v_role is null or v_role not in ('motorista','despachante','supervisor') or v_delivery.id is null
     or (v_role = 'motorista' and v_delivery.driver_id <> v_actor) then
    raise exception 'Sem permissão para alterar esta entrega';
  end if;
  if v_delivery.status in ('entregue','cancelado') then raise exception 'Esta entrega já foi encerrada'; end if;
  if char_length(coalesce(trim(p_note),'')) > 500 then raise exception 'A observação deve ter até 500 caracteres'; end if;
  if p_status is null then
    if p_note is null or char_length(trim(p_note)) not between 5 and 500 then
      raise exception 'Descreva a ocorrência com 5 a 500 caracteres';
    end if;
    insert into public.delivery_events(delivery_id,actor,kind,note) values(p_delivery_id,v_actor,'ocorrencia',trim(p_note));
    update public.deliveries set updated_at=now() where id=p_delivery_id;
  else
    if not ((v_delivery.status='pendente' and p_status='em_preparacao')
      or (v_delivery.status='pendente' and p_status='carregado' and v_delivery.request_id is null)
      or (v_delivery.status='em_preparacao' and p_status='carregado')
      or (v_delivery.status='carregado' and p_status='em_rota')
      or (v_delivery.status='em_rota' and p_status='entregue')
      or (p_status='cancelado' and v_role in ('despachante','supervisor'))) then
      raise exception 'Mudança de situação inválida';
    end if;
    update public.deliveries set status=p_status,updated_at=now(),
      delivered_at=case when p_status='entregue' then now() else null end,
      deadline_at_delivery=case when p_status='entregue' then v_delivery.due_at else null end
    where id=p_delivery_id;
    insert into public.delivery_events(delivery_id,actor,kind,status,note) values(p_delivery_id,v_actor,'situacao',p_status,nullif(trim(p_note),''));
  end if;
end $$;
revoke execute on function public.create_modal_delivery(text,text,timestamptz,public.transport_mode,text,text),
  public.save_transport_request(jsonb,uuid,integer), public.request_transport_drivers(),
  public.decide_transport_request(uuid,integer,text,text,uuid,timestamptz,text,text)
  from public, anon, authenticated;
grant execute on function public.create_modal_delivery(text,text,timestamptz,public.transport_mode,text,text),
  public.save_transport_request(jsonb,uuid,integer), public.request_transport_drivers(),
  public.decide_transport_request(uuid,integer,text,text,uuid,timestamptz,text,text)
  to authenticated;

commit;

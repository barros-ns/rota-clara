begin;

alter table public.profiles add column is_active boolean not null default true;
alter table public.profiles drop constraint profiles_role_check;
alter table public.profiles add constraint profiles_role_check
  check (role in ('motorista', 'despachante', 'supervisor', 'cliente', 'administrador'));

alter table public.deliveries add column client_id uuid references public.profiles on delete set null;
create index deliveries_client_idx on public.deliveries(client_id) where client_id is not null;

alter policy delivery_read on public.deliveries using (
  exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.is_active and (
      p.role in ('despachante', 'supervisor')
      or (p.role = 'motorista' and p.id = driver_id)
      or (p.role = 'cliente' and p.id = client_id)
    )
  )
);

create table public.admin_audit (
  id bigint generated always as identity primary key,
  actor_id uuid not null,
  target_id uuid not null,
  actor_name text not null,
  target_name text not null,
  previous_value jsonb not null,
  new_value jsonb not null,
  occurred_at timestamptz not null default now()
);
alter table public.admin_audit enable row level security;
revoke all on public.admin_audit from public, anon, authenticated;

create schema if not exists rota_private;
revoke all on schema rota_private from public, anon, authenticated;

create function rota_private.require_admin() returns uuid
language plpgsql security invoker set search_path = '' as $$
declare v_id uuid := auth.uid();
begin
  if not exists (
    select 1 from public.profiles p
    where p.id = v_id and p.role = 'administrador' and p.is_active
  ) then
    raise exception 'Acesso restrito a administradores ativos';
  end if;
  return v_id;
end;
$$;
revoke execute on function rota_private.require_admin() from public, anon, authenticated;

create function public.admin_users(
  p_search text default '', p_role text default null,
  p_active boolean default null, p_offset integer default 0
) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare v_search text := lower(trim(coalesce(p_search, '')));
begin
  perform rota_private.require_admin();
  if p_offset is null or p_offset < 0 then raise exception 'Página inválida'; end if;

  return jsonb_build_object(
    'users', coalesce((
      select jsonb_agg(to_jsonb(page) order by page.name, page.id)
      from (
        select p.id, p.name, p.role, p.is_active, u.email, u.created_at
        from public.profiles p join auth.users u on u.id = p.id
        where (p_role is null or p.role = p_role)
          and (p_active is null or p.is_active = p_active)
          and (strpos(lower(p.name), v_search) > 0
            or strpos(lower(coalesce(u.email, '')), v_search) > 0)
        order by p.name, p.id
        limit 26 offset p_offset
      ) page
    ), '[]'::jsonb),
    'counts', coalesce((
      select jsonb_object_agg(numbered.role, numbered.total)
      from (select p.role, count(*) as total from public.profiles p group by p.role) numbered
    ), '{}'::jsonb)
  );
end;
$$;

create function public.admin_audit_events(p_before bigint default null)
returns table (
  id bigint, actor_id uuid, target_id uuid, actor_name text, target_name text,
  previous_value jsonb, new_value jsonb, occurred_at timestamptz
)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform rota_private.require_admin();
  return query
    select a.id, a.actor_id, a.target_id, a.actor_name, a.target_name,
      a.previous_value, a.new_value, a.occurred_at
    from public.admin_audit a
    where p_before is null or a.id < p_before
    order by a.id desc limit 26;
end;
$$;

create function public.admin_set_access(
  p_user_id uuid, p_role text, p_active boolean,
  p_expected_role text, p_expected_active boolean
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid;
  v_actor_name text;
  v_target public.profiles%rowtype;
begin
  -- Serialize role changes so two simultaneous demotions cannot remove all admins.
  perform pg_advisory_xact_lock(90461, 1);
  v_actor := rota_private.require_admin();
  if p_active is null or p_role is null or p_role not in
    ('motorista', 'despachante', 'supervisor', 'cliente', 'administrador')
  then raise exception 'Selecione um cargo e uma situação válidos'; end if;

  select * into v_target from public.profiles where id = p_user_id for update;
  if not found then raise exception 'Usuário não encontrado'; end if;
  if v_target.role is distinct from p_expected_role
    or v_target.is_active is distinct from p_expected_active
  then raise exception 'O acesso já mudou. Atualize a lista e tente novamente'; end if;
  if v_target.role = p_role and v_target.is_active = p_active then return; end if;

  if v_target.is_active and v_target.role = 'administrador'
    and (not p_active or p_role <> 'administrador')
    and not exists (
      select 1 from public.profiles p
      where p.role = 'administrador' and p.is_active and p.id <> p_user_id
    )
  then raise exception 'Mantenha pelo menos um administrador ativo'; end if;

  select name into v_actor_name from public.profiles where id = v_actor;
  update public.profiles set role = p_role, is_active = p_active where id = p_user_id;
  insert into public.admin_audit (
    actor_id, target_id, actor_name, target_name, previous_value, new_value
  ) values (
    v_actor, p_user_id, v_actor_name, v_target.name,
    jsonb_build_object('role', v_target.role, 'is_active', v_target.is_active),
    jsonb_build_object('role', p_role, 'is_active', p_active)
  );
end;
$$;

revoke execute on function public.admin_users(text,text,boolean,integer),
  public.admin_audit_events(bigint), public.admin_set_access(uuid,text,boolean,text,boolean)
  from public, anon, authenticated;
grant execute on function public.admin_users(text,text,boolean,integer),
  public.admin_audit_events(bigint), public.admin_set_access(uuid,text,boolean,text,boolean)
  to authenticated;

create or replace function public.create_delivery(p_destination text,p_vehicle text,p_due_at timestamptz,p_driver_id uuid default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_actor uuid := auth.uid(); v_role text; v_id uuid;
begin
  select role into v_role from public.profiles where id=v_actor and is_active for share;
  if v_role is null or v_role not in ('motorista','despachante','supervisor') then raise exception 'Sem permissão para cadastrar entregas'; end if;
  if p_driver_id is not null and p_driver_id <> v_actor and v_role not in ('despachante','supervisor') then
    raise exception 'Sem permissão para atribuir entrega';
  end if;
  if p_driver_id is not null and p_driver_id <> v_actor and not exists (
    select 1 from public.profiles where id = p_driver_id and role = 'motorista' and is_active for share
  ) then raise exception 'Selecione um motorista ativo'; end if;
  if p_due_at is null or p_due_at <= now() then raise exception 'O prazo precisa ser futuro'; end if;
  insert into public.deliveries(driver_id,destination,vehicle,due_at)
  values(coalesce(p_driver_id,v_actor),trim(p_destination),upper(trim(p_vehicle)),p_due_at) returning id into v_id;
  insert into public.delivery_events(delivery_id,actor,kind,status) values(v_id,v_actor,'criacao','pendente');
  return v_id;
end $$;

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
create or replace function public.list_reassignment_drivers()
returns table(id uuid, name text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not exists (
    select from public.profiles p where p.id = auth.uid() and p.role = 'supervisor' and p.is_active
  ) then
    raise exception 'Somente supervisores podem consultar os motoristas disponíveis';
  end if;

  return query select p.id, p.name from public.profiles p
    where p.role = 'motorista' and p.is_active order by p.name, p.id;
end;
$$;

create or replace function public.reassign_delivery(
  p_delivery_id uuid, p_expected_driver_id uuid, p_driver_id uuid, p_reason text
)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid();
  v_actor_name text;
  v_previous_name text;
  v_next_name text;
  v_delivery public.deliveries%rowtype;
begin
  select name into v_actor_name from public.profiles
    where id = v_actor and role = 'supervisor' and is_active for share;
  if not found then raise exception 'Somente supervisores podem reatribuir entregas'; end if;
  if p_reason is null or char_length(trim(p_reason)) not between 5 and 500 then
    raise exception 'Informe um motivo de 5 a 500 caracteres';
  end if;

  select * into v_delivery from public.deliveries where id = p_delivery_id for update;
  if not found then raise exception 'Entrega não encontrada'; end if;
  if v_delivery.status in ('entregue','cancelado') then
    raise exception 'Esta entrega já foi encerrada';
  end if;
  if v_delivery.driver_id is distinct from p_expected_driver_id then
    raise exception 'O responsável mudou. Atualize a entrega e tente novamente';
  end if;
  if v_delivery.driver_id = p_driver_id then
    raise exception 'Selecione um motorista diferente do responsável atual';
  end if;

  select name into v_next_name from public.profiles
    where id = p_driver_id and role = 'motorista' and is_active for share;
  if not found then raise exception 'Selecione um motorista ativo'; end if;
  select name into v_previous_name from public.profiles where id = v_delivery.driver_id;

  update public.deliveries set driver_id = p_driver_id, updated_at = now()
    where id = p_delivery_id;
  insert into public.delivery_events (delivery_id, actor, kind, note)
    values (
      p_delivery_id, v_actor, 'reatribuicao',
      format(E'De %s para %s\nReatribuída por %s\nMotivo: %s',
        v_previous_name, v_next_name, v_actor_name, trim(p_reason))
    );
end;
$$;

commit;

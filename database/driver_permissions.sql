begin;

-- The modal creation RPC delegates to this function and inherits its role check.
create or replace function public.create_delivery(p_destination text,p_vehicle text,p_due_at timestamptz,p_driver_id uuid default null)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_actor uuid := auth.uid(); v_role text; v_id uuid;
begin
  select role into v_role from public.profiles where id=v_actor and is_active for share;
  if v_role is null or v_role not in ('despachante','supervisor') then raise exception 'Sem permissão para cadastrar entregas'; end if;
  if p_driver_id is not null and p_driver_id <> v_actor and not exists (
    select 1 from public.profiles where id = p_driver_id and role = 'motorista' and is_active for share
  ) then raise exception 'Selecione um motorista ativo'; end if;
  if p_due_at is null or p_due_at <= now() then raise exception 'O prazo precisa ser futuro'; end if;
  insert into public.deliveries(driver_id,destination,vehicle,due_at)
  values(coalesce(p_driver_id,v_actor),trim(p_destination),upper(trim(p_vehicle)),p_due_at) returning id into v_id;
  insert into public.delivery_events(delivery_id,actor,kind,status) values(v_id,v_actor,'criacao','pendente');
  return v_id;
end $$;

-- Drivers must perform preparation for every delivery assigned to them.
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
      or (v_delivery.status='pendente' and p_status='carregado' and v_delivery.request_id is null
        and v_role in ('despachante','supervisor'))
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

commit;

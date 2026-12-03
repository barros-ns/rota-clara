begin;

alter table public.delivery_events drop constraint delivery_events_kind_check;
alter table public.delivery_events add constraint delivery_events_kind_check
  check (kind in ('criacao','situacao','ocorrencia','reatribuicao'));

create function public.list_reassignment_drivers()
returns table(id uuid, name text)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not exists (
    select from public.profiles p where p.id = auth.uid() and p.role = 'supervisor'
  ) then
    raise exception 'Somente supervisores podem consultar os motoristas disponíveis';
  end if;

  return query select p.id, p.name from public.profiles p
    where p.role = 'motorista' order by p.name, p.id;
end;
$$;

create function public.reassign_delivery(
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
    where id = v_actor and role = 'supervisor' for share;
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
    where id = p_driver_id and role = 'motorista' for share;
  if not found then raise exception 'Selecione um usuário com perfil Motorista'; end if;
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

revoke execute on function public.list_reassignment_drivers() from public, anon;
revoke execute on function public.reassign_delivery(uuid,uuid,uuid,text) from public, anon;
grant execute on function public.list_reassignment_drivers() to authenticated;
grant execute on function public.reassign_delivery(uuid,uuid,uuid,text) to authenticated;

commit;

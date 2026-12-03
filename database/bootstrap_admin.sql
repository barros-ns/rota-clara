-- Execute apenas com uma conta proprietária do banco e em ambiente autorizado.
-- Informe o UUID confirmado em Authentication > Users.
-- Use somente para habilitar o primeiro administrador. Os demais são geridos no app.
begin;
do $$
declare
  v_id uuid := '00000000-0000-0000-0000-000000000000';
  v_profile public.profiles%rowtype;
begin
  perform pg_advisory_xact_lock(90461, 1);
  if exists (select 1 from public.profiles where role='administrador' and is_active)
  then raise exception 'Já existe um administrador ativo'; end if;
  select p.* into v_profile
    from public.profiles p join auth.users u on u.id = p.id
    where p.id = v_id and u.email_confirmed_at is not null for update of p;
  if not found then raise exception 'Informe o UUID de uma conta confirmada'; end if;
  update public.profiles set role='administrador', is_active=true where id=v_id;
  insert into public.admin_audit
    (actor_id, target_id, actor_name, target_name, previous_value, new_value)
  values (v_id, v_id, 'Provisionamento inicial (SQL)', v_profile.name,
    jsonb_build_object('role', v_profile.role, 'is_active', v_profile.is_active),
    jsonb_build_object('role', 'administrador', 'is_active', true));
end;
$$;
commit;

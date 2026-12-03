begin;
insert into auth.users(id, email, raw_user_meta_data, created_at) values
  ('a1000000-0000-0000-0000-000000000001','rota-admin-a@example.test','{"name":"Admin A","role":"administrador"}',now()),
  ('a1000000-0000-0000-0000-000000000002','rota-admin-b@example.test','{"name":"Admin B"}',now()),
  ('a1000000-0000-0000-0000-000000000003','rota-driver@example.test','{"name":"Motorista Teste"}',now()),
  ('a1000000-0000-0000-0000-000000000004','rota-dispatch@example.test','{"name":"Despachante Teste"}',now()),
  ('a1000000-0000-0000-0000-000000000005','rota-supervisor@example.test','{"name":"Supervisor Teste"}',now()),
  ('a1000000-0000-0000-0000-000000000006','rota-client@example.test','{"name":"Cliente Teste"}',now());

do $$ begin
  if (select role from public.profiles where id='a1000000-0000-0000-0000-000000000001')
    <> 'motorista' then raise exception 'Cadastro público aceitou cargo privilegiado'; end if;
end $$;

update public.profiles set role='administrador' where id='a1000000-0000-0000-0000-000000000001';
update public.profiles set role='despachante' where id='a1000000-0000-0000-0000-000000000004';
update public.profiles set role='supervisor' where id='a1000000-0000-0000-0000-000000000005';
update public.profiles set role='cliente' where id='a1000000-0000-0000-0000-000000000006';

insert into public.deliveries(id, driver_id, client_id, destination, vehicle, due_at) values
  ('a2000000-0000-0000-0000-000000000001','a1000000-0000-0000-0000-000000000003',
   'a1000000-0000-0000-0000-000000000006','Vinculada','TESTE-1',now()+interval '1 hour'),
  ('a2000000-0000-0000-0000-000000000002','a1000000-0000-0000-0000-000000000003',
   null,'Legada','TESTE-2',now()+interval '1 hour');

set local role anon;
do $$ begin
  begin
    perform public.admin_users();
    raise exception 'Anônimo acessou administração';
  exception when insufficient_privilege then null;
  end;
end $$;

set local role authenticated;
do $$
declare
  admin_a uuid := 'a1000000-0000-0000-0000-000000000001';
  admin_b uuid := 'a1000000-0000-0000-0000-000000000002';
  driver uuid := 'a1000000-0000-0000-0000-000000000003';
  dispatcher uuid := 'a1000000-0000-0000-0000-000000000004';
  supervisor uuid := 'a1000000-0000-0000-0000-000000000005';
  client_id uuid := 'a1000000-0000-0000-0000-000000000006';
  linked_delivery uuid := 'a2000000-0000-0000-0000-000000000001';
  legacy_delivery uuid := 'a2000000-0000-0000-0000-000000000002';
  member uuid;
  payload jsonb;
begin
  foreach member in array array[driver, dispatcher, supervisor, client_id] loop
    perform set_config('request.jwt.claim.sub', member::text, true);
    begin
      perform public.admin_users();
      raise exception 'Não administrador consultou usuários';
    exception when raise_exception then
      if sqlerrm <> 'Acesso restrito a administradores ativos' then raise; end if;
    end;
    begin
      perform public.admin_set_access(member,'administrador',true,'motorista',true);
      raise exception 'Não administrador alterou cargo';
    exception when raise_exception then
      if sqlerrm <> 'Acesso restrito a administradores ativos' then raise; end if;
    end;
    begin
      update public.profiles set role='administrador' where id=member;
      raise exception 'Escrita direta em profiles permitida';
    exception when insufficient_privilege then null;
    end;
  end loop;

  if not exists(select from public.delivery_overview where id=linked_delivery)
    or exists(select from public.delivery_overview where id=legacy_delivery)
  then raise exception 'RLS do cliente está incorreta'; end if;

  perform set_config('request.jwt.claim.sub', supervisor::text, true);
  if not exists(select from public.delivery_overview where id=legacy_delivery)
    or not exists(select from public.list_reassignment_drivers() where id=driver)
  then raise exception 'Supervisor perdeu acesso operacional'; end if;

  perform set_config('request.jwt.claim.sub', admin_a::text, true);
  if exists(select from public.delivery_overview where id=linked_delivery)
  then raise exception 'Administrador ganhou acesso operacional'; end if;
  payload := public.admin_users('rota-driver@example.test','motorista',true,0);
  if jsonb_array_length(payload->'users') <> 1
    or payload->'users'->0->>'id' <> driver::text
    or payload->'users'->0->>'created_at' is null
    or coalesce((payload->'counts'->>'administrador')::integer,0) < 1
  then raise exception 'Busca, data de cadastro ou contagem inválida'; end if;
  -- The isolated fixture has exactly one active administrator.
  begin
    perform public.admin_set_access(admin_a,'cliente',false,'administrador',true);
    raise exception 'Último administrador foi removido';
  exception when raise_exception then
    if sqlerrm <> 'Mantenha pelo menos um administrador ativo' then raise; end if;
  end;

  perform public.admin_set_access(admin_b,'administrador',true,'motorista',true);
  perform public.admin_set_access(driver,'motorista',false,'motorista',true);
  if jsonb_array_length(public.admin_users('rota-driver@example.test',null,false,0)->'users') <> 1
  then raise exception 'Filtro de inativos inválido'; end if;
  if not exists (
    select 1 from public.admin_audit_events() a
    where a.actor_id=admin_a and a.target_id=driver
      and a.previous_value->>'is_active'='true' and a.new_value->>'is_active'='false'
  ) then raise exception 'Auditoria incorreta'; end if;
  begin
    perform public.admin_set_access(driver,'cliente',true,'motorista',true);
    raise exception 'Alteração desatualizada foi aceita';
  exception when raise_exception then
    if sqlerrm <> 'O acesso já mudou. Atualize a lista e tente novamente' then raise; end if;
  end;

  perform set_config('request.jwt.claim.sub', driver::text, true);
  if exists(select from public.delivery_overview where id=linked_delivery)
  then raise exception 'Motorista desativado acessou entrega'; end if;
  begin
    perform public.record_delivery_event(linked_delivery,'carregado');
    raise exception 'Motorista desativado gravou evento';
  exception when raise_exception then
    if sqlerrm <> 'Sem permissão para alterar esta entrega' then raise; end if;
  end;
  begin
    perform public.create_delivery('Teste','TESTE-3',now()+interval '1 hour');
    raise exception 'Motorista desativado criou entrega';
  exception when raise_exception then
    if sqlerrm <> 'Sem permissão para cadastrar entregas' then raise; end if;
  end;
  begin
    perform public.admin_audit_events();
    raise exception 'Motorista leu auditoria';
  exception when raise_exception then
    if sqlerrm <> 'Acesso restrito a administradores ativos' then raise; end if;
  end;
end;
$$;
rollback;

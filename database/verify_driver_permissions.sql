begin;
insert into auth.users(id,email,raw_user_meta_data) values
 ('e2000000-0000-0000-0000-000000000001','driver-ux@example.test','{"name":"Motorista teste"}'),
 ('e2000000-0000-0000-0000-000000000002','other-driver-ux@example.test','{"name":"Outro motorista"}'),
 ('e2000000-0000-0000-0000-000000000003','dispatch-ux@example.test','{"name":"Despachante teste"}'),
 ('e2000000-0000-0000-0000-000000000004','supervisor-ux@example.test','{"name":"Supervisor teste"}'),
 ('e2000000-0000-0000-0000-000000000005','client-ux@example.test','{"name":"Cliente teste"}');
update public.profiles set role='despachante' where id='e2000000-0000-0000-0000-000000000003';
update public.profiles set role='supervisor' where id='e2000000-0000-0000-0000-000000000004';
update public.profiles set role='cliente' where id='e2000000-0000-0000-0000-000000000005';

set local role authenticated;
do $$
declare
  driver constant uuid := 'e2000000-0000-0000-0000-000000000001';
  other constant uuid := 'e2000000-0000-0000-0000-000000000002';
  dispatcher constant uuid := 'e2000000-0000-0000-0000-000000000003';
  supervisor constant uuid := 'e2000000-0000-0000-0000-000000000004';
  customer constant uuid := 'e2000000-0000-0000-0000-000000000005';
  due constant timestamptz := now()+interval '2 hours';
  own uuid;
  foreign_delivery uuid;
  modal uuid;
  request_id uuid;
  command text;
  failure record;
begin
  perform set_config('request.jwt.claim.sub',customer::text,true);
  request_id := public.save_transport_request(jsonb_build_object(
    'title','Entrega teste','cargo','Caixas de teste','origin','Santos','destination','Cubatão',
    'mode','rodoviario','desired_at',due,'recipient','Recepção','priority','normal'));
  perform set_config('request.jwt.claim.sub',dispatcher::text,true);
  perform public.decide_transport_request(request_id,1,'aprovada',null,driver,due,'UX-REQ',null);
  own := public.create_delivery('Destino atribuído','UX-001',due,driver);
  foreign_delivery := public.create_delivery('Outro destino','UX-002',due,other);
  perform set_config('request.jwt.claim.sub',supervisor::text,true);
  modal := public.create_modal_delivery('Destino modal','UX-MOD',due,'aereo','Santos',null);
  perform public.record_delivery_event(modal,'cancelado');
  if not exists(select from public.delivery_overview where id=modal and status='cancelado' and mode='aereo')
  then raise exception 'Criação modal ou cancelamento do supervisor falhou'; end if;

  perform set_config('request.jwt.claim.sub',driver::text,true);
  if not exists(select from public.delivery_overview where id=own)
    or exists(select from public.delivery_overview where id=foreign_delivery)
    or exists(select from public.delivery_events where delivery_id=foreign_delivery)
    or exists(select from public.transport_requests)
  then raise exception 'Escopo de leitura do motorista incorreto'; end if;

  for failure in select * from (values
    (format('select public.create_delivery(%L,%L,%L)','Tentativa','UX-003',due),'Sem permissão para cadastrar entregas'),
    (format('select public.create_delivery(%L,%L,%L,%L)','Autoatribuição','UX-004',due,driver),'Sem permissão para cadastrar entregas'),
    (format('select public.create_delivery(%L,%L,%L,%L)','Atribuir terceiro','UX-005',due,other),'Sem permissão para cadastrar entregas'),
    (format('select public.create_modal_delivery(%L,%L,%L,%L,%L,null)','Tentativa modal','UX-006',due,'aereo','Santos'),'Sem permissão para cadastrar entregas'),
    (format('select public.record_delivery_event(%L,%L)',own,'carregado'),'Mudança de situação inválida'),
    (format('select public.record_delivery_event(%L,%L)',own,'cancelado'),'Mudança de situação inválida'),
    (format('select public.record_delivery_event(%L,%L)',foreign_delivery,'em_preparacao'),'Sem permissão para alterar esta entrega'),
    (format('select public.record_delivery_event(%L,null,%L)',foreign_delivery,'Ocorrência alheia'),'Sem permissão para alterar esta entrega'),
    (format('select public.reassign_delivery(%L,%L,%L,%L)',own,driver,other,'Tentativa de troca'),'Somente supervisores podem reatribuir entregas'),
    (format('select public.change_delivery_deadline(%L,%L,%L,%L)',own,due,due+interval '1 hour','Tentativa de prazo'),'Somente a equipe operacional pode alterar o prazo'),
    (format('select public.decide_transport_request(%L,1,%L)',request_id,'aprovada'),'Sem permissão para decidir esta solicitação'),
    (format('select public.decide_transport_request(%L,1,%L)',request_id,'rejeitada'),'Sem permissão para decidir esta solicitação'),
    (format('select public.save_delivery_tracking_plan(%L,-23.9,-46.3,-23.8,-46.4)',own),'Somente a equipe operacional pode definir o plano'),
    (format('select public.record_delivery_receipt(%L,%L)',own,'confirmado'),'Acesso restrito ao cliente ativo'),
    (format('select public.record_delivery_location(%L,-23.9,-46.3,12,now())',foreign_delivery),'Somente o responsável atual pode registrar localização')
  ) attempts(sql_text,expected) loop
    begin
      execute failure.sql_text;
    exception when raise_exception then
      if sqlerrm <> failure.expected then raise; end if;
      continue;
    end;
    raise exception 'Operação proibida executada: %',failure.sql_text;
  end loop;

  foreach command in array array[
    format('insert into public.deliveries(driver_id,destination,vehicle,due_at) values (%L,%L,%L,%L)',driver,'Entrega direta','UX-007',due),
    format('update public.deliveries set driver_id=%L,origin=%L,destination=%L,due_at=%L,mode=%L where id=%L',other,'Outra origem','Outro destino',due+interval '1 hour','aereo',own),
    format('delete from public.deliveries where id=%L',own),
    format('update public.delivery_overview set destination=%L where id=%L','Outra cidade',own)
  ] loop
    begin
      execute command;
    exception when insufficient_privilege then continue;
    end;
    raise exception 'Escrita direta proibida executada: %',command;
  end loop;

  perform public.record_delivery_event(own,'em_preparacao','Início do preparo');
  perform public.record_delivery_event(own,'carregado');
  perform public.record_delivery_event(own,'em_rota');
  perform public.record_delivery_location(own,-23.9,-46.3,12,now());
  perform public.record_delivery_event(own,null,'Ocorrência do responsável');
  perform public.record_delivery_event(own,'entregue');
  if (select count(*) from public.delivery_events where delivery_id=own and actor=driver)<>5
    or not exists(select from public.delivery_tracking where delivery_id=own)
    or not exists(select from public.delivery_overview where id=own and delivered_at is not null and not late)
  then raise exception 'Fluxo permitido ou histórico do motorista falhou'; end if;
  begin
    perform public.record_delivery_event(own,'em_rota');
    raise exception 'Motorista reabriu entrega concluída';
  exception when raise_exception then
    if sqlerrm<>'Esta entrega já foi encerrada' then raise; end if;
  end;

  reset role;
  update public.profiles set is_active=false where id=driver;
  set local role authenticated;
  if exists(select from public.delivery_overview where id=own)
  then raise exception 'Motorista inativo ainda vê a entrega'; end if;
end;
$$;
rollback;

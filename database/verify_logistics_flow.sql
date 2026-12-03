begin;

insert into auth.users(id,email,raw_user_meta_data,created_at) values
 ('b1000000-0000-0000-0000-000000000001','stage2-client@example.test','{"name":"Cliente de teste"}',now()),
 ('b1000000-0000-0000-0000-000000000002','stage2-client-other@example.test','{"name":"Outro cliente"}',now()),
 ('b1000000-0000-0000-0000-000000000003','stage2-dispatch@example.test','{"name":"Despachante de teste"}',now()),
 ('b1000000-0000-0000-0000-000000000004','stage2-driver@example.test','{"name":"Responsável de teste"}',now());

update public.profiles set role='cliente' where id in (
 'b1000000-0000-0000-0000-000000000001','b1000000-0000-0000-0000-000000000002');
update public.profiles set role='despachante' where id='b1000000-0000-0000-0000-000000000003';

set local role authenticated;
do $$
declare
  requester uuid := 'b1000000-0000-0000-0000-000000000001';
  outsider uuid := 'b1000000-0000-0000-0000-000000000002';
  dispatcher uuid := 'b1000000-0000-0000-0000-000000000003';
  driver uuid := 'b1000000-0000-0000-0000-000000000004';
  v_request_id uuid;
  rejected uuid;
  cancelled uuid;
  delivery uuid;
  legacy uuid;
  v_mode public.transport_mode;
  deadline timestamptz := now()+interval '12 hours';
  fields jsonb := jsonb_build_object(
    'title','Entrega de amostras','cargo','Caixas de amostras',
    'origin','Santos','destination','Curitiba','mode','aereo',
    'desired_at',deadline,'recipient','Recepção da filial','priority','alta');
begin
  perform set_config('request.jwt.claim.sub', requester::text,true);
  v_request_id := public.save_transport_request(fields);
  rejected := public.save_transport_request(fields);
  cancelled := public.save_transport_request(fields);
  perform public.decide_transport_request(cancelled,1,'cancelada','Mudança de data');
  perform public.save_transport_request(fields || '{"title":"Amostras atualizadas"}',v_request_id,1);

  perform set_config('request.jwt.claim.sub', outsider::text,true);
  if exists(select 1 from public.transport_requests r where r.id=v_request_id)
    or exists(select 1 from public.request_events e where e.request_id=v_request_id)
  then raise exception 'Cliente externo viu dados da solicitação'; end if;
  begin
    perform public.decide_transport_request(v_request_id,2,'cancelada');
    raise exception 'Cliente cancelou solicitação alheia';
  exception when raise_exception then
    if sqlerrm <> 'Solicitação não encontrada' then raise; end if;
  end;

  perform set_config('request.jwt.claim.sub', dispatcher::text,true);
  if not exists(select 1 from public.request_transport_drivers() d where d.id=driver)
  then raise exception 'Responsável disponível não listado'; end if;
  begin
    perform public.decide_transport_request(rejected,1,'rejeitada',' ');
    raise exception 'Rejeição sem justificativa aceita';
  exception when raise_exception then
    if sqlerrm <> 'Informe uma justificativa de 5 a 500 caracteres para rejeitar' then raise; end if;
  end;
  perform public.decide_transport_request(rejected,1,'rejeitada','Carga sem documentação');
  if not exists(select 1 from public.request_events e where e.request_id=rejected
    and e.stage='rejeitada' and e.actor=dispatcher and e.note='Carga sem documentação')
  then raise exception 'Rejeição não auditada'; end if;

  delivery := public.decide_transport_request(v_request_id,2,'aprovada',null,driver,deadline,'AZ-123','Companhia teste');
  begin
    perform public.decide_transport_request(v_request_id,2,'aprovada',null,driver,deadline,'AZ-123','Companhia teste');
    raise exception 'Aprovação duplicada aceita';
  exception when raise_exception then
    if sqlerrm <> 'A solicitação mudou. Atualize a tela antes de decidir' then raise; end if;
  end;
  if not exists(select 1 from public.delivery_overview d where d.id=delivery and d.request_id=v_request_id
    and d.mode='aereo' and d.origin='Santos' and d.client_id=requester and d.driver_id=driver and d.status='pendente')
  then raise exception 'Entrega aprovada incompleta'; end if;

  perform set_config('request.jwt.claim.sub', driver::text,true);
  begin
    perform public.record_delivery_event(delivery,'carregado');
    raise exception 'Etapa de preparação ignorada';
  exception when raise_exception then
    if sqlerrm <> 'Mudança de situação inválida' then raise; end if;
  end;
  perform public.record_delivery_event(delivery,'em_preparacao','Carga em conferência');
  perform public.record_delivery_event(delivery,'carregado');
  perform public.record_delivery_event(delivery,'em_rota');
  perform public.record_delivery_event(delivery,null,'Ocorrência de teste');

  perform set_config('request.jwt.claim.sub', requester::text,true);
  begin
    perform public.record_delivery_event(delivery,'entregue');
    raise exception 'Cliente alterou a situação operacional';
  exception when raise_exception then
    if sqlerrm <> 'Sem permissão para alterar esta entrega' then raise; end if;
  end;

  reset role;
  update public.deliveries d set due_at=now()-interval '1 minute' where d.id=delivery;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub', driver::text,true);
  if not exists(select 1 from public.delivery_overview d where d.id=delivery and d.late)
  then raise exception 'Atraso ativo não calculado'; end if;
  perform public.record_delivery_event(delivery,'entregue','Recepção no destino');

  perform set_config('request.jwt.claim.sub', requester::text,true);
  if not exists(select 1 from public.delivery_overview d where d.id=delivery
    and not d.late and d.completed_late and d.delivered_at is not null)
  then raise exception 'Histórico da conclusão com atraso perdido'; end if;
  perform set_config('request.jwt.claim.sub', dispatcher::text,true);
  if (select count(*) from public.delivery_events e where e.delivery_id=delivery and e.actor_name is not null) <> 8
  then raise exception 'Histórico incompleto ou ator sem identificação'; end if;
  if not exists(select 1 from public.delivery_events e where e.delivery_id=delivery
    and e.status='entregue' and e.actor=driver and e.note='Recepção no destino')
  then raise exception 'Conclusão sem ator ou observação'; end if;

  perform set_config('request.jwt.claim.sub', outsider::text,true);
  if exists(select 1 from public.delivery_overview d where d.id=delivery)
  then raise exception 'Outro cliente viu a entrega'; end if;

  perform set_config('request.jwt.claim.sub', dispatcher::text,true);
  legacy := public.create_delivery('Destino legado','TESTE-20',deadline);
  if not exists(select 1 from public.delivery_overview d where d.id=legacy and d.mode='rodoviario')
  then raise exception 'O padrão de modalidade legado se perdeu'; end if;
  perform public.record_delivery_event(legacy,'carregado');
  foreach v_mode in array array['rodoviario','aereo','maritimo','ferroviario','pombo_correio']::public.transport_mode[] loop
    legacy := public.create_modal_delivery('Teste','ID-01',deadline,v_mode,'Santos',null);
    if not exists(select 1 from public.delivery_overview d where d.id=legacy and d.mode=v_mode)
    then raise exception 'Modalidade não permaneceu gravada'; end if;
  end loop;
end;
$$;
rollback;

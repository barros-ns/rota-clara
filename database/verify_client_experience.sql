begin;
insert into auth.users(id,email,raw_user_meta_data,created_at) values
 ('c1000000-0000-0000-0000-000000000001','stage3-client@example.test','{"name":"Cliente teste"}',now()),
 ('c1000000-0000-0000-0000-000000000002','stage3-outsider@example.test','{"name":"Outro cliente"}',now()),
 ('c1000000-0000-0000-0000-000000000003','stage3-dispatch@example.test','{"name":"Despachante teste"}',now()),
 ('c1000000-0000-0000-0000-000000000004','stage3-driver@example.test','{"name":"Motorista teste"}',now());
update public.profiles set role='cliente' where id in (
 'c1000000-0000-0000-0000-000000000001','c1000000-0000-0000-0000-000000000002');
update public.profiles set role='despachante' where id='c1000000-0000-0000-0000-000000000003';

set local role authenticated;
do $$
declare
  customer uuid := 'c1000000-0000-0000-0000-000000000001';
  outsider uuid := 'c1000000-0000-0000-0000-000000000002';
  dispatcher uuid := 'c1000000-0000-0000-0000-000000000003';
  driver uuid := 'c1000000-0000-0000-0000-000000000004';
  request_a uuid;
  rejected uuid;
  request_b uuid;
  delivery_a uuid;
  delivery_b uuid;
  ticket uuid;
  contested uuid;
  notice bigint;
  before_events bigint;
  payload jsonb;
  deadline timestamptz := now()+interval '12 hours';
  fields jsonb := jsonb_build_object(
    'title','Amostras','cargo','Caixas de amostras','origin','Santos','destination','Curitiba',
    'mode','ferroviario','desired_at',deadline,'recipient','Recepção','priority','normal');
begin
  perform set_config('request.jwt.claim.sub',customer::text,true);
  request_a := public.save_transport_request(fields);
  request_b := public.save_transport_request(fields);
  rejected := public.save_transport_request(fields);

  perform set_config('request.jwt.claim.sub',dispatcher::text,true);
  delivery_a := public.decide_transport_request(request_a,1,'aprovada','Observação interna',
    driver,deadline,'FERRO-1',null);
  delivery_b := public.decide_transport_request(request_b,1,'aprovada',null,driver,deadline,'FERRO-2',null);
  perform public.decide_transport_request(rejected,1,'rejeitada','Documentação insuficiente');
  perform public.change_delivery_deadline(delivery_a,deadline,deadline+interval '1 hour','Prazo solicitado pela operação');

  perform set_config('request.jwt.claim.sub',driver::text,true);
  perform public.record_delivery_event(delivery_a,'em_preparacao');
  perform public.record_delivery_event(delivery_a,'carregado');
  perform public.record_delivery_event(delivery_a,'em_rota');
  perform public.record_delivery_event(delivery_a,null,'Nota interna da ocorrência');
  perform public.record_delivery_event(delivery_b,'em_preparacao');
  perform public.record_delivery_event(delivery_b,'carregado');
  perform public.record_delivery_event(delivery_b,'em_rota');

  perform set_config('request.jwt.claim.sub',customer::text,true);
  begin
    perform public.record_delivery_receipt(delivery_a,'confirmado');
    raise exception 'Aceitou recebimento antes da entrega';
  exception when raise_exception then
    if sqlerrm<>'A entrega operacional ainda não foi concluída' then raise; end if;
  end;
  if exists(select from public.delivery_events e where e.delivery_id=delivery_a)
    or exists(select from public.request_events e where e.request_id=request_a)
  then raise exception 'Cliente acessou histórico interno'; end if;
  if not exists(select from public.client_delivery_history(delivery_a) where kind='ocorrencia')
    or not exists(select from public.client_request_history(rejected) where stage='rejeitada' and note='Documentação insuficiente')
  then raise exception 'Projeção pública incompleta'; end if;
  if exists(select from public.client_request_history(request_a) where note is not null)
  then raise exception 'Observação interna de aprovação divulgada'; end if;

  reset role;
  update public.deliveries d set due_at=now()-interval '2 minutes' where d.id=delivery_a;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub',customer::text,true);
  perform public.client_dashboard();
  payload := public.client_dashboard();
  if (payload->>'requested')::integer<>3 or (payload->>'pending')::integer<>0
    or (payload->>'in_transit')::integer<>2 or (payload->>'late')::integer<>1
  then raise exception 'Painel não representa o cliente'; end if;
  if (select count(*) from public.client_notifications n where n.delivery_id=delivery_a and n.event_key like 'atraso:%')<>1
  then raise exception 'Notificação de atraso faltou ou duplicou'; end if;
  if (select count(*) from public.client_notifications n where n.title in
    ('Solicitação aprovada','Solicitação rejeitada','Preparação iniciada','Entrega despachada','Ocorrência na entrega','Prazo atualizado'))<>9
  then raise exception 'Alguma notificação operacional não foi gerada'; end if;
  select n.id into notice from public.client_notifications n order by n.id limit 1;
  perform public.mark_client_notification_read(notice);
  perform public.mark_client_notification_read(notice);
  if (public.client_dashboard()->>'unread')::integer<>(payload->>'unread')::integer-1
  then raise exception 'Contagem de não lidas incorreta'; end if;

  ticket := public.open_support_ticket(delivery_a,'atraso','Gostaria de verificar o atraso.');
  perform set_config('request.jwt.claim.sub',outsider::text,true);
  if exists(select from public.support_tickets) or exists(select from public.client_notifications)
    or exists(select from public.client_delivery_history(delivery_a))
    or (public.client_dashboard()->>'requested')::integer<>0
  then raise exception 'O cliente acessou dados de outro cliente'; end if;
  begin
    perform public.mark_client_notification_read(notice);
    raise exception 'Marcada notificação alheia';
  exception when raise_exception then
    if sqlerrm<>'Notificação não encontrada' then raise; end if;
  end;

  perform set_config('request.jwt.claim.sub',dispatcher::text,true);
  perform public.reply_support_ticket(ticket,'aberto','Você recebeu a atualização?','aguardando_resposta');
  perform set_config('request.jwt.claim.sub',customer::text,true);
  perform public.reply_support_ticket(ticket,'aguardando_resposta','Recebi a atualização.');
  if not exists(select from public.support_tickets t where t.id=ticket and t.status='em_atendimento'
    and t.assignee_id=dispatcher)
    or not exists(select from public.client_notifications n where n.ticket_id=ticket)
  then raise exception 'Atendimento ou notificação não foi persistido'; end if;

  perform set_config('request.jwt.claim.sub',dispatcher::text,true);
  perform public.reply_support_ticket(ticket,'em_atendimento','Ocorrência tratada.','resolvido');
  perform public.reply_support_ticket(ticket,'resolvido','Atendimento encerrado.','encerrado');
  perform set_config('request.jwt.claim.sub',driver::text,true);
  perform public.record_delivery_event(delivery_a,'entregue');
  perform public.record_delivery_event(delivery_b,'entregue');
  perform set_config('request.jwt.claim.sub',customer::text,true);
  select count(*) into before_events from public.client_delivery_history(delivery_b);
  perform public.record_delivery_receipt(delivery_a,'confirmado','Conferido no destino');
  contested := public.record_delivery_receipt(delivery_b,'contestado','A carga não chegou.');
  if not exists(select from public.delivery_receipts r where r.delivery_id=delivery_b and r.ticket_id=contested and r.outcome='contestado')
    or not exists(select from public.delivery_receipts r where r.delivery_id=delivery_a and r.outcome='confirmado')
    or not exists(select from public.support_tickets t where t.id=contested and t.category='nao_recebida')
    or (select count(*) from public.client_delivery_history(delivery_b))<>before_events
    or (public.client_dashboard()->>'on_time')::integer<>50
    or (select count(*) from public.client_notifications n where n.title='Entrega concluída')<>2
  then raise exception 'Confirmação, contestação ou histórico inconsistente'; end if;
  begin
    perform public.record_delivery_receipt(delivery_b,'contestado','Tentativa repetida');
    raise exception 'Recebimento duplicado aceito';
  exception when raise_exception then
    if sqlerrm<>'O recebimento já foi registrado' then raise; end if;
  end;
  perform set_config('request.jwt.claim.sub',outsider::text,true);
  if exists(select from public.delivery_receipts) or exists(select from public.support_messages)
  then raise exception 'Outro cliente viu recebimento ou mensagens'; end if;
end;
$$;
rollback;

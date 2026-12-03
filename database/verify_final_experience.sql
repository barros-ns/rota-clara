begin;

insert into auth.users(id,email,raw_user_meta_data,created_at) values
 ('e1000000-0000-0000-0000-000000000001','stage5-client@example.test','{"name":"Cliente teste"}','2025-03-01T10:00:00Z'),
 ('e1000000-0000-0000-0000-000000000002','stage5-outsider@example.test','{"name":"Outro cliente"}',now()),
 ('e1000000-0000-0000-0000-000000000003','stage5-dispatch@example.test','{"name":"Despachante teste"}',now()),
 ('e1000000-0000-0000-0000-000000000004','stage5-driver@example.test','{"name":"Motorista teste"}',now()),
 ('e1000000-0000-0000-0000-000000000005','stage5-supervisor@example.test','{"name":"Supervisor teste"}',now()),
 ('e1000000-0000-0000-0000-000000000006','stage5-admin@example.test','{"name":"Administrador teste"}',now()),
 ('e1000000-0000-0000-0000-000000000007','stage5-inactive@example.test','{"name":"Supervisor inativo"}',now());
update public.profiles set role='cliente' where id in ('e1000000-0000-0000-0000-000000000001','e1000000-0000-0000-0000-000000000002');
update public.profiles set role='despachante' where id='e1000000-0000-0000-0000-000000000003';
update public.profiles set role='motorista' where id='e1000000-0000-0000-0000-000000000004';
update public.profiles set role='supervisor' where id='e1000000-0000-0000-0000-000000000005';
update public.profiles set role='administrador' where id='e1000000-0000-0000-0000-000000000006';
update public.profiles set role='supervisor',is_active=false where id='e1000000-0000-0000-0000-000000000007';

do $$
begin
  if not exists(select 1 from storage.buckets where id='rota-avatars' and not public
    and file_size_limit=2097152 and allowed_mime_types=array['image/jpeg','image/png','image/webp'])
  then raise exception 'Configuração do bucket de fotos incorreta'; end if;
end;
$$;

set local role authenticated;
do $$
declare
  customer constant uuid := 'e1000000-0000-0000-0000-000000000001';
  outsider constant uuid := 'e1000000-0000-0000-0000-000000000002';
  dispatcher constant uuid := 'e1000000-0000-0000-0000-000000000003';
  driver constant uuid := 'e1000000-0000-0000-0000-000000000004';
  supervisor constant uuid := 'e1000000-0000-0000-0000-000000000005';
  admin constant uuid := 'e1000000-0000-0000-0000-000000000006';
  inactive constant uuid := 'e1000000-0000-0000-0000-000000000007';
  deadline constant timestamptz := now()+interval '12 hours';
  fields jsonb := jsonb_build_object(
    'title','Avaliação integrada','cargo','Caixas rotuladas','origin','Santos','destination','Curitiba',
    'mode','ferroviario','desired_at',deadline,'recipient','Recepção','priority','alta');
  actor uuid;
  request_a uuid;
  request_b uuid;
  delivery_a uuid;
  delivery_b uuid;
  delivery_c uuid;
  ticket uuid;
  occurrence bigint;
  payload jsonb;
  baseline jsonb;
  changed int;
begin
  foreach actor in array array[customer,outsider,dispatcher,driver,supervisor,admin] loop
    perform set_config('request.jwt.claim.sub',actor::text,true);
    if public.update_own_profile_name('  Nome atualizado  ')<>'Nome atualizado'
    then raise exception 'Nome não normalizado ou perfil ativo bloqueado'; end if;
  end loop;
  foreach actor in array array[customer,outsider,dispatcher,driver,admin,inactive] loop
    perform set_config('request.jwt.claim.sub',actor::text,true);
    begin
      perform public.supervisor_dashboard();
      raise exception 'Painel gerencial acessado por perfil indevido';
    exception when raise_exception then
      if sqlerrm<>'Acesso restrito a supervisores ativos' then raise; end if;
    end;
  end loop;
  begin
    perform public.update_own_profile_name('Nome indevido');
    raise exception 'Conta inativa editou o nome';
  exception when raise_exception then
    if sqlerrm<>'Acesso restrito a contas ativas' then raise; end if;
  end;
  begin
    insert into storage.objects(bucket_id,name) values ('rota-avatars',inactive::text||'/avatar');
    raise exception 'Conta inativa gravou foto';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub',customer::text,true);
  begin
    perform public.update_own_profile_name(' ');
    raise exception 'Nome inválido aceito';
  exception when raise_exception then
    if sqlerrm<>'Informe um nome com 2 a 80 caracteres' then raise; end if;
  end;
  begin
    update public.profiles set role='administrador' where id=customer;
    raise exception 'Cliente modificou seu cargo';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into storage.objects(bucket_id,name) values ('rota-avatars',outsider::text||'/avatar');
    raise exception 'Usuário gravou arquivo de terceiro';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into storage.objects(bucket_id,name) values ('rota-avatars',customer::text||'/extra');
    raise exception 'Usuário criou segunda chave de foto';
  exception when insufficient_privilege then null;
  end;
  insert into storage.objects(bucket_id,name,metadata) values ('rota-avatars',customer::text||'/avatar','{"size":10}');
  update storage.objects set metadata='{"size":20}' where bucket_id='rota-avatars';
  if (select metadata->>'size' from storage.objects where bucket_id='rota-avatars')<>'20'
  then raise exception 'A substituição da foto própria falhou'; end if;
  begin
    update storage.objects set name=outsider::text||'/avatar' where bucket_id='rota-avatars';
    raise exception 'A troca de propriedade da foto foi aceita';
  exception when insufficient_privilege then null;
  end;
  perform set_config('request.jwt.claim.sub',outsider::text,true);
  delete from storage.objects where bucket_id='rota-avatars';
  get diagnostics changed=row_count;
  if changed<>0 or exists(select from storage.objects where bucket_id='rota-avatars')
  then raise exception 'Foto de terceiro acessível'; end if;
  perform set_config('request.jwt.claim.sub',customer::text,true);
  delete from storage.objects where bucket_id='rota-avatars';
  get diagnostics changed=row_count;
  if changed<>1 then raise exception 'Foto própria não foi removida'; end if;

  perform set_config('request.jwt.claim.sub',supervisor::text,true);
  baseline := public.supervisor_dashboard();
  perform set_config('request.jwt.claim.sub',customer::text,true);
  request_a := public.save_transport_request(fields);
  request_b := public.save_transport_request(fields);
  perform public.save_transport_request(fields);

  perform set_config('request.jwt.claim.sub',dispatcher::text,true);
  delivery_a := public.decide_transport_request(request_a,1,'aprovada',null,driver,deadline,'FERRO-1',null);
  delivery_b := public.decide_transport_request(request_b,1,'aprovada',null,driver,deadline,'FERRO-2',null);
  delivery_c := public.create_modal_delivery('Campinas','ATIVO-01',deadline,'rodoviario','Santos',null);

  reset role;
  update public.deliveries set due_at=now()-interval '5 minutes' where id in (delivery_b,delivery_c);
  if (select created_at from auth.users where id=customer)<>'2025-03-01T10:00:00Z'::timestamptz
    or (select role from public.profiles where id=customer)<>'cliente'
  then raise exception 'A edição alterou o cargo ou cadastro original'; end if;
  set local role authenticated;
  perform set_config('request.jwt.claim.sub',driver::text,true);
  perform public.record_delivery_event(delivery_a,'em_preparacao');
  perform public.record_delivery_event(delivery_a,'carregado');
  perform public.record_delivery_event(delivery_a,'em_rota');
  perform public.record_delivery_event(delivery_a,null,'Ocorrência de teste');
  select id into strict occurrence from public.delivery_events where delivery_id=delivery_a and kind='ocorrencia';
  begin
    perform public.resolve_delivery_occurrence(occurrence);
    raise exception 'Motorista resolveu ocorrência sem permissão';
  exception when raise_exception then
    if sqlerrm<>'Somente a equipe operacional pode resolver ocorrências' then raise; end if;
  end;
  perform public.record_delivery_event(delivery_a,'entregue');
  perform public.record_delivery_event(delivery_b,'em_preparacao');
  perform public.record_delivery_event(delivery_b,'carregado');
  perform public.record_delivery_event(delivery_b,'em_rota');
  perform public.record_delivery_event(delivery_b,'entregue');

  perform set_config('request.jwt.claim.sub',customer::text,true);
  begin
    perform public.review_delivery(delivery_a,5);
    raise exception 'Avaliação antes da confirmação aceita';
  exception when raise_exception then
    if sqlerrm<>'Confirme primeiro o recebimento da sua entrega' then raise; end if;
  end;
  ticket := public.open_support_ticket(delivery_a,'informacoes','Envio de informações adicionais.');
  perform public.record_delivery_receipt(delivery_a,'confirmado');
  perform public.record_delivery_receipt(delivery_b,'contestado','A carga não chegou.');
  begin
    perform public.review_delivery(delivery_b,4);
    raise exception 'Avaliação de entrega contestada aceita';
  exception when raise_exception then
    if sqlerrm<>'Confirme primeiro o recebimento da sua entrega' then raise; end if;
  end;
  begin
    perform public.review_delivery(delivery_a,6,repeat('a',501));
    raise exception 'Avaliação inválida aceita';
  exception when raise_exception then
    if sqlerrm<>'Informe de 1 a 5 estrelas e até 500 caracteres de comentário' then raise; end if;
  end;
  payload := public.review_delivery(delivery_a,5,'  Ótimo atendimento  ');
  if payload->>'comment'<>'Ótimo atendimento' or (payload->>'stars')::integer<>5
    or payload->>'created_at' is null or payload ? 'client_id'
    or (select count(*) from public.delivery_reviews)<>1
  then raise exception 'Avaliação ou visibilidade incorreta'; end if;
  begin
    perform public.review_delivery(delivery_a,1);
    raise exception 'Avaliação repetida aceita';
  exception when raise_exception then
    if sqlerrm<>'Esta entrega já foi avaliada' then raise; end if;
  end;
  begin
    update public.delivery_reviews set stars=1;
    raise exception 'A API permitiu alterar uma nota existente';
  exception when insufficient_privilege then null;
  end;
  perform set_config('request.jwt.claim.sub',outsider::text,true);
  if exists(select from public.delivery_reviews) then raise exception 'Outro cliente leu avaliação'; end if;
  begin
    perform public.review_delivery(delivery_a,5);
    raise exception 'Outro cliente avaliou entrega alheia';
  exception when raise_exception then
    if sqlerrm<>'Confirme primeiro o recebimento da sua entrega' then raise; end if;
  end;

  perform set_config('request.jwt.claim.sub',dispatcher::text,true);
  perform public.reply_support_ticket(ticket,'aberto','Atendimento finalizado.','resolvido');
  reset role;
  update public.support_messages set created_at=now()+interval '2 hours' where ticket_id=ticket and new_status='resolvido';
  set local role authenticated;
  perform set_config('request.jwt.claim.sub',supervisor::text,true);
  payload := public.supervisor_dashboard();
  if (payload#>>'{deliveries,on_time}')::int<>(baseline#>>'{deliveries,on_time}')::int+1
    or (payload#>>'{deliveries,late_completed}')::int<>(baseline#>>'{deliveries,late_completed}')::int+1
    or (payload#>>'{deliveries,late_active}')::int<>(baseline#>>'{deliveries,late_active}')::int+1
    or (payload#>>'{requests,total}')::int<>(baseline#>>'{requests,total}')::int+3
    or (payload#>>'{requests,priority_pending}')::int<>(baseline#>>'{requests,priority_pending}')::int+1
    or (payload#>>'{tickets,pending}')::int<>(baseline#>>'{tickets,pending}')::int+1
    or (payload#>>'{tickets,mean_seconds}')::int<>7200
    or (payload#>>'{satisfaction,average}')::numeric<>5
    or payload#>'{satisfaction,distribution}'<>'[0,0,0,0,1]'::jsonb
    or not (payload->'attention' @> jsonb_build_array(jsonb_build_object('id',delivery_c,'late',true)))
    or not (payload->'by_mode' @> '[{"mode":"ferroviario","on_time":1,"late_completed":1}]')
    or not (payload->'by_driver' @> '[{"name":"Nome atualizado","on_time":1,"late_completed":1}]')
    or (payload->>'open_occurrences')::int<>(baseline->>'open_occurrences')::int+1
    or exists(select from public.delivery_reviews)
  then raise exception 'Agregações gerenciais ou privacidade incorretas: %',payload; end if;
  perform public.resolve_delivery_occurrence(occurrence);
  if not exists(select from public.delivery_events where id=occurrence and resolved_by=supervisor and resolved_at is not null)
    or (public.supervisor_dashboard()->>'open_occurrences')::int<>(baseline->>'open_occurrences')::int
  then raise exception 'Resolução não preservou o registro ou manteve pendência'; end if;

  set local role anon;
  begin
    perform public.update_own_profile_name('Sem autenticação');
    raise exception 'Usuário anônimo executou edição';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.supervisor_dashboard();
    raise exception 'Usuário anônimo viu o painel';
  exception when insufficient_privilege then null;
  end;
end;
$$;
rollback;

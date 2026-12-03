-- Rode somente em banco isolado, após as migrações da aplicação.
begin;

insert into auth.users (id, email, raw_user_meta_data)
select id, cargo || '@release.example.test', jsonb_build_object('name', cargo)
from (values
  ('f4000000-0000-0000-0000-000000000001'::uuid, 'cliente'),
  ('f4000000-0000-0000-0000-000000000002'::uuid, 'despachante'),
  ('f4000000-0000-0000-0000-000000000003'::uuid, 'motorista'),
  ('f4000000-0000-0000-0000-000000000004'::uuid, 'supervisor'),
  ('f4000000-0000-0000-0000-000000000005'::uuid, 'administrador')
) as accounts(id, cargo);

update public.profiles
set role = 'administrador'
where id = 'f4000000-0000-0000-0000-000000000005';

set local role authenticated;
do $$
<<verify>>
declare
  customer constant uuid := 'f4000000-0000-0000-0000-000000000001';
  dispatcher constant uuid := 'f4000000-0000-0000-0000-000000000002';
  driver constant uuid := 'f4000000-0000-0000-0000-000000000003';
  supervisor constant uuid := 'f4000000-0000-0000-0000-000000000004';
  admin constant uuid := 'f4000000-0000-0000-0000-000000000005';
  deadline constant timestamptz := now() + interval '8 hours';
  request_id uuid;
  delivery_id uuid;
  occurrence_id bigint;
begin
  perform set_config('request.jwt.claim.sub', admin::text, true);
  perform public.admin_set_access(customer, 'cliente', true, 'motorista', true);
  perform public.admin_set_access(dispatcher, 'despachante', true, 'motorista', true);
  perform public.admin_set_access(supervisor, 'supervisor', true, 'motorista', true);
  if not exists (select from public.admin_audit_events() a where a.target_id = customer)
  then raise exception 'Alteração de cargo sem auditoria'; end if;

  perform set_config('request.jwt.claim.sub', customer::text, true);
  request_id := public.save_transport_request(jsonb_build_object(
    'title','Entrega de validação','cargo','Caixas','origin','Santos','destination','Curitiba',
    'mode','rodoviario','desired_at',deadline,'recipient','Recepção','priority','normal'));

  perform set_config('request.jwt.claim.sub', dispatcher::text, true);
  delivery_id := public.decide_transport_request(
    request_id, 1, 'aprovada', null, driver, deadline, 'REL-01', null);
  perform public.save_delivery_tracking_plan(delivery_id, -23, -46, -24, -46);

  perform set_config('request.jwt.claim.sub', driver::text, true);
  perform public.record_delivery_event(delivery_id, 'em_preparacao');
  perform public.record_delivery_event(delivery_id, 'carregado');
  perform public.record_delivery_event(delivery_id, 'em_rota');
  perform public.record_delivery_location(delivery_id, -23.4, -46.1, 15, now());
  perform public.record_delivery_event(delivery_id, null, 'Parada operacional registrada');

  perform set_config('request.jwt.claim.sub', customer::text, true);
  if not exists (select from public.delivery_tracking t where t.delivery_id = verify.delivery_id
    and t.latest_lat = -23.4)
    or not exists (select from public.client_notifications n where n.delivery_id = verify.delivery_id)
  then raise exception 'Cliente não recebeu rastreamento e notificações da entrega'; end if;

  perform set_config('request.jwt.claim.sub', supervisor::text, true);
  if (public.supervisor_dashboard()->>'open_occurrences')::int < 1
  then raise exception 'Indicador de ocorrência não refletiu a operação'; end if;
  select e.id into strict occurrence_id from public.delivery_events e
  where e.delivery_id = verify.delivery_id and e.kind = 'ocorrencia';
  perform public.resolve_delivery_occurrence(occurrence_id);

  perform set_config('request.jwt.claim.sub', driver::text, true);
  perform public.record_delivery_event(delivery_id, 'entregue');

  perform set_config('request.jwt.claim.sub', customer::text, true);
  perform public.record_delivery_receipt(delivery_id, 'confirmado');
  perform public.review_delivery(delivery_id, 5, 'Conferido na recepção');
  if not exists (select from public.client_delivery_history(delivery_id) h
    where h.kind = 'situacao' and h.status = 'entregue')
    or not exists (select from public.delivery_reviews r where r.delivery_id = verify.delivery_id
      and r.stars = 5)
  then raise exception 'Histórico de entrega ou avaliação indisponível'; end if;
end;
$$;

rollback;

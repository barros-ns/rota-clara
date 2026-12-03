begin;
insert into auth.users (id, email, raw_user_meta_data) values
  ('91f15ff1-6862-4757-a228-e089d4e5ba01', 'rota-driver-a@example.test', '{"name":"Motorista A"}'),
  ('91f15ff1-6862-4757-a228-e089d4e5ba02', 'rota-driver-b@example.test', '{"name":"Motorista B"}'),
  ('91f15ff1-6862-4757-a228-e089d4e5ba03', 'rota-supervisor@example.test', '{"name":"Supervisor Teste"}'),
  ('91f15ff1-6862-4757-a228-e089d4e5ba04', 'rota-dispatcher@example.test', '{"name":"Despachante Teste"}');
update public.profiles set role = 'supervisor' where id = '91f15ff1-6862-4757-a228-e089d4e5ba03';
update public.profiles set role = 'despachante' where id = '91f15ff1-6862-4757-a228-e089d4e5ba04';

set local role authenticated;
do $$
declare
  original_driver uuid := '91f15ff1-6862-4757-a228-e089d4e5ba01';
  new_driver uuid := '91f15ff1-6862-4757-a228-e089d4e5ba02';
  supervisor uuid := '91f15ff1-6862-4757-a228-e089d4e5ba03';
  dispatcher uuid := '91f15ff1-6862-4757-a228-e089d4e5ba04';
  delivery uuid;
  deadline timestamptz := now() + interval '1 hour';
begin
  perform set_config('request.jwt.claim.sub', supervisor::text, true);
  delivery := public.create_delivery('Destino de teste', 'TESTE-51', deadline, original_driver);
  perform set_config('request.jwt.claim.sub', original_driver::text, true);
  perform public.record_delivery_event(delivery,'em_preparacao');
  perform public.record_delivery_event(delivery,'carregado');
  perform public.record_delivery_event(delivery,'em_rota');

  perform set_config('request.jwt.claim.sub', dispatcher::text, true);
  begin
    perform public.reassign_delivery(delivery, original_driver, new_driver,'Troca de veículo');
    raise exception 'Despachante conseguiu reatribuir';
  exception when raise_exception then
    if sqlerrm <> 'Somente supervisores podem reatribuir entregas' then raise; end if;
  end;
  begin
    perform public.list_reassignment_drivers();
    raise exception 'Despachante conseguiu listar motoristas';
  exception when raise_exception then
    if sqlerrm <> 'Somente supervisores podem consultar os motoristas disponíveis' then raise; end if;
  end;

  perform set_config('request.jwt.claim.sub', supervisor::text, true);
  if not exists(select from public.list_reassignment_drivers() where id=new_driver) then
    raise exception 'Motorista de destino não listado';
  end if;

  perform public.reassign_delivery(delivery, original_driver, new_driver,'Troca de veículo');
  begin
    perform public.reassign_delivery(delivery, original_driver, new_driver,'Tela desatualizada');
    raise exception 'Aceitou a troca com estado desatualizado';
  exception when raise_exception then
    if sqlerrm <> 'O responsável mudou. Atualize a entrega e tente novamente' then raise; end if;
  end;

  if not exists (
    select from public.delivery_overview
    where id=delivery and driver_id=new_driver and status='em_rota' and due_at=deadline
  ) then raise exception 'Entrega não foi preservada ou reatribuída'; end if;
  if (select count(*) from public.delivery_events
    where delivery_id=delivery and kind='reatribuicao' and actor=supervisor
      and note like '%Motorista A%Motorista B%Supervisor Teste%Troca de veículo%') <> 1
  then raise exception 'Histórico da troca incorreto'; end if;

  perform set_config('request.jwt.claim.sub', original_driver::text, true);
  if exists(select from public.delivery_overview where id=delivery) then
    raise exception 'Motorista anterior ainda vê a entrega';
  end if;
  perform set_config('request.jwt.claim.sub', new_driver::text, true);
  if not exists(select from public.delivery_overview where id=delivery) then
    raise exception 'Novo motorista não vê a entrega';
  end if;
  perform public.record_delivery_event(delivery,'entregue');
  perform set_config('request.jwt.claim.sub', supervisor::text, true);
  begin
    perform public.reassign_delivery(delivery, new_driver, original_driver,'Entrega encerrada');
    raise exception 'Aceitou a troca em entrega encerrada';
  exception when raise_exception then
    if sqlerrm <> 'Esta entrega já foi encerrada' then raise; end if;
  end;
end;
$$;
select 'Reatribuição verificada' as resultado;
rollback;

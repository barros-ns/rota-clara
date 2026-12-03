begin;

insert into auth.users(id,email,raw_user_meta_data,created_at) values
 ('d1000000-0000-0000-0000-000000000001','stage4-client@example.test','{"name":"Cliente teste"}',now()),
 ('d1000000-0000-0000-0000-000000000002','stage4-outsider@example.test','{"name":"Outro cliente"}',now()),
 ('d1000000-0000-0000-0000-000000000003','stage4-dispatch@example.test','{"name":"Despachante teste"}',now()),
 ('d1000000-0000-0000-0000-000000000004','stage4-driver@example.test','{"name":"Motorista teste"}',now()),
 ('d1000000-0000-0000-0000-000000000005','stage4-replacement@example.test','{"name":"Novo motorista"}',now()),
 ('d1000000-0000-0000-0000-000000000006','stage4-supervisor@example.test','{"name":"Supervisor teste"}',now());

update public.profiles set role='cliente' where id in (
 'd1000000-0000-0000-0000-000000000001','d1000000-0000-0000-0000-000000000002');
update public.profiles set role='despachante' where id='d1000000-0000-0000-0000-000000000003';
update public.profiles set role='supervisor' where id='d1000000-0000-0000-0000-000000000006';

insert into public.deliveries(id,driver_id,client_id,destination,vehicle,mode,status,due_at) values
 ('d2000000-0000-0000-0000-000000000001','d1000000-0000-0000-0000-000000000004',
  'd1000000-0000-0000-0000-000000000001','Santos','MAR-1','maritimo','em_rota',now()+interval '2 hours'),
 ('d2000000-0000-0000-0000-000000000002','d1000000-0000-0000-0000-000000000004',
  'd1000000-0000-0000-0000-000000000001','Santos','DEMO-1','pombo_correio','em_rota',now()+interval '2 hours');

set local role authenticated;
do $$
declare
  customer uuid := 'd1000000-0000-0000-0000-000000000001';
  outsider uuid := 'd1000000-0000-0000-0000-000000000002';
  dispatcher uuid := 'd1000000-0000-0000-0000-000000000003';
  driver uuid := 'd1000000-0000-0000-0000-000000000004';
  replacement uuid := 'd1000000-0000-0000-0000-000000000005';
  supervisor uuid := 'd1000000-0000-0000-0000-000000000006';
  delivery uuid := 'd2000000-0000-0000-0000-000000000001';
  demo uuid := 'd2000000-0000-0000-0000-000000000002';
  captured timestamptz := now()-interval '10 seconds';
  updated timestamptz;
begin
  perform set_config('request.jwt.claim.sub',dispatcher::text,true);
  begin
    perform public.save_delivery_tracking_plan(delivery,-23,-46,-24,-46,'[[200,0]]');
    raise exception 'Waypoint inválido aceito';
  exception when raise_exception then
    if sqlerrm <> 'Revise as coordenadas da rota planejada' then raise; end if;
  end;
  perform public.save_delivery_tracking_plan(delivery,-23,-46,-24,-46,'[[-23.5,-46.1]]',now()+interval '1 hour');
  select t.plan_updated_at into updated from public.delivery_tracking t where t.delivery_id=delivery;
  begin
    perform public.save_delivery_tracking_plan(delivery,null,null,null,null);
    raise exception 'Plano antigo sobrescreveu o atual';
  exception when raise_exception then
    if sqlerrm <> 'O plano mudou. Atualize o mapa antes de salvar' then raise; end if;
  end;

  perform set_config('request.jwt.claim.sub',driver::text,true);
  begin
    perform public.record_delivery_location(demo,-23.4,-46.1,15,captured);
    raise exception 'GPS disponível no modo demonstrativo';
  exception when raise_exception then
    if sqlerrm <> 'A modalidade demonstrativa não utiliza GPS' then raise; end if;
  end;
  begin
    perform public.record_delivery_location(delivery,91,-46.1,15,captured);
    raise exception 'Coordenadas falsas aceitas';
  exception when raise_exception then
    if sqlerrm <> 'O dispositivo não forneceu uma localização válida' then raise; end if;
  end;
  perform public.record_delivery_location(delivery,-23.4,-46.1,15,captured);
  perform public.record_delivery_location(delivery,-23.4,-46.1,15,captured);
  begin
    perform public.record_delivery_location(delivery,-23.41,-46.1,15,now());
    raise exception 'Limite de frequência não aplicado';
  exception when raise_exception then
    if sqlerrm <> 'Aguarde alguns segundos antes de enviar outra localização' then raise; end if;
  end;

  perform set_config('request.jwt.claim.sub',customer::text,true);
  if not exists (select 1 from public.delivery_tracking t where t.delivery_id=delivery
    and t.latest_lat=-23.4 and t.origin_lat=-23 and t.destination_lat=-24
    and jsonb_array_length(t.route_points)=3 and t.eta_at is not null)
  then raise exception 'Cliente não vê o rastreamento da própria entrega'; end if;
  begin
    perform public.record_delivery_location(delivery,-23,-46,15,captured);
    raise exception 'Cliente enviou uma localização';
  exception when raise_exception then
    if sqlerrm <> 'Sem permissão para registrar localização' then raise; end if;
  end;
  begin
    perform 1 from public.delivery_location_samples;
    raise exception 'Histórico GPS foi exposto diretamente';
  exception when insufficient_privilege then null;
  end;
  perform set_config('request.jwt.claim.sub',outsider::text,true);
  if exists(select from public.delivery_tracking) then raise exception 'Cliente consultou entrega alheia'; end if;

  perform set_config('request.jwt.claim.sub',supervisor::text,true);
  perform public.reassign_delivery(delivery,driver,replacement,'Teste de troca');
  if not exists(select from public.delivery_tracking t where t.delivery_id=delivery
    and t.latest_lat is null and t.route_points is not null)
  then raise exception 'Após reatribuir, GPS antigo não foi ocultado ou plano foi perdido'; end if;
  perform set_config('request.jwt.claim.sub',driver::text,true);
  if exists(select from public.delivery_tracking t where t.delivery_id=delivery)
  then raise exception 'Motorista anterior manteve acesso'; end if;

  perform set_config('request.jwt.claim.sub',replacement::text,true);
  begin
    perform public.record_delivery_location(delivery,-23.5,-46.15,12,now()-interval '4 minutes');
    raise exception 'O sistema aceitou uma localização antiga';
  exception when raise_exception then
    if sqlerrm <> 'Capture uma localização atual com a data do dispositivo correta' then raise; end if;
  end;
  perform public.record_delivery_location(delivery,-23.5,-46.15,12,now());
  perform public.record_delivery_event(delivery,'entregue');
  begin
    perform public.record_delivery_location(delivery,-23.5,-46.15,12,now());
    raise exception 'O GPS gravou dados em entrega encerrada';
  exception when raise_exception then
    if sqlerrm <> 'Esta entrega já foi encerrada' then raise; end if;
  end;

  reset role;
  if (select count(*) from public.delivery_location_samples s where s.delivery_id=delivery)<>2
  then raise exception 'O histórico privado foi duplicado ou removido'; end if;
end;
$$;
rollback;

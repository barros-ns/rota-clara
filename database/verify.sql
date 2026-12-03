begin;
insert into auth.users (id,email,raw_user_meta_data) values
('c4dd8102-dd77-4d4b-a756-41e1f0688281','driver-verification@example.test','{"name":"Motorista de teste"}'),
('c4dd8102-dd77-4d4b-a756-41e1f0688282','client-verification@example.test','{"name":"Cliente de teste"}'),
('c4dd8102-dd77-4d4b-a756-41e1f0688283','other-driver-verification@example.test','{"name":"Outro motorista"}');
update public.profiles set role='cliente' where id='c4dd8102-dd77-4d4b-a756-41e1f0688282';
set local role authenticated;
select set_config('request.jwt.claim.sub','c4dd8102-dd77-4d4b-a756-41e1f0688281',true);
do $$
declare v_id uuid; v_caught boolean := false;
begin
  v_id := public.create_delivery('Destino de teste','TESTE-01',now()+interval '1 hour');
  begin
    perform public.record_delivery_event(v_id,'entregue');
  exception when raise_exception then
    if sqlerrm = 'Mudança de situação inválida' then v_caught := true; else raise; end if;
  end;
  if not v_caught then raise exception 'Pulou etapa'; end if;
  perform public.record_delivery_event(v_id,'carregado');
  perform public.record_delivery_event(v_id,'em_rota');
  perform public.record_delivery_event(v_id,null,'Trânsito intenso');
  perform public.record_delivery_event(v_id,'entregue');
  if (select count(*) from public.delivery_events where delivery_id=v_id) <> 5 then
    raise exception 'Histórico incompleto';
  end if;
  perform set_config('request.jwt.claim.sub','c4dd8102-dd77-4d4b-a756-41e1f0688283',true);
  if exists (select from public.delivery_overview where id=v_id) then raise exception 'RLS de motorista inválida'; end if;
  perform set_config('request.jwt.claim.sub','c4dd8102-dd77-4d4b-a756-41e1f0688282',true);
  if not exists (select from public.delivery_overview where id=v_id) then raise exception 'Cliente sem leitura'; end if;
  v_caught := false;
  begin
    perform public.create_delivery('Destino de teste','TESTE-02',now()+interval '1 hour');
  exception when raise_exception then
    if sqlerrm = 'Sem permissão para cadastrar entregas' then v_caught := true; else raise; end if;
  end;
  if not v_caught then raise exception 'Cliente conseguiu escrever'; end if;
end $$;
reset role;
insert into public.deliveries(driver_id,destination,vehicle,due_at,status)
values ('c4dd8102-dd77-4d4b-a756-41e1f0688281','Teste de atraso','TESTE-03',now()-interval '1 hour','em_rota');
do $$ begin
  if not exists(select from public.delivery_overview where vehicle='TESTE-03' and late) then
    raise exception 'Atraso não detectado';
  end if;
end $$;
select 'fluxo, histórico, atraso e permissões aprovados' as resultado;
rollback;

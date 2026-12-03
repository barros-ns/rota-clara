begin;

create table public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  delivery_id uuid not null references public.deliveries,
  client_id uuid not null references public.profiles,
  category text not null check (category in (
    'informacoes','problema','atraso','danificada','nao_recebida','alteracao','outros')),
  description text not null check (char_length(description) between 5 and 1000),
  status text not null default 'aberto' check (status in (
    'aberto','em_atendimento','aguardando_resposta','resolvido','encerrado')),
  assignee_id uuid references public.profiles,
  assignee_name text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index support_tickets_client_idx on public.support_tickets(client_id, updated_at desc);
create index support_tickets_status_idx on public.support_tickets(status, updated_at desc);

create table public.support_messages (
  id bigint generated always as identity primary key,
  ticket_id uuid not null references public.support_tickets,
  actor_id uuid not null references public.profiles,
  actor_label text not null,
  body text not null check (char_length(body) between 2 and 1000),
  new_status text not null,
  created_at timestamptz not null default now()
);
create index support_messages_ticket_idx on public.support_messages(ticket_id,id);

create table public.delivery_receipts (
  delivery_id uuid primary key references public.deliveries,
  client_id uuid not null references public.profiles,
  outcome text not null check (outcome in ('confirmado','contestado')),
  note text check (char_length(note) <= 1000),
  ticket_id uuid unique references public.support_tickets,
  occurred_at timestamptz not null default now(),
  check ((outcome='contestado') = (ticket_id is not null))
);

create table public.client_notifications (
  id bigint generated always as identity primary key,
  client_id uuid not null references public.profiles,
  event_key text not null,
  title text not null,
  message text not null,
  delivery_id uuid references public.deliveries,
  request_id uuid references public.transport_requests,
  ticket_id uuid references public.support_tickets,
  created_at timestamptz not null default now(),
  read_at timestamptz,
  unique(client_id,event_key)
);
create index client_notifications_feed_idx on public.client_notifications(client_id,id desc);
create index client_notifications_unread_idx on public.client_notifications(client_id)
  where read_at is null;

alter table public.support_tickets enable row level security;
alter table public.support_messages enable row level security;
alter table public.delivery_receipts enable row level security;
alter table public.client_notifications enable row level security;
revoke all on public.support_tickets,public.support_messages,public.delivery_receipts,public.client_notifications
  from public,anon,authenticated;
grant select on public.support_tickets,public.support_messages,public.delivery_receipts,public.client_notifications
  to authenticated;

create policy ticket_read on public.support_tickets for select to authenticated using (
  exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.is_active and
    (p.role in ('despachante','supervisor') or (p.role='cliente' and p.id=client_id)))
);
create policy message_read on public.support_messages for select to authenticated using (
  exists (select 1 from public.support_tickets t where t.id=ticket_id)
);
create policy receipt_read on public.delivery_receipts for select to authenticated using (
  exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.is_active and
    (p.role in ('despachante','supervisor') or (p.role='cliente' and p.id=client_id)))
);
create policy notification_read on public.client_notifications for select to authenticated using (
  client_id=(select auth.uid()) and exists (select 1 from public.profiles p
    where p.id=(select auth.uid()) and p.role='cliente' and p.is_active)
);

-- Clients get the public event projection, without internal observations or names.
alter policy event_read on public.delivery_events using (
  exists (select 1 from public.deliveries d where d.id=delivery_id)
  and exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role<>'cliente')
);
alter policy request_event_read on public.request_events using (
  exists (select 1 from public.transport_requests r where r.id=request_id)
  and exists (select 1 from public.profiles p where p.id=(select auth.uid()) and p.role<>'cliente')
);

create function rota_private.require_client() returns uuid
language plpgsql security invoker set search_path = '' as $$
declare v_id uuid := auth.uid();
begin
  if not exists(select 1 from public.profiles p where p.id=v_id and p.is_active and p.role='cliente')
  then raise exception 'Acesso restrito ao cliente ativo'; end if;
  return v_id;
end;
$$;
revoke execute on function rota_private.require_client() from public,anon,authenticated;

create function rota_private.notify_client(
  p_client uuid,p_key text,p_title text,p_message text,
  p_delivery uuid default null,p_request uuid default null,p_ticket uuid default null
) returns void language sql set search_path = '' as $$
  insert into public.client_notifications(client_id,event_key,title,message,delivery_id,request_id,ticket_id)
    select p_client,p_key,p_title,p_message,p_delivery,p_request,p_ticket where p_client is not null
    on conflict(client_id,event_key) do nothing
$$;
revoke execute on function rota_private.notify_client(uuid,text,text,text,uuid,uuid,uuid) from public,anon,authenticated;

create function rota_private.notify_on_request() returns trigger
language plpgsql set search_path = '' as $$
declare v_request public.transport_requests%rowtype; v_delivery uuid;
begin
  if new.stage in ('aprovada','rejeitada') then
    select * into v_request from public.transport_requests where id=new.request_id;
    select d.id into v_delivery from public.deliveries d where d.request_id=new.request_id;
    perform rota_private.notify_client(v_request.client_id,'pedido:'||new.id,
      case new.stage when 'aprovada' then 'Solicitação aprovada' else 'Solicitação rejeitada' end,
      v_request.title,v_delivery,new.request_id);
  end if;
  return new;
end;
$$;

create function rota_private.notify_on_delivery_event() returns trigger
language plpgsql set search_path = '' as $$
declare v_delivery public.deliveries%rowtype; v_title text;
begin
  v_title := case
    when new.kind='ocorrencia' then 'Ocorrência na entrega'
    when new.kind='prazo' then 'Prazo atualizado'
    when new.kind='situacao' then case new.status
      when 'em_preparacao' then 'Preparação iniciada'
      when 'em_rota' then 'Entrega despachada'
      when 'entregue' then 'Entrega concluída'
      when 'cancelado' then 'Entrega cancelada'
      else null end
    else null end;
  if v_title is not null then
    select * into v_delivery from public.deliveries where id=new.delivery_id;
    perform rota_private.notify_client(v_delivery.client_id,'entrega:'||new.id,
      v_title,v_delivery.destination,v_delivery.id,v_delivery.request_id);
  end if;
  return new;
end;
$$;

create function rota_private.notify_on_support_message() returns trigger
language plpgsql set search_path = '' as $$
declare v_ticket public.support_tickets%rowtype;
begin
  select * into v_ticket from public.support_tickets where id=new.ticket_id;
  if new.actor_id <> v_ticket.client_id then
    perform rota_private.notify_client(v_ticket.client_id,'atendimento:'||new.id,
      'Resposta ao chamado','Há uma atualização no seu atendimento.',v_ticket.delivery_id,null,v_ticket.id);
  end if;
  return new;
end;
$$;
revoke execute on function rota_private.notify_on_request(),rota_private.notify_on_delivery_event(),
  rota_private.notify_on_support_message() from public,anon,authenticated;

create trigger client_notice_request after insert on public.request_events
  for each row execute function rota_private.notify_on_request();
create trigger client_notice_delivery after insert on public.delivery_events
  for each row execute function rota_private.notify_on_delivery_event();
create trigger client_notice_ticket after insert on public.support_messages
  for each row execute function rota_private.notify_on_support_message();

alter table public.delivery_events drop constraint delivery_events_kind_check;
alter table public.delivery_events add constraint delivery_events_kind_check
  check (kind in ('criacao','situacao','ocorrencia','reatribuicao','solicitacao_enviada','solicitacao_aprovada','prazo'));

create function public.client_dashboard() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare v_client uuid := rota_private.require_client(); v_totals jsonb;
begin
  insert into public.client_notifications(client_id,event_key,title,message,delivery_id,request_id)
    select v_client,'atraso:'||d.id||':'||extract(epoch from d.due_at)::text,
      'Entrega atrasada',d.destination,d.id,d.request_id
    from public.deliveries d where d.client_id=v_client and d.due_at<now()
      and d.status not in ('entregue','cancelado')
    on conflict(client_id,event_key) do nothing;

  select jsonb_build_object(
    'preparing',count(*) filter(where d.status in ('pendente','em_preparacao','carregado')),
    'in_transit',count(*) filter(where d.status='em_rota'),
    'completed',count(*) filter(where d.status='entregue'),
    'late',count(*) filter(where d.due_at<now() and d.status not in ('entregue','cancelado')),
    'on_time',round(100.0 * count(*) filter(where d.delivered_at<=d.deadline_at_delivery)
      / nullif(count(*) filter(where d.delivered_at is not null and d.deadline_at_delivery is not null),0))
  ) into v_totals from public.deliveries d where d.client_id=v_client;

  return v_totals || jsonb_build_object(
    'requested',(select count(*) from public.transport_requests r where r.client_id=v_client),
    'pending',(select count(*) from public.transport_requests r where r.client_id=v_client and r.status='solicitada'),
    'unread',(select count(*) from public.client_notifications n where n.client_id=v_client and n.read_at is null)
  );
end;
$$;

create function public.mark_client_notification_read(p_id bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare v_client uuid := rota_private.require_client();
begin
  update public.client_notifications set read_at=coalesce(read_at,now())
    where id=p_id and client_id=v_client;
  if not found then raise exception 'Notificação não encontrada'; end if;
end;
$$;

create function public.client_delivery_history(p_delivery uuid)
returns table(id bigint,kind text,status text,occurred_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare v_client uuid := rota_private.require_client();
begin
  return query select e.id,e.kind,e.status,e.occurred_at
    from public.delivery_events e join public.deliveries d on d.id=e.delivery_id
    where e.delivery_id=p_delivery and d.client_id=v_client and e.kind<>'reatribuicao'
    order by e.occurred_at,e.id;
end;
$$;

create function public.client_request_history(p_request uuid)
returns table(id bigint,stage text,note text,occurred_at timestamptz)
language plpgsql stable security definer set search_path = '' as $$
declare v_client uuid := rota_private.require_client();
begin
  return query select e.id,e.stage,
    case when e.stage in ('rejeitada','cancelada') then e.note end,e.occurred_at
    from public.request_events e join public.transport_requests r on r.id=e.request_id
    where e.request_id=p_request and r.client_id=v_client order by e.id;
end;
$$;

create function public.open_support_ticket(p_delivery uuid,p_category text,p_description text)
returns uuid language plpgsql security definer set search_path = '' as $$
declare v_client uuid := rota_private.require_client(); v_id uuid;
begin
  if not exists(select 1 from public.deliveries d where d.id=p_delivery and d.client_id=v_client)
  then raise exception 'Entrega não encontrada'; end if;
  if p_category is null or p_category not in ('informacoes','problema','atraso','danificada','nao_recebida','alteracao','outros')
  then raise exception 'Selecione uma categoria válida'; end if;
  if char_length(coalesce(trim(p_description),'')) not between 5 and 1000
  then raise exception 'Descreva o chamado com 5 a 1000 caracteres'; end if;
  insert into public.support_tickets(delivery_id,client_id,category,description)
    values(p_delivery,v_client,p_category,trim(p_description)) returning id into v_id;
  return v_id;
end;
$$;

create function public.reply_support_ticket(
  p_ticket uuid,p_expected_status text,p_message text,p_status text default null
) returns void language plpgsql security definer set search_path = '' as $$
declare
  v_actor uuid := auth.uid(); v_role text; v_name text;
  v_ticket public.support_tickets%rowtype; v_status text;
begin
  select p.role,p.name into v_role,v_name from public.profiles p
    where p.id=v_actor and p.is_active for share;
  if not found or v_role not in ('cliente','despachante','supervisor')
  then raise exception 'Sem permissão para responder chamados'; end if;
  select * into v_ticket from public.support_tickets where id=p_ticket for update;
  if not found or (v_role='cliente' and v_ticket.client_id<>v_actor)
  then raise exception 'Chamado não encontrado'; end if;
  if v_ticket.status is distinct from p_expected_status
  then raise exception 'A situação do chamado mudou. Atualize antes de responder'; end if;
  if char_length(coalesce(trim(p_message),'')) not between 2 and 1000
  then raise exception 'Informe uma resposta de 2 a 1000 caracteres'; end if;

  if v_role='cliente' then
    if p_status is not null or v_ticket.status in ('resolvido','encerrado')
    then raise exception 'O cliente não pode alterar a situação ou responder a um chamado finalizado'; end if;
    v_status := case when v_ticket.status='aguardando_resposta' then 'em_atendimento' else v_ticket.status end;
  else
    v_status := coalesce(p_status,case when v_ticket.status='aberto' then 'em_atendimento' else v_ticket.status end);
    if not (
      (v_ticket.status in ('aberto','em_atendimento','aguardando_resposta')
       and v_status in ('em_atendimento','aguardando_resposta','resolvido'))
      or (v_ticket.status='resolvido' and v_status='encerrado')
    ) then raise exception 'Mudança de situação do chamado inválida'; end if;
  end if;

  update public.support_tickets set status=v_status,updated_at=now(),
    assignee_id=coalesce(assignee_id,case when v_role<>'cliente' then v_actor end),
    assignee_name=coalesce(assignee_name,case when v_role<>'cliente' then v_name end)
    where id=p_ticket;
  insert into public.support_messages(ticket_id,actor_id,actor_label,body,new_status)
    values(p_ticket,v_actor,case when v_role='cliente' then 'Cliente' else 'Equipe logística' end,
      trim(p_message),v_status);
end;
$$;

create function public.record_delivery_receipt(
  p_delivery uuid,p_outcome text,p_note text default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_client uuid := rota_private.require_client(); v_delivery public.deliveries%rowtype; v_ticket uuid;
begin
  select * into v_delivery from public.deliveries where id=p_delivery and client_id=v_client for update;
  if not found then raise exception 'Entrega não encontrada'; end if;
  if v_delivery.status<>'entregue' then raise exception 'A entrega operacional ainda não foi concluída'; end if;
  if exists(select 1 from public.delivery_receipts where delivery_id=p_delivery)
  then raise exception 'O recebimento já foi registrado'; end if;
  if p_outcome is null or p_outcome not in ('confirmado','contestado')
  then raise exception 'Escolha confirmar ou contestar o recebimento'; end if;
  if char_length(coalesce(trim(p_note),''))>1000
    or (p_outcome='contestado' and char_length(coalesce(trim(p_note),''))<5)
  then raise exception 'Descreva a contestação com 5 a 1000 caracteres'; end if;

  if p_outcome='contestado' then
    v_ticket := public.open_support_ticket(p_delivery,'nao_recebida',trim(p_note));
  end if;
  insert into public.delivery_receipts(delivery_id,client_id,outcome,note,ticket_id)
    values(p_delivery,v_client,p_outcome,nullif(trim(p_note),''),v_ticket);
  return v_ticket;
end;
$$;

create function public.change_delivery_deadline(
  p_delivery uuid,p_expected timestamptz,p_new timestamptz,p_reason text
) returns void language plpgsql security definer set search_path = '' as $$
declare v_actor uuid := auth.uid(); v_delivery public.deliveries%rowtype;
begin
  if not exists(select 1 from public.profiles p where p.id=v_actor
    and p.is_active and p.role in ('despachante','supervisor') for share)
  then raise exception 'Somente a equipe operacional pode alterar o prazo'; end if;
  select * into v_delivery from public.deliveries where id=p_delivery for update;
  if not found then raise exception 'Entrega não encontrada'; end if;
  if v_delivery.status in ('entregue','cancelado') then raise exception 'Esta entrega já foi encerrada'; end if;
  if v_delivery.due_at is distinct from p_expected then raise exception 'O prazo já mudou. Atualize a entrega'; end if;
  if p_new is null or p_new<=now() then raise exception 'Informe um prazo futuro'; end if;
  if char_length(coalesce(trim(p_reason),'')) not between 5 and 500
  then raise exception 'Informe um motivo de 5 a 500 caracteres'; end if;
  if p_new=v_delivery.due_at then return; end if;
  update public.deliveries set due_at=p_new,updated_at=now() where id=p_delivery;
  insert into public.delivery_events(delivery_id,actor,kind,note)
    values(p_delivery,v_actor,'prazo',trim(p_reason));
end;
$$;

revoke execute on function public.client_dashboard(), public.mark_client_notification_read(bigint),
  public.client_delivery_history(uuid), public.client_request_history(uuid),public.open_support_ticket(uuid,text,text),
  public.reply_support_ticket(uuid,text,text,text),public.record_delivery_receipt(uuid,text,text),
  public.change_delivery_deadline(uuid,timestamptz,timestamptz,text) from public,anon,authenticated;
grant execute on function public.client_dashboard(), public.mark_client_notification_read(bigint),
  public.client_delivery_history(uuid), public.client_request_history(uuid),public.open_support_ticket(uuid,text,text),
  public.reply_support_ticket(uuid,text,text,text),public.record_delivery_receipt(uuid,text,text),
  public.change_delivery_deadline(uuid,timestamptz,timestamptz,text) to authenticated;

commit;

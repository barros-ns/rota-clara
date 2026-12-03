begin;

create function public.update_own_profile_name(p_name text) returns text
language plpgsql security definer set search_path = '' as $$
declare v_name text := trim(p_name); v_id uuid := auth.uid();
begin
  if v_name is null or char_length(v_name) not between 2 and 80
    or v_name ~ '[[:cntrl:]]'
  then raise exception 'Informe um nome com 2 a 80 caracteres'; end if;
  update public.profiles set name=v_name where id=v_id and is_active;
  if not found then raise exception 'Acesso restrito a contas ativas'; end if;
  return v_name;
end;
$$;

-- Supabase Storage owns the object metadata. These policies protect the
-- single avatar key of each authenticated, active account.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('rota-avatars','rota-avatars',false,2097152,
  array['image/jpeg','image/png','image/webp']);

create policy rota_avatar_read on storage.objects for select to authenticated using (
  bucket_id='rota-avatars' and name=(select auth.uid())::text || '/avatar'
  and exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.is_active)
);
create policy rota_avatar_insert on storage.objects for insert to authenticated with check (
  bucket_id='rota-avatars' and name=(select auth.uid())::text || '/avatar'
  and exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.is_active)
);
create policy rota_avatar_replace on storage.objects for update to authenticated using (
  bucket_id='rota-avatars' and name=(select auth.uid())::text || '/avatar'
  and exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.is_active)
) with check (
  bucket_id='rota-avatars' and name=(select auth.uid())::text || '/avatar'
  and exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.is_active)
);
create policy rota_avatar_delete on storage.objects for delete to authenticated using (
  bucket_id='rota-avatars' and name=(select auth.uid())::text || '/avatar'
  and exists(select 1 from public.profiles p where p.id=(select auth.uid()) and p.is_active)
);

create table public.delivery_reviews (
  delivery_id uuid primary key references public.delivery_receipts(delivery_id),
  client_id uuid not null references public.profiles,
  stars smallint not null check (stars between 1 and 5),
  comment text check (char_length(comment) <= 500),
  created_at timestamptz not null default now()
);
alter table public.delivery_reviews enable row level security;
revoke all on public.delivery_reviews from public, anon, authenticated;
grant select on public.delivery_reviews to authenticated;
create policy own_review on public.delivery_reviews for select to authenticated using (
  client_id=(select auth.uid()) and exists (
    select 1 from public.profiles p where p.id=(select auth.uid()) and p.is_active and p.role='cliente'
  ) and exists (
    select 1 from public.deliveries d where d.id=delivery_id and d.client_id=(select auth.uid())
  )
);

create function public.review_delivery(p_delivery uuid,p_stars integer,p_comment text default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_client uuid := auth.uid(); v_review public.delivery_reviews; v_comment text := nullif(trim(p_comment),'');
begin
  if not exists(select 1 from public.profiles p where p.id=v_client and p.role='cliente' and p.is_active for share)
  then raise exception 'Acesso restrito ao cliente ativo'; end if;
  if p_stars is null or p_stars not between 1 and 5
    or char_length(v_comment)>500
  then raise exception 'Informe de 1 a 5 estrelas e até 500 caracteres de comentário'; end if;
  if not exists(select 1 from public.deliveries d where d.id=p_delivery
    and d.client_id=v_client and d.status='entregue' for share)
  or not exists(select 1 from public.delivery_receipts r where r.delivery_id=p_delivery
    and r.client_id=v_client and r.outcome='confirmado')
  then raise exception 'Confirme primeiro o recebimento da sua entrega'; end if;

  insert into public.delivery_reviews(delivery_id,client_id,stars,comment)
    values(p_delivery,v_client,p_stars,v_comment)
    on conflict (delivery_id) do nothing returning * into v_review;
  if not found then raise exception 'Esta entrega já foi avaliada'; end if;
  return jsonb_build_object('stars',v_review.stars,'comment',v_review.comment,'created_at',v_review.created_at);
end;
$$;

alter table public.delivery_events
  add column resolved_at timestamptz,
  add column resolved_by uuid references public.profiles,
  add constraint occurrence_resolution check (
    (resolved_at is null and resolved_by is null)
    or (kind='ocorrencia' and resolved_at is not null and resolved_by is not null)
  );
create index delivery_events_open_occurrences on public.delivery_events(delivery_id)
  where kind='ocorrencia' and resolved_at is null;

create function public.resolve_delivery_occurrence(p_event bigint) returns void
language plpgsql security definer set search_path = '' as $$
declare v_actor uuid := auth.uid();
begin
  if not exists(select 1 from public.profiles p where p.id=v_actor and p.is_active
    and p.role in ('despachante','supervisor') for share)
  then raise exception 'Somente a equipe operacional pode resolver ocorrências'; end if;
  update public.delivery_events set resolved_at=clock_timestamp(),resolved_by=v_actor
    where id=p_event and kind='ocorrencia' and resolved_at is null;
  if not found then raise exception 'Ocorrência indisponível ou já resolvida'; end if;
end;
$$;

create function public.supervisor_dashboard() returns jsonb
language plpgsql stable security definer set search_path = '' as $$
begin
  if not exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='supervisor' and p.is_active)
  then raise exception 'Acesso restrito a supervisores ativos'; end if;
  return (
    with performance as (
      select d.mode,d.driver_id,d.status,d.due_at,
        (d.delivered_at>d.deadline_at_delivery) as late
      from public.deliveries d
    ),
    requests as (
      select count(*) as total,count(*) filter(where status='solicitada') as pending,
        count(*) filter(where status='solicitada' and priority='alta') as priority_pending,
        min(created_at) filter(where status='solicitada') as oldest
      from public.transport_requests
    ),
    tickets as (
      select count(*) filter(where t.status in ('aberto','em_atendimento','aguardando_resposta')) as pending,
        min(t.created_at) filter(where t.status in ('aberto','em_atendimento','aguardando_resposta')) as oldest,
        round(avg(extract(epoch from (r.resolved_at-t.created_at)))) as mean_seconds,
        count(r.resolved_at) as resolved
      from public.support_tickets t
      left join lateral (
        select min(m.created_at) as resolved_at from public.support_messages m
        where m.ticket_id=t.id and m.new_status='resolvido'
      ) r on true
    ),
    totals as (
      select count(*) filter(where status='entregue' and late=false) as on_time,
        count(*) filter(where status='entregue' and late=true) as late_completed,
        count(*) filter(where status='entregue' and late is null) as unknown_deadline,
        count(*) filter(where status not in ('entregue','cancelado') and due_at<now()) as late_active
      from performance
    )
    select jsonb_build_object(
      'deliveries',(select to_jsonb(totals) from totals),
      'requests',(select to_jsonb(requests) from requests),
      'tickets',(select to_jsonb(tickets) from tickets),
      'open_occurrences',(select count(*) from public.delivery_events
        where kind='ocorrencia' and resolved_at is null),
      'satisfaction',(select jsonb_build_object('count',count(*),'average',round(avg(stars),2),
        'distribution',jsonb_build_array(count(*) filter(where stars=1),count(*) filter(where stars=2),
          count(*) filter(where stars=3),count(*) filter(where stars=4),count(*) filter(where stars=5)))
        from public.delivery_reviews),
      'by_mode',coalesce((select jsonb_agg(to_jsonb(g) order by g.mode) from (
        select mode, count(*) as total,
          count(*) filter(where status='entregue' and late=false) as on_time,
          count(*) filter(where status='entregue' and late=true) as late_completed,
          count(*) filter(where status not in ('entregue','cancelado') and due_at<now()) as late_active
        from performance group by mode) g),'[]'::jsonb),
      'by_driver',coalesce((select jsonb_agg(jsonb_build_object(
          'name',p.name,'total',g.total,'on_time',g.on_time,'late_completed',g.late_completed,'late_active',g.late_active)
          order by g.late_active desc,g.late_completed desc,p.name,p.id)
        from (select driver_id,count(*) as total,
            count(*) filter(where status='entregue' and late=false) as on_time,
            count(*) filter(where status='entregue' and late=true) as late_completed,
            count(*) filter(where status not in ('entregue','cancelado') and due_at<now()) as late_active
          from performance group by driver_id) g join public.profiles p on p.id=g.driver_id),'[]'::jsonb),
      'attention',coalesce((select jsonb_agg(to_jsonb(queue) order by queue.late desc,queue.due_at,queue.id) from (
        select d.id,d.destination,d.mode,d.due_at,
          (d.status not in ('entregue','cancelado') and d.due_at<now()) as late,
          o.open_count
        from public.deliveries d
        cross join lateral (select count(*) as open_count from public.delivery_events e
          where e.delivery_id=d.id and e.kind='ocorrencia' and e.resolved_at is null) o
        where (d.status not in ('entregue','cancelado') and d.due_at<now()) or o.open_count>0
        order by late desc,d.due_at,d.id limit 8) queue),'[]'::jsonb)
    )
  );
end;
$$;

revoke execute on function public.update_own_profile_name(text),public.review_delivery(uuid,integer,text),
  public.resolve_delivery_occurrence(bigint),public.supervisor_dashboard() from public,anon,authenticated;
grant execute on function public.update_own_profile_name(text),public.review_delivery(uuid,integer,text),
  public.resolve_delivery_occurrence(bigint),public.supervisor_dashboard() to authenticated;

commit;

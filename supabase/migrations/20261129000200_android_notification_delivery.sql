begin;

create table private.android_notification_devices (
  installation_id text primary key check (length(installation_id) between 20 and 128),
  recipient_id uuid not null references public.job_seeker_profiles(user_id) on delete cascade,
  unique (installation_id, recipient_id)
);
create index android_devices_recipient_idx on private.android_notification_devices(recipient_id);
create table private.android_notification_queue (
  id uuid primary key default gen_random_uuid(),
  notification_id uuid not null references public.seeker_notifications on delete cascade,
  recipient_id uuid not null,
  installation_id text not null,
  attempt integer not null default 0,
  available_at timestamptz not null default now(),
  foreign key (installation_id, recipient_id) references private.android_notification_devices(installation_id, recipient_id) on delete cascade,
  unique (notification_id, installation_id)
);
create index android_delivery_due_idx on private.android_notification_queue(available_at);
revoke all on private.android_notification_devices, private.android_notification_queue from public, anon, authenticated;
alter table private.android_notification_devices enable row level security;
alter table private.android_notification_queue enable row level security;

create function public.enable_android_notifications(p_installation_id text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  if not private.is_active_job_seeker() then raise exception 'Job seeker access required' using errcode='42501'; end if;
  -- A shared phone may change accounts. Removing the old binding also cancels its queued deliveries.
  perform pg_advisory_xact_lock(hashtextextended(p_installation_id, 0));
  delete from private.android_notification_devices where installation_id = p_installation_id and recipient_id <> auth.uid();
  insert into private.android_notification_devices values (p_installation_id, auth.uid()) on conflict do nothing;
end;
$$;
create function public.disable_android_notifications(p_installation_id text) returns void
language sql security definer set search_path = '' as $$
  delete from private.android_notification_devices where installation_id = p_installation_id and recipient_id = auth.uid()
$$;
revoke all on function public.enable_android_notifications(text), public.disable_android_notifications(text) from public, anon;
grant execute on function public.enable_android_notifications(text), public.disable_android_notifications(text) to authenticated;

create function private.queue_android_notification() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into private.android_notification_queue(notification_id, recipient_id, installation_id)
    select new.id, new.recipient_id, d.installation_id from private.android_notification_devices d where d.recipient_id = new.recipient_id;
  return new;
end;
$$;
revoke all on function private.queue_android_notification() from public, anon, authenticated;
create trigger queue_android_notification after insert on public.seeker_notifications
  for each row execute function private.queue_android_notification();

create function public.claim_android_deliveries() returns table(delivery_id uuid, notification_id uuid, recipient_id uuid, installation_id text, attempt integer)
language plpgsql security definer set search_path = '' as $$
begin
  delete from private.android_notification_queue q using public.seeker_notifications n, public.profiles p
    where n.id=q.notification_id and p.id=q.recipient_id and
      (n.read_at is not null or p.account_status <> 'active' or p.role <> 'job_seeker' or n.created_at < now()-interval '7 days'
       or (n.invitation_id is not null and not exists (select 1 from public.job_invitations i where i.id=n.invitation_id and i.status='pending')));
  return query
    with due as (
      select q.id from private.android_notification_queue q where q.available_at <= now()
      order by q.available_at, q.id limit 20 for update skip locked
    )
    update private.android_notification_queue q set attempt=q.attempt+1, available_at=now()+interval '3 minutes'
      from due where q.id=due.id returning q.id, q.notification_id, q.recipient_id, q.installation_id, q.attempt;
end;
$$;
create function public.finish_android_delivery(p_id uuid, p_attempt integer, p_outcome text) returns void
language plpgsql security definer set search_path = '' as $$
declare item private.android_notification_queue;
begin
  select * into item from private.android_notification_queue where id=p_id and attempt=p_attempt for update;
  if not found then return; end if;
  if p_outcome='expired_fid' then
    delete from private.android_notification_devices where installation_id=item.installation_id and recipient_id=item.recipient_id;
  elsif p_outcome='sent' then
    delete from private.android_notification_queue where id=p_id;
  elsif p_outcome='retry' then
    update private.android_notification_queue set available_at=now()+make_interval(mins=>least(60, 1<<least(p_attempt,6))) where id=p_id;
  else raise exception 'Unknown delivery outcome';
  end if;
end;
$$;
revoke all on function public.claim_android_deliveries(), public.finish_android_delivery(uuid,integer,text) from public, anon, authenticated;
grant execute on function public.claim_android_deliveries(), public.finish_android_delivery(uuid,integer,text) to service_role;
commit;

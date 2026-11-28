begin;

-- Private, per-seeker inbox. The app only receives rows addressed to its signed-in owner.
create table public.seeker_notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_id uuid not null references public.job_seeker_profiles(user_id) on delete cascade,
  kind text not null check (kind in ('job_invitation', 'application_status')),
  title text not null check (length(trim(title)) between 1 and 180),
  message text not null check (length(trim(message)) between 1 and 1000),
  job_id uuid references public.jobs(id) on delete set null,
  application_id uuid references public.applications(id) on delete set null,
  invitation_id uuid unique references public.job_invitations(id) on delete cascade,
  read_at timestamptz,
  created_at timestamptz not null default now(),
  check (
    (kind = 'job_invitation' and invitation_id is not null and application_id is null) or
    (kind = 'application_status' and application_id is not null and invitation_id is null)
  )
);

create index seeker_notifications_inbox_idx
  on public.seeker_notifications(recipient_id, created_at desc);

alter table public.seeker_notifications enable row level security;
revoke all on public.seeker_notifications from public, anon, authenticated;
grant select on public.seeker_notifications to authenticated;
grant update(read_at) on public.seeker_notifications to authenticated;

create policy seeker_notifications_read on public.seeker_notifications
  for select to authenticated
  using (private.is_active_job_seeker() and recipient_id = auth.uid());

create policy seeker_notifications_mark_read on public.seeker_notifications
  for update to authenticated
  using (private.is_active_job_seeker() and recipient_id = auth.uid())
  with check (private.is_active_job_seeker() and recipient_id = auth.uid());

create function private.create_job_invitation_notification() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.seeker_notifications(
    recipient_id, kind, title, message, job_id, invitation_id
  ) values (
    new.seeker_id,
    'job_invitation',
    'New job invitation',
    format('%s invited you to apply for %s.', new.company_name, new.job_title),
    new.job_id,
    new.id
  );
  return new;
end;
$$;

create trigger notify_seeker_of_job_invitation
  after insert on public.job_invitations
  for each row execute function private.create_job_invitation_notification();

create function private.create_application_status_notification() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  job_title text;
  company text;
begin
  select j.title, e.company_name into job_title, company
    from public.jobs j
    join public.employers e on e.id = j.employer_id
    where j.id = new.job_id;

  insert into public.seeker_notifications(
    recipient_id, kind, title, message, job_id, application_id
  ) values (
    new.job_seeker_id,
    'application_status',
    'Application update',
    format(
      'Your application for %s at %s is now %s.',
      coalesce(job_title, 'this job'),
      coalesce(company, 'the employer'),
      replace(new.status::text, '_', ' ')
    ),
    new.job_id,
    new.id
  );
  return new;
end;
$$;

create trigger notify_seeker_of_application_status
  after update of status on public.applications
  for each row when (old.status is distinct from new.status)
  execute function private.create_application_status_notification();

-- Existing pending invitations appear in the new inbox after deployment.
insert into public.seeker_notifications(
  recipient_id, kind, title, message, job_id, invitation_id, created_at
)
select
  i.seeker_id,
  'job_invitation',
  'New job invitation',
  format('%s invited you to apply for %s.', i.company_name, i.job_title),
  i.job_id,
  i.id,
  i.created_at
from public.job_invitations i
where i.status = 'pending'
on conflict (invitation_id) do nothing;

-- Lets the mobile stream refresh immediately while the app is open.
do $$
begin
  alter publication supabase_realtime add table public.seeker_notifications;
exception
  when duplicate_object then null;
end;
$$;

commit;

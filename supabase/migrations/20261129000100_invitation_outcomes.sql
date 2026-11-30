begin;

alter table public.job_invitations drop constraint job_invitations_status_check;
alter table public.job_invitations add constraint job_invitations_status_check
  check (status in ('pending', 'declined', 'withdrawn', 'applied'));

create function private.complete_job_invitation() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  update public.job_invitations set status = 'applied'
    where job_id = new.job_id and seeker_id = new.job_seeker_id and status = 'pending';
  return new;
end;
$$;
revoke all on function private.complete_job_invitation() from public, anon, authenticated;
create trigger complete_job_invitation after insert on public.applications
  for each row execute function private.complete_job_invitation();

update public.job_invitations i set status = 'applied' where i.status = 'pending'
  and exists (select 1 from public.applications a where a.job_id = i.job_id and a.job_seeker_id = i.seeker_id);

create or replace function public.invitation_candidates(p_job uuid, p_name text)
returns table(id uuid, full_name text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.full_name from public.profiles p
  where p.role = 'job_seeker' and p.account_status = 'active'
    and length(trim(p_name)) >= 2 and strpos(lower(p.full_name), lower(trim(p_name))) > 0
    and exists (select 1 from public.jobs j join public.employers e on e.id = j.employer_id
      where j.id = p_job and j.status = 'published' and e.is_active
        and (j.application_deadline is null or j.application_deadline > now())
        and (private.is_active_administrator() or private.manages_company(e.id)))
    and not exists (select 1 from public.applications a where a.job_id = p_job and a.job_seeker_id = p.id)
    and not exists (select 1 from public.job_invitations i where i.job_id = p_job and i.seeker_id = p.id)
  order by p.full_name, p.id limit 25
$$;

create or replace function public.invite_to_job(p_job uuid, p_seeker uuid) returns void
language plpgsql security definer set search_path = '' as $$
begin
  -- submit_application holds a shared lock on this job until the application commits.
  perform j.id from public.jobs j join public.employers e on e.id = j.employer_id
    where j.id = p_job and e.is_active and (private.is_active_administrator() or private.manages_company(e.id))
    for share of e;
  if not found then raise exception 'Posting unavailable'; end if;
  perform 1 from public.jobs where id = p_job and status = 'published'
    and (application_deadline is null or application_deadline > clock_timestamp()) for update;
  if not found then raise exception 'Posting unavailable'; end if;
  insert into public.job_invitations(job_id, seeker_id, recipient_name, job_title, company_name)
  select j.id, p.id, p.full_name, j.title, e.company_name
    from public.jobs j join public.employers e on e.id = j.employer_id
    join public.profiles p on p.id = p_seeker and p.role = 'job_seeker' and p.account_status = 'active'
    where j.id = p_job and (private.is_active_administrator() or private.manages_company(e.id))
      and not exists (select 1 from public.applications a where a.job_id = p_job and a.job_seeker_id = p_seeker)
    on conflict (job_id, seeker_id) do nothing;
  if not found then raise exception 'Invitation unavailable or already sent'; end if;
end;
$$;
commit;

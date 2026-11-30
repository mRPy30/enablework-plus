begin;
create or replace function public.send_random_job_invitations() returns integer
language plpgsql security definer set search_path = '' as $$
declare sent integer;
begin
  if not private.is_active_administrator() then
    raise exception 'Administrator access required' using errcode = '42501';
  end if;
  lock table public.job_invitations in share row exclusive mode;
  with recipients as (
    select p.id, p.full_name, 2 - count(i.id) as remaining
    from public.profiles p left join public.job_invitations i on i.seeker_id = p.id
    where p.role = 'job_seeker' and p.account_status = 'active'
    group by p.id, p.full_name having count(i.id) < 2
  )
  insert into public.job_invitations(job_id, seeker_id, recipient_name, job_title, company_name)
  select pick.id, r.id, r.full_name, pick.title, pick.company_name
  from recipients r cross join lateral (
    select company_job.* from (
      select distinct on (e.id) j.id, j.title, e.company_name
      from public.jobs j join public.employers e on e.id = j.employer_id
      where e.is_active and j.status = 'published'
        and (j.application_deadline is null or j.application_deadline > clock_timestamp())
        and not exists (
          select 1 from public.applications a join public.jobs previous on previous.id = a.job_id
          where a.job_seeker_id = r.id and previous.employer_id = e.id
        )
        and not exists (
          select 1 from public.job_invitations i join public.jobs previous on previous.id = i.job_id
          where i.seeker_id = r.id and previous.employer_id = e.id
        )
      order by e.id, random()
    ) company_job order by random() limit r.remaining
  ) pick on conflict (job_id, seeker_id) do nothing;
  get diagnostics sent = row_count;
  return sent;
end;
$$;
revoke all on function public.send_random_job_invitations() from public, anon;
grant execute on function public.send_random_job_invitations() to authenticated;
commit;


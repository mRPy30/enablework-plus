begin;
create or replace function public.admin_invitation_candidates(p_job uuid, p_name text default '')
returns table(id uuid, full_name text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.full_name
  from public.jobs j
  join public.employers e on e.id = j.employer_id
  cross join public.profiles p
  where private.is_active_administrator()
    and j.id = p_job and j.status = 'published' and e.is_active
    and (j.application_deadline is null or j.application_deadline > now())
    and p.role = 'job_seeker' and p.account_status = 'active'
    and strpos(lower(p.full_name), lower(trim(coalesce(p_name, '')))) > 0
    and not exists (
      select 1 from public.applications a join public.jobs prior on prior.id = a.job_id
      where a.job_seeker_id = p.id and prior.employer_id = e.id
    )
    and not exists (
      select 1 from public.job_invitations i
      where i.seeker_id = p.id and i.job_id = j.id
    )
  order by lower(p.full_name), p.id limit 50;
$$;
revoke all on function public.admin_invitation_candidates(uuid,text) from public, anon;
grant execute on function public.admin_invitation_candidates(uuid,text) to authenticated;
commit;

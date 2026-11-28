begin;
create table public.employer_members (
 user_id uuid primary key references public.profiles on delete cascade,
 employer_id uuid not null references public.employers on delete restrict
);
alter table public.employer_members enable row level security;
revoke all on public.employer_members from public, anon, authenticated;
create function private.manages_company(company uuid) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.employer_members m join public.profiles p on p.id=m.user_id
 join public.employers e on e.id=m.employer_id where m.user_id=auth.uid()
 and e.id=company and e.is_active and p.role='employer' and p.account_status='active')
$$;
revoke all on function private.manages_company(uuid) from public,anon;
grant execute on function private.manages_company(uuid) to authenticated;
create or replace function private.handle_new_user() returns trigger
language plpgsql security definer set search_path='' as $$
declare company uuid;
begin
 if new.raw_app_meta_data->>'enablework_role'='employer' then
   select id into strict company from public.employers where id=(new.raw_app_meta_data->>'company_id')::uuid and is_active for share;
   insert into public.profiles(id,role,full_name) values(new.id,'employer',left(coalesce(new.raw_user_meta_data->>'full_name',''),120));
   insert into public.employer_members values(new.id,company);
 else
   insert into public.profiles(id,role,full_name) values(new.id,'job_seeker',left(coalesce(new.raw_user_meta_data->>'full_name',''),120));
   insert into public.job_seeker_profiles(user_id) values(new.id);
   insert into public.accessibility_preferences(user_id) values(new.id);
 end if;
 return new;
end; $$;
create policy employer_company on public.employers for select to authenticated using(private.manages_company(id));
create policy employer_jobs on public.jobs for select to authenticated using(private.manages_company(employer_id));
create policy employer_create on public.jobs for insert to authenticated with check(private.manages_company(employer_id));
create policy employer_edit on public.jobs for update to authenticated using(private.manages_company(employer_id)) with check(private.manages_company(employer_id));
create or replace function public.set_job_status(p_job_id uuid, p_status public.job_status) returns void
language plpgsql security definer set search_path = '' as $$
declare employer uuid; active boolean; j public.jobs%rowtype;
begin
 if not private.is_active_administrator() and not exists(select 1 from public.jobs where id=p_job_id and private.manages_company(employer_id)) then raise exception 'Not authorized' using errcode='42501'; end if;
 select employer_id into employer from public.jobs where id=p_job_id;
 select is_active into active from public.employers where id=employer for share;
 select * into j from public.jobs where id=p_job_id for update;
 if j.id is null then raise exception 'Job not found' using errcode='P0002'; end if;
 if p_status is null or (p_status='published' and (not coalesce(active,false) or
   (j.application_deadline is not null and j.application_deadline <= clock_timestamp()))) then
   raise exception 'Job cannot be published' using errcode='23514'; end if;
 if p_status='draft' and exists(select 1 from public.applications where job_id=p_job_id) then
   raise exception 'A job with applications cannot return to draft' using errcode='23514'; end if;
 update public.jobs set status=p_status, published_at=case when p_status='published'
   then coalesce(published_at,now()) else published_at end, updated_by=auth.uid() where id=p_job_id;
end; $$;
create table public.job_invitations (
 id uuid primary key default gen_random_uuid(), job_id uuid not null references public.jobs,
 seeker_id uuid not null references public.job_seeker_profiles(user_id) on delete cascade,
 sent_by uuid not null default auth.uid() references public.profiles,
 recipient_name text not null, job_title text not null, company_name text not null,
 status text not null default 'pending' check(status in ('pending','declined','withdrawn')),
 created_at timestamptz not null default now(), unique(job_id,seeker_id)
);
alter table public.job_invitations enable row level security;
revoke all on public.job_invitations from public, anon, authenticated;
grant select on public.job_invitations to authenticated;
create policy read_invitations on public.job_invitations for select to authenticated using(
 private.is_active_administrator() or (private.is_active_job_seeker() and seeker_id=auth.uid())
 or exists(select 1 from public.jobs j where j.id=job_id and private.manages_company(j.employer_id)));
create function public.invitation_candidates(p_job uuid,p_name text) returns table(id uuid,full_name text)
language sql stable security definer set search_path='' as $$
 select p.id,p.full_name from public.profiles p where p.role='job_seeker' and p.account_status='active'
 and length(trim(p_name))>=2 and strpos(lower(p.full_name),lower(trim(p_name)))>0
 and exists(select 1 from public.jobs j where j.id=p_job and (private.is_active_administrator() or private.manages_company(j.employer_id)))
 order by p.full_name,p.id limit 25
$$;
create function public.invite_to_job(p_job uuid,p_seeker uuid) returns void
language plpgsql security definer set search_path='' as $$
begin
 insert into public.job_invitations(job_id,seeker_id,recipient_name,job_title,company_name)
 select j.id,p.id,p.full_name,j.title,e.company_name from public.jobs j join public.employers e on e.id=j.employer_id
 cross join public.profiles p where p.id=p_seeker and p.role='job_seeker' and p.account_status='active'
 and j.id=p_job and j.status='published' and e.is_active and (j.application_deadline is null or j.application_deadline>now())
 and (private.is_active_administrator() or private.manages_company(e.id))
 on conflict(job_id,seeker_id) do nothing;
 if not found then raise exception 'Invitation unavailable or already sent'; end if;
end; $$;
create function public.close_job_invitation(p_id uuid,p_status text) returns void
language plpgsql security definer set search_path='' as $$
begin
 update public.job_invitations i set status=p_status from public.jobs j where i.id=p_id and i.job_id=j.id and i.status='pending'
 and ((p_status='declined' and i.seeker_id=auth.uid() and private.is_active_job_seeker())
 or (p_status='withdrawn' and (private.is_active_administrator() or private.manages_company(j.employer_id))));
 if not found then raise exception 'Invitation unavailable'; end if;
end; $$;
revoke all on function public.invitation_candidates(uuid,text),public.invite_to_job(uuid,uuid),public.close_job_invitation(uuid,text) from public,anon;
grant execute on function public.invitation_candidates(uuid,text),public.invite_to_job(uuid,uuid),public.close_job_invitation(uuid,text) to authenticated;
commit;

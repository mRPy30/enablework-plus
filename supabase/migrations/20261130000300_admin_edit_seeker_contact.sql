begin;
create or replace function public.admin_edit_seeker_contact(p_id uuid,p_name text,p_phone text) returns void
language plpgsql security definer set search_path='' as $$
begin
  if not private.is_active_administrator() then
    raise exception 'Administrator access required' using errcode='42501';
  end if;
  if coalesce(length(trim(p_name)),0) not between 1 and 120 or length(trim(p_phone)) > 32 then
    raise exception 'Invalid contact details' using errcode='22023';
  end if;
  update public.profiles set full_name=trim(p_name), phone=nullif(trim(p_phone),'')
    where id=p_id and role='job_seeker';
  if not found then raise exception 'Job seeker unavailable' using errcode='P0002'; end if;
end;
$$;
revoke all on function public.admin_edit_seeker_contact(uuid,text,text) from public,anon;
grant execute on function public.admin_edit_seeker_contact(uuid,text,text) to authenticated;
commit;

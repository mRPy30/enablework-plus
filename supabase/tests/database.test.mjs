import assert from 'node:assert/strict';
import { readFile, readdir } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';
import { configuration } from './support/local-services.mjs';

const db = new PGlite(); // In-memory only: no host, URL, credential or remote connection.
let passed = 0;
const seeker = '10000000-0000-4000-8000-000000000001';
const other = '10000000-0000-4000-8000-000000000002';
const admin = '10000000-0000-4000-8000-000000000003';
const company = '20000000-0000-4000-8000-000000000001';
const job = '30000000-0000-4000-8000-000000000001';
const draft = '30000000-0000-4000-8000-000000000002';
const expired = '30000000-0000-4000-8000-000000000003';
const one = async (sql, args = []) => (await db.query(sql, args)).rows[0];
async function test(name, fn) { await fn(); passed++; console.log(`PASS ${name}`); }
async function asUser(id, fn, role = 'authenticated') {
  await db.exec('begin');
  try {
    await db.query("select set_config('request.jwt.claim.sub',$1,true)", [id ?? '']);
    await db.exec(`set local role ${role}`);
    const value = await fn();
    await db.exec('commit');
    return value;
  } catch (error) { await db.exec('rollback'); throw error; }
}
const denied = async (id, sql, args = [], code = '42501', role) =>
  assert.rejects(asUser(id, () => db.query(sql, args), role), error => error.code === code);

try {
  await db.exec(await readFile(new URL('./support/managed-schemas.sql', import.meta.url), 'utf8'));
  const directory = new URL('../migrations/', import.meta.url);
  const migrations = (await readdir(directory)).filter(x => x.endsWith('.sql')).sort();
  const legacyPreferencesUser = '10000000-0000-4000-8000-000000000099';
  let preferencePoliciesBefore;
  for (const name of migrations) {
    if (name === '20261109000700_accessibility_preferences.sql') {
      await db.query('insert into auth.users(id,raw_user_meta_data) values ($1,$2)',[legacyPreferencesUser,{full_name:'Dummy legacy settings'}]);
      await db.query('update public.accessibility_preferences set text_scale=1.75,high_contrast=true,reduce_motion=true where user_id=$1',[legacyPreferencesUser]);
      preferencePoliciesBefore = (await db.query("select policyname,qual,with_check from pg_policies where schemaname='public' and tablename='accessibility_preferences' order by policyname")).rows;
    }
    await db.exec(await readFile(new URL(name, directory), 'utf8'));
    console.log(`APPLIED ${name}`);
  }
  console.log(`PostgreSQL: ${(await one('select version() as version')).version}`);
  await test('007 preserves pre-migration values and supplies defaults',async()=>{
    const row=await one('select * from public.accessibility_preferences where user_id=$1',[legacyPreferencesUser]);
    assert.equal(Number(row.text_scale),1.75);assert.equal(row.high_contrast,true);assert.equal(row.reduce_motion,true);
    assert.deepEqual(row.accessibility_needs,[]);assert.deepEqual(row.enabled_features,[]);assert.equal(row.preferences_reviewed,false);
  });
  await test('007 leaves owner-only policies unchanged',async()=>{
    assert.deepEqual((await db.query("select policyname,qual,with_check from pg_policies where schemaname='public' and tablename='accessibility_preferences' order by policyname")).rows,preferencePoliciesBefore);
  });
  await db.query('delete from auth.users where id=$1',[legacyPreferencesUser]);

  await test('all application tables enable RLS', async () => {
    const row = await one("select count(*)::int n, bool_and(relrowsecurity) secure from pg_class where relnamespace='public'::regnamespace and relkind='r'");
    assert.equal(row.n, 16); assert.equal(row.secure, true);
  });
  await db.query('insert into auth.users(id,raw_user_meta_data) values ($1,$2),($3,$4),($5,$6)', [
    seeker, {full_name:'Dummy Seeker A', role:'system_administrator'},
    other, {full_name:'Dummy Seeker B'}, admin, {full_name:'Dummy Administrator'}]);
  await test('forged signup metadata cannot create an administrator', async () => {
    assert.equal((await one('select role from public.profiles where id=$1',[seeker])).role,'job_seeker');
  });
  await test('signup creates seeker and preference rows', async () => {
    assert.equal((await one('select count(*)::int n from public.accessibility_preferences')).n,3);
  });
  await db.query('select private.bootstrap_administrator($1)',[admin]);
  await test('trusted bootstrap removes seeker-only rows', async () => {
    assert.equal((await one('select role from public.profiles where id=$1',[admin])).role,'system_administrator');
    assert.equal((await one('select count(*)::int n from public.job_seeker_profiles where user_id=$1',[admin])).n,0);
  });
  await test('public bootstrap execute revoked', () => denied(seeker,'select private.bootstrap_administrator($1)',[seeker]));
  await test('service role cannot bootstrap administrator', () => denied(null,'select private.bootstrap_administrator($1)',[seeker],'42501','service_role'));
  await test('role column not client writable', () => denied(seeker,"update public.profiles set role='system_administrator' where id=$1",[seeker]));
  await test('account status not client writable', () => denied(seeker,"update public.profiles set account_status='suspended' where id=$1",[other]));
  await test('profile insertion forbidden', () => denied(seeker,'insert into public.profiles(id) values($1)',[seeker]));
  await test('own profile readable; another profile hidden', async () => {
    assert.equal((await asUser(seeker,()=>one('select count(*)::int n from public.profiles'))).n,1);
  });
  await test('cross-user profile update changes no rows', async () => {
    assert.equal((await asUser(seeker,()=>db.query("update public.profiles set full_name='Forged' where id=$1 returning id",[other]))).rows.length,0);
  });
  await test('owner profile edit succeeds', async () => {
    await asUser(seeker,()=>db.query("update public.profiles set full_name='Dummy Seeker A updated' where id=$1",[seeker]));
  });
  await test('administrator reads seekers but not their preferences', async () => {
    assert.equal((await asUser(admin,()=>one('select count(*)::int n from public.job_seeker_profiles'))).n,2);
    assert.equal((await asUser(admin,()=>one('select count(*)::int n from public.accessibility_preferences'))).n,0);
  });
  await test('cross-user preferences hidden', async () => {
    assert.equal((await asUser(seeker,()=>one('select count(*)::int n from public.accessibility_preferences'))).n,1);
  });
  await test('accessibility text scale bounded', () => denied(seeker,'update public.accessibility_preferences set text_scale=3 where user_id=$1',[seeker],'23514'));
  await test('anonymous profile access denied', () => denied(null,'select * from public.profiles',[],'42501','anon'));

  await db.query('insert into public.employers(id,company_name,created_by,updated_by) values($1,$2,$3,$3)',[company,'Dummy Company Only',admin]);
  await db.query(`insert into public.jobs(id,employer_id,title,description,qualifications,employment_type,work_arrangement,created_by,updated_by)
    values ($1,$4,'Dummy Open Job','Dummy description','Dummy skills','full_time','remote',$5,$5),
    ($2,$4,'Dummy Draft','Dummy description','Dummy skills','part_time','onsite',$5,$5),
    ($3,$4,'Dummy Expired','Dummy description','Dummy skills','contract','hybrid',$5,$5)`,[job,draft,expired,company,admin]);
  await asUser(admin,()=>db.query('select public.set_job_status($1,$2)',[job,'published']));
  await db.query("update public.jobs set status='published',published_at=now()-interval '2 days',application_deadline=now()-interval '1 day' where id=$1",[expired]);
  await test('batch invitation quota and retry are enforced by account and company', async () => {
    const run = 'select public.send_random_job_invitations() as sent';
    await denied(seeker, run);
    await db.exec('begin');
    try {
      await db.query("select set_config('request.jwt.claim.sub',$1,true)", [admin]);
      await db.exec('set local role authenticated');
      // Two active seekers and only one company with a current published job.
      assert.equal((await one(run)).sent, 2);
      assert.equal((await one(run)).sent, 0);
      assert.equal((await one('select count(distinct seeker_id)::int as n from public.job_invitations')).n, 2);
    } finally {
      await db.exec('rollback');
    }
  });
  await test('seekers see open jobs, not drafts or expired jobs', async () => {
    assert.equal((await asUser(seeker,()=>one('select count(*)::int n from public.jobs'))).n,1);
  });
  await test('creating a company record alone does not create a login', async () => {
    assert.equal((await one('select count(*)::int n from auth.users')).n,3);
    assert.equal((await asUser(seeker,()=>one('select count(*)::int n from public.employers'))).n,1);
  });
  await test('seeker employer creation denied', () => denied(seeker,"insert into public.employers(company_name) values('Forbidden')"));
  await test('seeker job creation denied', () => denied(seeker,"insert into public.jobs(employer_id,title,description,qualifications,employment_type,work_arrangement) values($1,'Bad','Bad','Bad','full_time','remote')",[company]));
  await test('direct publication denied even to frontend admin', () => denied(admin,"update public.jobs set status='published' where id=$1",[draft]));
  await test('seeker status RPC denied', () => denied(seeker,'select public.set_job_status($1,$2)',[draft,'published']));
  await test('job salary constraint enforced', () => denied(admin,'update public.jobs set salary_min=10,salary_max=1 where id=$1',[job],'23514'));
  await test('administrator content update allowed', () => asUser(admin,()=>db.query("update public.jobs set title='Updated Dummy Job' where id=$1",[job])));

  const begin = async id => (await asUser(id,()=>one("select * from public.begin_resume_upload('Dummy test PDF')")));
  const resume = await begin(seeker);
  const foreignResume = await begin(other);
  const unused = await begin(seeker);
  const objectInsert = 'insert into storage.objects(bucket_id,name,owner_id,metadata) values($1,$2,$3,$4)';
  await test('private resume bucket and PDF limit configured', async () => {
    const bucket = await one("select * from storage.buckets where id='resumes'");
    assert.equal(bucket.public,false); assert.equal(Number(bucket.file_size_limit),5242880);
    assert.deepEqual(bucket.allowed_mime_types,['application/pdf']);
  });
  await test('own predetermined upload allowed', () => asUser(seeker,()=>db.query(objectInsert,['resumes',resume.storage_path,seeker,{size:100,mimetype:'application/pdf'}])));
  await test('cross-user storage upload denied', () => denied(other,objectInsert,['resumes',unused.storage_path,other,{size:100,mimetype:'application/pdf'}]));
  await test('owner_id spoof denied', () => denied(other,objectInsert,['resumes',foreignResume.storage_path,seeker,{size:100,mimetype:'application/pdf'}]));
  await test('unregistered object path denied', () => denied(seeker,objectInsert,['resumes',`${seeker}/unregistered.pdf`,seeker,{size:100}]));
  await test('anonymous storage read returns no rows', async () => {
    assert.equal((await asUser(null,()=>one('select count(*)::int n from storage.objects'),'anon')).n,0);
  });
  await test('another seeker cannot read object', async () => {
    assert.equal((await asUser(other,()=>one('select count(*)::int n from storage.objects'))).n,0);
  });
  await test('admin cannot read unsubmitted resume', async () => {
    assert.equal((await asUser(admin,()=>one('select count(*)::int n from public.resumes'))).n,0);
    assert.equal((await asUser(admin,()=>one('select count(*)::int n from storage.objects'))).n,0);
  });
  await test('seeker cannot mark file ready directly', () => denied(seeker,"update public.resumes set upload_status='ready',size_bytes=100 where id=$1",[resume.id]));
  await test('seeker cannot call server finalizer', () => denied(seeker,'select public.finalize_resume_upload($1)',[resume.id]));
  await test('pending resume cannot be submitted', () => denied(seeker,'select public.submit_application($1,$2)',[job,resume.id]));
  await test('missing storage object cannot finalize', () => assert.rejects(db.query('select public.finalize_resume_upload($1)',[unused.id]),e=>e.code==='23514'));
  await asUser(null,()=>db.query('select public.finalize_resume_upload($1)',[resume.id]),'service_role');
  await test('server finalizer records ready size', async () => {
    const row=await one('select upload_status,size_bytes from public.resumes where id=$1',[resume.id]);
    assert.equal(row.upload_status,'ready'); assert.equal(Number(row.size_bytes),100);
  });
  await test('storage update/overwrite forbidden', async () => {
    assert.equal((await asUser(seeker,()=>db.query("update storage.objects set metadata='{}' where name=$1 returning id",[resume.storage_path]))).rows.length,0);
  });
  await test('foreign resume cannot be submitted', () => denied(other,'select public.submit_application($1,$2)',[job,resume.id]));
  await test('draft job submission rejected', () => denied(seeker,'select public.submit_application($1,$2)',[draft,resume.id],'23514'));
  await test('expired job submission rejected', () => denied(seeker,'select public.submit_application($1,$2)',[expired,resume.id],'23514'));
  const token = 'fixture-installation-token-for-job-seeker-A';
  await asUser(seeker,()=>db.query('select public.enable_android_notifications($1)',[token]));
  await asUser(admin,()=>db.query('select public.invite_to_job($1,$2)',[job,seeker]));
  await test('private Android deliveries are leased once and can be retried',async()=>{
    await denied(seeker,'select * from public.claim_android_deliveries()');
    const delivery=await asUser(null,()=>one('select * from public.claim_android_deliveries()'),'service_role');
    assert.equal(delivery.installation_id,token);
    assert.equal(delivery.recipient_id,seeker);
    assert.equal((await db.query('select * from public.claim_android_deliveries()')).rows.length,0);
    await db.query("select public.finish_android_delivery($1,$2,'retry')",[delivery.delivery_id,delivery.attempt]);
    assert.equal((await one('select available_at>now() as later from private.android_notification_queue where id=$1',[delivery.delivery_id])).later,true);
    await asUser(seeker,()=>db.query('select public.disable_android_notifications($1)',[token]));
    assert.equal((await one('select count(*)::int n from private.android_notification_queue')).n,0);
  });
  const application = (await asUser(seeker,()=>one('select public.submit_application($1,$2) id',[job,resume.id]))).id;
  await test('applying completes the invitation and excludes the seeker from future invites',async()=>{
    assert.equal((await asUser(seeker,()=>one('select status from public.job_invitations where job_id=$1',[job]))).status,'applied');
    assert.equal((await asUser(admin,()=>db.query("select * from public.invitation_candidates($1,'Dummy') where id=$2",[job,seeker]))).rows.length,0);
    await denied(admin,'select public.invite_to_job($1,$2)',[job,seeker],'P0001');
    await asUser(seeker,()=>db.query('update public.seeker_notifications set read_at=now() where job_id=$1',[job]));
  });
  await test('duplicate application rejected', () => denied(seeker,'select public.submit_application($1,$2)',[job,resume.id],'23505'));
  await test('application owner reads own, other seeker sees none', async () => {
    assert.equal((await asUser(seeker,()=>one('select count(*)::int n from public.applications'))).n,1);
    assert.equal((await asUser(other,()=>one('select count(*)::int n from public.applications'))).n,0);
  });
  await test('application direct writes forbidden', () => denied(seeker,"update public.applications set status='hired' where id=$1",[application]));
  await test('application direct insert forbidden', () => denied(seeker,'insert into public.applications(job_id,job_seeker_id,resume_id) values($1,$2,$3)',[draft,seeker,resume.id]));
  await test('cross-owner composite FK enforced even for trusted SQL', () => assert.rejects(db.query('insert into public.applications(job_id,job_seeker_id,resume_id) values($1,$2,$3)',[draft,other,resume.id]),e=>e.code==='23503'));
  await test('admin reads submitted resume only', async () => {
    assert.equal((await asUser(admin,()=>one('select count(*)::int n from public.resumes'))).n,1);
    assert.equal((await asUser(admin,()=>one('select count(*)::int n from storage.objects'))).n,1);
  });
  await test('submitted resume cannot enter deletion', () => denied(seeker,'select public.begin_resume_deletion($1)',[resume.id],'23503'));
  await test('submitted storage object cannot be deleted', async () => {
    assert.equal((await asUser(seeker,()=>db.query('delete from storage.objects where name=$1 returning id',[resume.storage_path]))).rows.length,0);
  });
  await test('invalid application transition rejected', () => denied(admin,'select public.set_application_status($1,$2)',[application,'hired'],'23514'));
  await test('valid application transitions accepted', async () => {
    for (const status of ['under_review','shortlisted','hired']) await asUser(admin,()=>db.query('select public.set_application_status($1,$2)',[application,status]));
  });
  await test('application status updates create a private seeker notification', async () => {
    const rows=await asUser(seeker,()=>db.query("select kind,title,message from public.seeker_notifications where application_id=$1 order by created_at",[application]));
    assert.equal(rows.rows.length,3);
    assert.deepEqual(rows.rows.map(row=>row.kind),['application_status','application_status','application_status']);
    assert.match(rows.rows.at(-1).message,/hired/);
    assert.equal((await asUser(other,()=>one('select count(*)::int n from public.seeker_notifications where application_id=$1',[application]))).n,0);
  });
  await test('terminal status cannot reopen', () => denied(admin,'select public.set_application_status($1,$2)',[application,'submitted'],'23514'));
  await asUser(admin,()=>db.query('select public.set_job_status($1,$2)',[job,'inactive']));
  await test('historical jobs visible only to their applicants', async () => {
    assert.equal((await asUser(seeker,()=>one('select count(*)::int n from public.jobs where id=$1',[job]))).n,1);
    assert.equal((await asUser(other,()=>one('select count(*)::int n from public.jobs where id=$1',[job]))).n,0);
  });
  await test('job with application cannot return to draft', () => denied(admin,'select public.set_job_status($1,$2)',[job,'draft'],'23514'));
  await test('inactive employer blocks publishing', async () => {
    await asUser(admin,()=>db.query('update public.employers set is_active=false where id=$1',[company]));
    await denied(admin,'select public.set_job_status($1,$2)',[draft,'published'],'23514');
  });
  await test('owner can set current ready resume', () => asUser(seeker,()=>db.query('select public.set_current_resume($1)',[resume.id])));
  await test('other user cannot set current resume', () => denied(other,'select public.set_current_resume($1)',[resume.id]));
  await test('current flag cannot be changed directly', () => denied(seeker,'update public.resumes set is_current=true where id=$1',[unused.id]));
  await test('cross-user metadata hidden', async () => {
    assert.equal((await asUser(other,()=>one('select count(*)::int n from public.resumes where id=$1',[resume.id]))).n,0);
  });
  await test('unused resume deletion workflow succeeds', async () => {
    await asUser(seeker,()=>db.query('select public.begin_resume_deletion($1)',[unused.id]));
    await asUser(seeker,()=>db.query('select public.complete_resume_deletion($1)',[unused.id]));
    assert.equal((await one('select count(*)::int n from public.resumes where id=$1',[unused.id])).n,0);
  });
  await test('admin cannot change own account through seeker status RPC', () => denied(admin,'select public.set_job_seeker_status($1,$2)',[admin,'suspended'],'P0002'));
  await asUser(admin,()=>db.query('select public.set_job_seeker_status($1,$2)',[seeker,'suspended']));
  await test('suspension immediately denies profile/application/storage access', async () => {
    for (const table of ['profiles','job_seeker_profiles','accessibility_preferences','applications','resumes'])
      assert.equal((await asUser(seeker,()=>one(`select count(*)::int n from public.${table}`))).n,0);
    assert.equal((await asUser(seeker,()=>one('select count(*)::int n from storage.objects'))).n,0);
  });
  await test('suspended user cannot invoke seeker operations', () => denied(seeker,"select public.begin_resume_upload('Blocked')"));
  await test('seeker cannot restore self', () => denied(seeker,'select public.set_job_seeker_status($1,$2)',[seeker,'active']));
  await asUser(admin,()=>db.query('select public.set_job_seeker_status($1,$2)',[seeker,'active']));
  await test('trusted bootstrap refuses seeker with submissions', () => assert.rejects(db.query('select private.bootstrap_administrator($1)',[seeker]),e=>e.code==='23514'));
  await test('all application security-definer functions pin search_path', async () => {
    const result=await db.query("select proname,proconfig from pg_proc where prosecdef and pronamespace in ('public'::regnamespace,'private'::regnamespace)");
    assert.ok(result.rows.length>10);
    for (const row of result.rows) assert.ok(row.proconfig?.some(x=>x.startsWith('search_path=')),row.proname);
  });
  await test('default PUBLIC cannot execute privileged public functions', async () => {
    const result=await db.query("select proname,has_function_privilege('anon',oid,'EXECUTE') allowed from pg_proc where prosecdef and pronamespace='public'::regnamespace");
    for(const row of result.rows) assert.equal(row.allowed,false,row.proname);
  });
  await test('administrator cannot acquire a seeker child row', () => assert.rejects(
    db.query('insert into public.job_seeker_profiles(user_id) values($1)',[admin]), e=>e.code==='23514'));
  await test('local service guard rejects hosted API before credentials or connections', async () => {
    const old=process.env.SUPABASE_LOCAL_API_URL;
    process.env.SUPABASE_LOCAL_API_URL='https://example.supabase.co';
    try { assert.throws(()=>configuration(),/Refusing non-local API/); }
    finally { if(old===undefined) delete process.env.SUPABASE_LOCAL_API_URL; else process.env.SUPABASE_LOCAL_API_URL=old; }
  });
  await test('local service guard rejects hosted SQL destination', async () => {
    const names=['SUPABASE_LOCAL_API_URL','SUPABASE_LOCAL_PUBLIC_KEY','SUPABASE_LOCAL_SECRET_KEY','SUPABASE_LOCAL_DB_URL'];
    const old=Object.fromEntries(names.map(n=>[n,process.env[n]]));
    Object.assign(process.env,{SUPABASE_LOCAL_API_URL:'http://127.0.0.1:54321',SUPABASE_LOCAL_PUBLIC_KEY:'dummy',
      SUPABASE_LOCAL_SECRET_KEY:'dummy',SUPABASE_LOCAL_DB_URL:'postgresql://dummy:dummy@example.test:54322/postgres'});
    try { assert.throws(()=>configuration(),/Refusing non-local database/); }
    finally { for(const n of names) { if(old[n]===undefined) delete process.env[n]; else process.env[n]=old[n]; } }
  });
  await test('local SQL guard rejects query-based connection overrides', async () => {
    const names=['SUPABASE_LOCAL_API_URL','SUPABASE_LOCAL_PUBLIC_KEY','SUPABASE_LOCAL_SECRET_KEY','SUPABASE_LOCAL_DB_URL'];
    const old=Object.fromEntries(names.map(n=>[n,process.env[n]]));
    Object.assign(process.env,{SUPABASE_LOCAL_API_URL:'http://127.0.0.1:54321',SUPABASE_LOCAL_PUBLIC_KEY:'dummy',
      SUPABASE_LOCAL_SECRET_KEY:'dummy',SUPABASE_LOCAL_DB_URL:'postgresql://127.0.0.1:54322/postgres?host=example.test'});
    try { assert.throws(()=>configuration(),/Refusing non-local database/); }
    finally { for(const n of names) { if(old[n]===undefined) delete process.env[n]; else process.env[n]=old[n]; } }
  });
  const badMime=await begin(seeker);
  await asUser(seeker,()=>db.query(objectInsert,['resumes',badMime.storage_path,seeker,{size:100}]));
  await test('server finalization rejects missing MIME metadata',()=>assert.rejects(
    db.query('select public.finalize_resume_upload($1)',[badMime.id]),e=>e.code==='23514'));
  const badSize=await begin(seeker);
  await asUser(seeker,()=>db.query(objectInsert,['resumes',badSize.storage_path,seeker,{size:5242881,mimetype:'application/pdf'}]));
  await test('server finalization rejects oversized object metadata',()=>assert.rejects(
    db.query('select public.finalize_resume_upload($1)',[badSize.id]),e=>e.code==='23514'));
  const disposable=await begin(seeker);
  await asUser(seeker,()=>db.query(objectInsert,['resumes',disposable.storage_path,seeker,{size:100,mimetype:'application/pdf'}]));
  await db.query('select public.finalize_resume_upload($1)',[disposable.id]);
  await test('partial unique index rejects multiple current resumes',()=>assert.rejects(
    db.query('update public.resumes set is_current=true where id=$1',[disposable.id]),e=>e.code==='23505'));
  await test('selecting a new current resume clears the previous one',async()=>{
    await asUser(seeker,()=>db.query('select public.set_current_resume($1)',[disposable.id]));
    assert.equal((await one('select count(*)::int n from public.resumes where job_seeker_id=$1 and is_current',[seeker])).n,1);
    assert.equal((await one('select is_current from public.resumes where id=$1',[resume.id])).is_current,false);
  });
  await asUser(seeker,()=>db.query('select public.begin_resume_deletion($1)',[disposable.id]));
  await test('metadata cannot disappear before the Storage object',()=>denied(seeker,
    'select public.complete_resume_deletion($1)',[disposable.id],'23514'));
  await test('deletion permits removing only a marked unattached object',async()=>{
    assert.equal((await asUser(seeker,()=>db.query('delete from storage.objects where name=$1 returning id',[disposable.storage_path]))).rows.length,1);
    await asUser(seeker,()=>db.query('select public.complete_resume_deletion($1)',[disposable.id]));
  });
  await test('frontend roles cannot create schema objects', async () => {
    for (const role of ['anon','authenticated']) {
      for (const schema of ['public','private']) {
        assert.equal((await one('select has_schema_privilege($1,$2,$3) allowed',[role,schema,'CREATE'])).allowed,false);
      }
    }
  });

  const ownProfile=await asUser(seeker,()=>one('select public.my_job_seeker_profile() value'));
  const version=ownProfile.value.profile.updated_at;
  await test('workspace profile read contains only the caller',async()=>{
    assert.equal(ownProfile.value.profile.id,seeker);assert.equal(ownProfile.value.details.user_id,seeker);
    assert.equal((await asUser(other,()=>one('select public.my_job_seeker_profile() value'))).value.profile.id,other);
  });
  await test('administrator cannot use seeker workspace RPC',()=>denied(admin,'select public.my_job_seeker_profile()'));
  await test('anonymous cannot use workspace RPC',()=>denied(null,'select public.my_job_seeker_profile()',[],'42501','anon'));
  await test('atomic profile save rejects role injection',()=>denied(seeker,
    'select public.save_my_job_seeker_profile($1,$2,$3)',[{full_name:'Dummy',role:'system_administrator'},{},version],'23514'));
  await test('atomic profile save rejects foreign owner selectors',()=>denied(seeker,
    'select public.save_my_job_seeker_profile($1,$2,$3)',[{full_name:'Dummy'},{user_id:other},version],'23514'));
  await test('invalid detail rolls back identity edit',async()=>{
    await denied(seeker,'select public.save_my_job_seeker_profile($1,$2,$3)',
      [{full_name:'Should not persist'},{headline:'x'.repeat(181)},version],'23514');
    assert.equal((await one('select full_name from public.profiles where id=$1',[seeker])).full_name,ownProfile.value.profile.full_name);
  });
  await test('text-list validation rejects non-string elements',()=>denied(seeker,
    'select public.save_my_job_seeker_profile($1,$2,$3)',[{full_name:'Dummy'},{skills:[123]},version],'23514'));
  await test('text-list validation rejects oversized elements',()=>denied(seeker,
    'select public.save_my_job_seeker_profile($1,$2,$3)',[{full_name:'Dummy'},{skills:['x'.repeat(121)]},version],'23514'));
  await test('blank name rejected',()=>denied(seeker,
    'select public.save_my_job_seeker_profile($1,$2,$3)',[{full_name:'  '},{},version],'23514'));
  await test('valid atomic own-profile save persists both tables',async()=>{
    await asUser(seeker,()=>db.query('select public.save_my_job_seeker_profile($1,$2,$3)',
      [{full_name:'Dummy Phase Two',phone:null},{headline:'Dummy skill profile',skills:['Testing'],preferred_job_types:['part_time']},version]));
    assert.equal((await one('select full_name from public.profiles where id=$1',[seeker])).full_name,'Dummy Phase Two');
    assert.equal((await one('select headline from public.job_seeker_profiles where user_id=$1',[seeker])).headline,'Dummy skill profile');
  });
  await test('stale profile version cannot overwrite a later save',()=>denied(seeker,
    'select public.save_my_job_seeker_profile($1,$2,$3)',[{full_name:'Stale edit'},{},version],'40001'));
  await test('own-application counts are exact and isolated',async()=>{
    const counts=await asUser(seeker,()=>db.query('select * from public.my_application_counts()'));
    assert.equal(Number(counts.rows.find(x=>x.status==='hired').total),1);
    assert.deepEqual((await asUser(other,()=>db.query('select * from public.my_application_counts()'))).rows,[]);
  });
  await test('administrator cannot use own-seeker count endpoint',()=>denied(admin,'select * from public.my_application_counts()'));
  await asUser(admin,()=>db.query('select public.set_job_seeker_status($1,$2)',[seeker,'suspended']));
  await test('suspended account denied new workspace endpoints',async()=>{
    await denied(seeker,'select public.my_job_seeker_profile()');await denied(seeker,'select * from public.my_application_counts()');
  });
  await asUser(admin,()=>db.query('select public.set_job_seeker_status($1,$2)',[seeker,'active']));
  await test('new workspace endpoints are invoker functions',async()=>{
    const rows=await db.query("select prosecdef from pg_proc where proname in ('my_job_seeker_profile','save_my_job_seeker_profile','my_application_counts') and pronamespace='public'::regnamespace");
    assert.equal(rows.rows.length,3);assert.ok(rows.rows.every(x=>!x.prosecdef));
  });

  await test('007 new account defaults infer no needs or features',async()=>{
    const row=await asUser(other,()=>one('select * from public.accessibility_preferences where user_id=$1',[other]));
    assert.deepEqual(row.accessibility_needs,[]);assert.deepEqual(row.enabled_features,[]);assert.equal(row.preferences_reviewed,false);
  });
  await test('007 owner atomically updates all preference fields',async()=>{
    const row=await asUser(other,()=>one(`update public.accessibility_preferences set text_scale=1.25,high_contrast=true,reduce_motion=true,
      accessibility_needs=$1,enabled_features=$2,preferences_reviewed=true where user_id=$3 returning *`,
      [['visual','mobility','hearing','speech','intellectual','learning','psychosocial'],['step_by_step_guidance'],other]));
    assert.equal(row.accessibility_needs.length,7);assert.deepEqual(row.enabled_features,['step_by_step_guidance']);assert.equal(row.preferences_reviewed,true);
  });
  await test('007 needs do not enable features',async()=>{
    await asUser(seeker,()=>db.query("update public.accessibility_preferences set accessibility_needs='{visual}',enabled_features='{}' where user_id=$1",[seeker]));
    assert.deepEqual((await asUser(seeker,()=>one('select enabled_features from public.accessibility_preferences where user_id=$1',[seeker]))).enabled_features,[]);
  });
  for(const [column,values] of [
    ['accessibility_needs',['unknown']],['accessibility_needs',['visual','visual']],['accessibility_needs',['visual',null]],['accessibility_needs',Array(8).fill('visual')],
    ['enabled_features',['unknown']],['enabled_features',['voice_search','voice_search']],['enabled_features',[null]]]) {
    await test(`007 rejects invalid ${column} ${JSON.stringify(values)}`,()=>denied(other,`update public.accessibility_preferences set ${column}=$1 where user_id=$2`,[values,other],'23514'));
  }
  await test('007 rejects SQL null arrays and confirmation',async()=>{
    for(const column of ['accessibility_needs','enabled_features','preferences_reviewed']) await denied(other,`update public.accessibility_preferences set ${column}=null where user_id=$1`,[other],'23502');
  });
  await test('007 rejects multidimensional arrays',()=>denied(other,
    "update public.accessibility_preferences set accessibility_needs=ARRAY[['visual'],['hearing']] where user_id=$1",[other],'23514'));
  await test('007 legacy three-column write preserves choices and reviewed state',async()=>{
    await asUser(other,()=>db.query('update public.accessibility_preferences set text_scale=1.5,high_contrast=false,reduce_motion=false where user_id=$1',[other]));
    const row=await asUser(other,()=>one('select * from public.accessibility_preferences where user_id=$1',[other]));
    assert.equal(row.accessibility_needs.length,7);assert.deepEqual(row.enabled_features,['step_by_step_guidance']);assert.equal(row.preferences_reviewed,true);
  });
  await test('007 explicit empty arrays and unreviewed are valid',async()=>{
    const row=await asUser(seeker,()=>one("update public.accessibility_preferences set accessibility_needs='{}',enabled_features='{}',preferences_reviewed=false where user_id=$1 returning *",[seeker]));
    assert.deepEqual(row.accessibility_needs,[]);assert.deepEqual(row.enabled_features,[]);assert.equal(row.preferences_reviewed,false);
  });
  await test('007 features imply no categories',async()=>{
    const row=await asUser(seeker,()=>one("update public.accessibility_preferences set enabled_features='{voice_guidance,text_to_speech,voice_search,simplified_language,step_by_step_guidance}' where user_id=$1 returning *",[seeker]));
    assert.deepEqual(row.accessibility_needs,[]);assert.equal(row.enabled_features.length,5);
  });
  await test('007 cross-user preference changes affect no rows',async()=>{
    assert.equal((await asUser(seeker,()=>db.query("update public.accessibility_preferences set accessibility_needs='{visual}' where user_id=$1 returning user_id",[other]))).rows.length,0);
  });
  await test('007 administrator cannot read or update private choices',async()=>{
    assert.deepEqual((await asUser(admin,()=>db.query('select accessibility_needs,enabled_features from public.accessibility_preferences'))).rows,[]);
    assert.equal((await asUser(admin,()=>db.query('update public.accessibility_preferences set preferences_reviewed=false where user_id=$1 returning user_id',[other]))).rows.length,0);
  });
  await test('007 anonymous preference read and write denied',async()=>{
    await denied(null,'select accessibility_needs from public.accessibility_preferences',[],'42501','anon');
    await denied(null,'update public.accessibility_preferences set preferences_reviewed=true',[],'42501','anon');
  });
  await test('007 explicit column grants protect ownership and timestamps',async()=>{
    for(const column of ['text_scale','high_contrast','reduce_motion','accessibility_needs','enabled_features','preferences_reviewed']) {
      assert.equal((await one("select has_column_privilege('authenticated','public.accessibility_preferences',$1,'UPDATE') allowed",[column])).allowed,true);
    }
    assert.equal((await one("select has_table_privilege('authenticated','public.accessibility_preferences','UPDATE') allowed")).allowed,false);
    for(const column of ['user_id','created_at','updated_at']) {
      assert.equal((await one("select has_column_privilege('authenticated','public.accessibility_preferences',$1,'UPDATE') allowed",[column])).allowed,false);
      await denied(other,`update public.accessibility_preferences set ${column}=${column} where user_id=$1`,[other]);
    }
  });
  await test('007 invalid full-row update is atomic',async()=>{
    const before=await one('select text_scale,preferences_reviewed from public.accessibility_preferences where user_id=$1',[other]);
    await denied(other,"update public.accessibility_preferences set text_scale=1.99,preferences_reviewed=false,accessibility_needs='{invalid}' where user_id=$1",[other],'23514');
    assert.deepEqual(await one('select text_scale,preferences_reviewed from public.accessibility_preferences where user_id=$1',[other]),before);
  });
  await test('007 stale version cannot overwrite a newer save',async()=>{
    const before=await asUser(other,()=>one('select updated_at::text updated_at from public.accessibility_preferences where user_id=$1',[other]));
    assert.equal((await asUser(other,()=>db.query('update public.accessibility_preferences set text_scale=1.6 where user_id=$1 and updated_at=$2 returning user_id',[other,before.updated_at]))).rows.length,1);
    assert.equal((await asUser(other,()=>db.query('update public.accessibility_preferences set text_scale=0.9 where user_id=$1 and updated_at=$2 returning user_id',[other,before.updated_at]))).rows.length,0);
  });
  await test('007 suspended owner cannot read or write new fields',async()=>{
    await asUser(admin,()=>db.query('select public.set_job_seeker_status($1,$2)',[other,'suspended']));
    assert.equal((await asUser(other,()=>db.query('select accessibility_needs from public.accessibility_preferences'))).rows.length,0);
    assert.equal((await asUser(other,()=>db.query('update public.accessibility_preferences set preferences_reviewed=true where user_id=$1 returning user_id',[other]))).rows.length,0);
    await asUser(admin,()=>db.query('select public.set_job_seeker_status($1,$2)',[other,'active']));
  });

  await test('employer membership, vacancy ownership and invitation lifecycle',async()=>{
    const employer='40000000-0000-4000-8000-000000000001';
    const outsider='40000000-0000-4000-8000-000000000002';
    const companyB=(await one("insert into public.employers(company_name,created_by,updated_by) values('Company B',$1,$1) returning id",[admin])).id;
    await db.query('update public.employers set is_active=true where id=$1',[company]);
    for(const [user,org] of [[employer,company],[outsider,companyB]]){
      await db.query('insert into auth.users(id,raw_app_meta_data) values($1,$2)',[user,{enablework_role:'employer',company_id:org}]);
      assert.equal((await one('select role from public.profiles where id=$1',[user])).role,'employer');
      assert.equal((await one('select count(*)::int n from public.job_seeker_profiles where user_id=$1',[user])).n,0);
    }
    const vacancy=(await asUser(outsider,()=>one("insert into public.jobs(employer_id,title,description,qualifications,employment_type,work_arrangement) values($1,'Agent','Service','Communication','full_time','onsite') returning id",[companyB]))).id;
    await denied(employer,"select public.set_job_status($1,'published')",[vacancy]);
    await asUser(outsider,()=>db.query("select public.set_job_status($1,'published')",[vacancy]));
    const applicants=(await one('select count(*)::int n from public.applications')).n;
    await asUser(outsider,()=>db.query('select public.invite_to_job($1,$2)',[vacancy,other]));
    const invitation=(await asUser(other,()=>one('select id from public.job_invitations'))).id;
    await test('job invitation creates an unread private notification',async()=>{
      const note=await asUser(other,()=>one('select kind,invitation_id,read_at from public.seeker_notifications where invitation_id=$1',[invitation]));
      assert.equal(note.kind,'job_invitation');
      assert.equal(note.invitation_id,invitation);
      assert.equal(note.read_at,null);
      assert.equal((await asUser(seeker,()=>one('select count(*)::int n from public.seeker_notifications where invitation_id=$1',[invitation]))).n,0);
    });
    assert.equal((await asUser(employer,()=>one('select count(*)::int n from public.job_invitations where job_id=$1',[vacancy]))).n,0);
    assert.equal((await asUser(seeker,()=>one('select count(*)::int n from public.job_invitations where job_id=$1',[vacancy]))).n,0);
    await denied(employer,"select public.close_job_invitation($1,'withdrawn')",[invitation],'P0001');
    await asUser(other,()=>db.query("select public.close_job_invitation($1,'declined')",[invitation]));
    assert.equal((await asUser(admin,()=>one('select status from public.job_invitations where id=$1',[invitation]))).status,'declined');
    assert.equal((await one('select count(*)::int n from public.applications')).n,applicants);
  });
  console.log(`RESULT: ${passed} database/security checks passed. Managed Auth/Storage are test doubles; no HTTP service or concurrency validation claimed.`);
} finally { await db.close(); }

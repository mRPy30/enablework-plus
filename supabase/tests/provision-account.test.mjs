import assert from 'node:assert/strict';
import { test } from 'node:test';

let handle;
const settings={SUPABASE_URL:'http://localhost',SUPABASE_ANON_KEY:'public-test',SUPABASE_SERVICE_ROLE_KEY:'server-test'};
globalThis.Deno={serve(fn){handle=fn;},env:{get:key=>settings[key]}};
await import('../functions/provision-account/index.ts');
const company='70000000-0000-4000-8000-000000000001';
const body={email:'candidate@example.test',full_name:'Test Candidate',role:'employer',company_id:company};
for (const [name,authorized,role,expected] of [
  ['non-admin cannot provision an account',false,'employer',403],
  ['even an admin cannot provision another administrator',true,'system_administrator',400],
  ['admin can provision a company-linked employer',true,'employer',201],
  ['admin can provision a seeker without employer membership',true,'job_seeker',201],
]) {
  test(name,async t=>{
    let writes=0;
    t.mock.method(globalThis,'fetch',async(url,init)=>{
      const path=new URL(url);
      if(path.pathname==='/auth/v1/user')return Response.json({id:company});
      if(path.pathname==='/rest/v1/profiles'){
        assert.equal(init.headers.Authorization,'Bearer caller');
        assert.equal(path.searchParams.get('role'),'eq.system_administrator');
        assert.equal(path.searchParams.get('account_status'),'eq.active');
        assert.equal(path.searchParams.get('id'),'eq.'+company);
        return Response.json(authorized?[{id:company}]:[]);
      }
      assert.equal(path.pathname,'/auth/v1/admin/users');
      assert.equal(init.headers.apikey,settings.SUPABASE_SERVICE_ROLE_KEY);
      const sent=JSON.parse(init.body);
      assert.equal(sent.app_metadata.enablework_role,role);
      assert.equal(sent.app_metadata.company_id,role==='employer'?company:undefined);
      assert.ok(sent.password.length>=32 && Buffer.byteLength(sent.password)<=72);
      writes++;
      return Response.json({id:company});
    });
    const response=await handle(new Request('http://localhost/provision-account',{method:'POST',headers:{Authorization:'Bearer caller'},body:JSON.stringify({...body,role})}));
    assert.equal(response.status,expected);
    assert.equal(writes,expected===201?1:0);
  });
}

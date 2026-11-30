import assert from 'node:assert/strict';
import test from 'node:test';
import {deliverBatch} from '../functions/deliver-android-notifications/dispatch.mjs';

test('generic phone preview, token expiry, transient failures and timeout', async () => {
  const outcomes = new Map();
  const items = ['valid','expired','retry','timeout'].map((token) => ({
    installation_id: token, delivery_id: token, recipient_id: 'owner', notification_id: 'note', attempt: 2,
  }));
  const summary = await deliverBatch({
    claim: async () => items,
    send: async ({message}) => {
      assert.deepEqual(message.notification, {title:'EnableWork+',body:'You have a new update. Open your inbox to view it.'});
      assert.equal(message.android.notification.tag,'note');
      if (message.fid === 'timeout') throw Error('timed out');
      if (message.fid === 'retry') return new Response('unavailable', {status:503});
      if (message.fid === 'expired') return Response.json({error:{details:[{errorCode:'UNREGISTERED'}]}}, {status:404});
      return new Response('{}');
    },
    finish: async (id, attempt, outcome) => { assert.equal(attempt,2); outcomes.set(id,outcome); },
  });
  assert.deepEqual(summary,{sent:1,retry:2,invalid:1});
  assert.equal(outcomes.get('timeout'),'retry');
  assert.equal(outcomes.get('expired'),'expired_fid');
});
test('empty queue makes no messaging request', async () => {
  assert.deepEqual(await deliverBatch({claim:async()=>[],send:assert.fail,finish:assert.fail}),{sent:0,retry:0,invalid:0});
});

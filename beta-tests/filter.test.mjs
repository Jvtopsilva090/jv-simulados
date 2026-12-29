import { test } from 'node:test';
import assert from 'node:assert/strict';
import { handleBeta } from '../supabase/functions/beta-exam/core.mjs';
test('each topic returns only its own questions and hides answers',async()=>{
  const store={start:async(_u,_t,ids)=>ids.join(',')};
  const r=await handleBeta({action:'start',topic:'Banco de dados',count:2},'user',store);
  assert.equal(r.status,200);
  assert.ok(r.data.questions.every(q=>q.id.startsWith('db-') && !('answer' in q)));
});

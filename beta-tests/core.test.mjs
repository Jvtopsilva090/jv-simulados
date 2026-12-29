import { test } from 'node:test';
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { handleBeta } from '../supabase/functions/beta-exam/core.mjs';
function memory() {
  const rows=new Map(); let global=0; const users=new Map();
  return {
    async start(user,topic,ids) {
      if(!['alice','bob'].includes(user)) throw Error('access_denied');
      if((users.get(user)||0)+ids.length>4 || global+ids.length>6) throw Error('quota_exceeded');
      global+=ids.length; users.set(user,(users.get(user)||0)+ids.length);
      const id=randomUUID(); rows.set(id,{user,id,topic,question_ids:ids}); return id;
    },
    async session(user,id){const s=rows.get(id);return s?.user===user?s:null;},
    async finish(user,id,answers,score){const s=rows.get(id);if(s?.user!==user)throw Error('not_found');
      if(!s.answers){s.answers=answers;s.score=score;}return s;},
    async history(user){return [...rows.values()].filter(s=>s.user===user).map(({id,topic,score})=>({id,topic,score}));}
  };
}
test('login required, isolation, correction, history and limits',async()=>{
  const db=memory(), start={action:'start',topic:'Redes',count:2};
  assert.equal((await handleBeta(start,null,db)).status,401);
  assert.equal((await handleBeta(start,'outsider',db)).status,403);
  const exam=await handleBeta(start,'alice',db);
  assert.equal(exam.status,200); assert.equal(exam.data.questions[0].answer,undefined);
  const id=exam.data.id;
  assert.equal((await handleBeta({action:'finish',id,answers:[0,1]},'bob',db)).status,404);
  assert.equal((await handleBeta({action:'finish',id,answers:[99,1]},'alice',db)).status,400);
  const done=await handleBeta({action:'finish',id,answers:[0,1]},'alice',db);
  assert.equal(done.data.score,2); assert.equal(done.data.resolution.length,2);
  assert.deepEqual((await handleBeta({action:'history'},'bob',db)).data,[]);
  assert.equal((await handleBeta({action:'history'},'alice',db)).data.length,1);
  await handleBeta(start,'alice',db);
  assert.equal((await handleBeta(start,'alice',db)).status,429);
  await handleBeta(start,'bob',db);
  assert.equal((await handleBeta(start,'bob',db)).status,429);
});
test('invalid input and outage fail closed',async()=>{
  const down={start:async()=>{throw Error('network secret');}};
  assert.equal((await handleBeta({action:'start',topic:'wrong',count:1},'alice',down)).status,400);
  assert.deepEqual(await handleBeta({action:'start',topic:'Redes',count:1},'alice',down),
    {status:503,data:{error:'service_unavailable'}});
});

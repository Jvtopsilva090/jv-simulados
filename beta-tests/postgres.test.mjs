import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';
test('Postgres: invitation, ownership, atomic quotas and revocation',async()=>{
  const db=new PGlite();
  try {
    await db.exec("create role anon; create role authenticated; create role service_role bypassrls; create schema auth; create table auth.users(id uuid primary key);");
    await db.exec((await readFile(new URL('../supabase/migrations/202612190001_private_beta.sql',import.meta.url),'utf8')).replace(/^\uFEFF/,''));
    const alice='00000000-0000-0000-0000-000000000001',bob='00000000-0000-0000-0000-000000000002';
    await db.query('insert into auth.users values ($1),($2)',[alice,bob]);
    const start=(u)=>db.query("select public.jv_beta_start($1,'Redes',array['net-1','net-2']) as id",[u]);
    await assert.rejects(start(alice),/access_denied/);
    await db.query('insert into jv_beta.members(user_id,enabled) values ($1,true),($2,true)',[alice,bob]);
    await db.exec('update jv_beta.policy set enabled=true,daily_user_units=2,daily_global_units=4');
    const id=(await start(alice)).rows[0].id;
    await assert.rejects(start(alice),/quota_exceeded/);
    assert.equal((await db.query('select public.jv_beta_session($1,$2) as s',[bob,id])).rows[0].s,null);
    await assert.rejects(db.query('select public.jv_beta_finish($1,$2,array[0,1],2)',[bob,id]),/not_found/);
    await db.query('select public.jv_beta_finish($1,$2,array[0,1],2)',[alice,id]);
    assert.equal((await db.query('select public.jv_beta_history($1) as h',[alice])).rows[0].h.length,1);
    assert.equal((await db.query('select public.jv_beta_history($1) as h',[bob])).rows[0].h.length,0);
    await start(bob); await assert.rejects(start(bob),/quota_exceeded/);
    await db.exec('update jv_beta.policy set enabled=false');
    await assert.rejects(db.query('select public.jv_beta_history($1)',[alice]),/access_denied/);
    await db.exec('set role authenticated');
    await assert.rejects(db.query('select * from jv_beta.sessions'),/permission denied/);
    await assert.rejects(db.query('select public.jv_beta_history($1)',[alice]),/permission denied/);
  } finally { await db.close(); }
});

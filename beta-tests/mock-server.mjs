import { createServer } from 'node:http';
import { randomBytes, randomUUID } from 'node:crypto';
import { pathToFileURL } from 'node:url';
import { handleBeta } from '../supabase/functions/beta-exam/core.mjs';

/** Loopback-only development simulator. No Supabase or Quest credentials. */
export function createMockServer() {
  const password=randomBytes(18).toString('base64url');
  const publicKey='sb_publishable_local_mock';
  const accounts=new Map([['alice@example.test','alice'],['bob@example.test','bob']]);
  const tokens=new Map(), sessions=new Map(), usage=new Map();
  let global=0;
  const store={
    async start(user,topic,ids) {
      if(!['alice','bob'].includes(user))throw Error('access_denied');
      if((usage.get(user)||0)+ids.length>20 || global+ids.length>100)throw Error('quota_exceeded');
      usage.set(user,(usage.get(user)||0)+ids.length);global+=ids.length;
      const id=randomUUID();sessions.set(id,{id,user,topic,question_ids:ids,score:null});return id;
    },
    async session(user,id){const s=sessions.get(id);return s?.user===user?s:null;},
    async finish(user,id,answers,score){const s=await this.session(user,id);if(!s)throw Error('not_found');
      if(!s.answers){s.answers=answers;s.score=score;}return s;},
    async history(user){return [...sessions.values()].filter(s=>s.user===user).map(({id,topic,score})=>({id,topic,score}));}
  };
  const server=createServer(async(req,res)=>{
    const send=(status,data)=>{res.writeHead(status,{'content-type':'application/json','cache-control':'no-store'});res.end(JSON.stringify(data));};
    if(req.method!=='POST'||req.headers.apikey!==publicKey)return send(401,{error:'unauthorized'});
    let raw='';for await(const chunk of req){raw+=chunk;if(raw.length>4096)return send(413,{error:'too_large'});}
    let body;try{body=JSON.parse(raw);}catch{return send(400,{error:'invalid_json'});}
    if(req.url==='/auth/v1/token?grant_type=password'){
      const user=accounts.get(body.email);
      if(!user||body.password!==password)return send(401,{error:'invalid_credentials'});
      const token=randomBytes(32).toString('base64url');tokens.set(token,user);return send(200,{access_token:token});
    }
    if(req.url!=='/functions/v1/beta-exam')return send(404,{error:'not_found'});
    const user=tokens.get((req.headers.authorization||'').replace(/^Bearer /,''));
    const result=await handleBeta(body,user,store);
    send(result.status,Array.isArray(result.data)?{sessions:result.data}:result.data);
  });
  return {server,password,publicKey};
}
if(process.argv[1] && import.meta.url===pathToFileURL(process.argv[1]).href) {
  const {server,password,publicKey}=createMockServer();
  server.listen(54329,'127.0.0.1',()=>console.log('Mock local http://127.0.0.1:54329\nPublic key: '+publicKey+'\nUsers: alice@example.test, bob@example.test\nTemporary password: '+password));
}

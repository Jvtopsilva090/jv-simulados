import { test } from 'node:test';
import assert from 'node:assert/strict';
import { createMockServer } from './mock-server.mjs';
test('HTTP login and private exam across two accounts',async()=>{
  const {server,password,publicKey}=createMockServer();
  await new Promise(r=>server.listen(0,'127.0.0.1',r));
  const base='http://127.0.0.1:'+server.address().port;
  const post=(path,body,token)=>fetch(base+path,{method:'POST',headers:{apikey:publicKey,'content-type':'application/json',...(token?{authorization:'Bearer '+token}:{})},body:JSON.stringify(body)});
  try {
    const login=async email=>(await (await post('/auth/v1/token?grant_type=password',{email,password})).json()).access_token;
    const a=await login('alice@example.test'), b=await login('bob@example.test');
    const path='/functions/v1/beta-exam';
    assert.equal((await post(path,{action:'history'})).status,401);
    const exam=await (await post(path,{action:'start',topic:'Redes',count:2},a)).json();
    assert.equal((await post(path,{action:'finish',id:exam.id,answers:[0,1]},b)).status,404);
    assert.equal((await (await post(path,{action:'finish',id:exam.id,answers:[0,1]},a)).json()).score,2);
    assert.deepEqual((await (await post(path,{action:'history'},b)).json()).sessions,[]);
  } finally {await new Promise(r=>server.close(r));}
});

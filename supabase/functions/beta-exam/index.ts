import { handleBeta } from './core.mjs';
// Real Quest credentials are deliberately never read by this beta.
const url = Deno.env.get('SUPABASE_URL')!;
const anon = Deno.env.get('SUPABASE_ANON_KEY')!;
const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const json = (status: number, data: unknown) => new Response(JSON.stringify(data), {
  status, headers: {'content-type':'application/json','cache-control':'no-store'}
});
async function rpc(name: string, args: unknown) {
  const res = await fetch(url+'/rest/v1/rpc/'+name, {method:'POST',
    headers:{apikey:service,Authorization:'Bearer '+service,'content-type':'application/json'},
    body:JSON.stringify(args), redirect:'error', signal:AbortSignal.timeout(10000)});
  const data = await res.json();
  if (!res.ok) throw Error(data.message ?? 'unavailable');
  return data;
}
const store = {
  start:(user:string,topic:string,ids:string[])=>rpc('jv_beta_start',{p_user:user,p_topic:topic,p_ids:ids}),
  session:(user:string,id:string)=>rpc('jv_beta_session',{p_user:user,p_id:id}),
  finish:(user:string,id:string,answers:number[],score:number)=>rpc('jv_beta_finish',{p_user:user,p_id:id,p_answers:answers,p_score:score}),
  history:(user:string)=>rpc('jv_beta_history',{p_user:user})
};
Deno.serve(async req => {
  if (req.method !== 'POST') return json(405,{error:'method_not_allowed'});
  const auth = req.headers.get('authorization') ?? '';
  if (!/^Bearer [A-Za-z0-9._-]+$/.test(auth)) return json(401,{error:'authentication_required'});
  try {
    // Verify the user with Supabase Auth; publishable keys alone never identify a user.
    const verified = await fetch(url+'/auth/v1/user',{headers:{apikey:anon,Authorization:auth},
      redirect:'error',signal:AbortSignal.timeout(10000)});
    if (!verified.ok) return json(401,{error:'authentication_required'});
    const user = await verified.json();
    if (typeof user.id !== 'string') return json(401,{error:'authentication_required'});
    const reader = req.body?.getReader();
    if (!reader) return json(400,{error:'invalid_request'});
    let size=0; const chunks: Uint8Array[]=[];
    while (true) {
      const part=await reader.read(); if(part.done) break;
      size+=part.value.length;
      if(size>4096){await reader.cancel();return json(413,{error:'request_too_large'});}
      chunks.push(part.value);
    }
    const bytes=new Uint8Array(size); let offset=0;
    for(const chunk of chunks){bytes.set(chunk,offset);offset+=chunk.length;}
    let body; try {body=JSON.parse(new TextDecoder().decode(bytes));} catch {return json(400,{error:'invalid_request'});}
    const result=await handleBeta(body,user.id,store);
    return json(result.status,Array.isArray(result.data) ? {sessions:result.data} : result.data);
  } catch {return json(503,{error:'service_unavailable'});}
});

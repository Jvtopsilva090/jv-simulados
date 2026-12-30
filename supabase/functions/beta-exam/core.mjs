export const fixtures = Object.freeze([
  { id:'net-1', topic:'Redes', statement:'Qual serviço traduz nomes de domínio em endereços IP?', options:['DNS','DHCP','SSH'], answer:0, explanation:'DNS resolve nomes para registros, incluindo endereços IP.' },
  { id:'net-2', topic:'Redes', statement:'Qual protocolo oferece transporte orientado à conexão?', options:['UDP','TCP','IP'], answer:1, explanation:'TCP estabelece uma conexão antes da transferência.' },
  { id:'db-1', topic:'Banco de dados', statement:'Qual comando SQL consulta linhas de uma tabela?', options:['SELECT','DROP','ALTER'], answer:0, explanation:'SELECT recupera dados.' },
  { id:'db-2', topic:'Banco de dados', statement:'Qual restrição identifica uma linha de forma única e não nula?', options:['CHECK','PRIMARY KEY','DEFAULT'], answer:1, explanation:'A chave primária identifica cada linha.' }
]);
const response = (status, data) => ({status, data});
const visible = q => ({id:q.id, statement:q.statement, options:q.options});
export async function handleBeta(body, user, store) {
  if (!user) return response(401,{error:'authentication_required'});
  if (!body || typeof body !== 'object' || Array.isArray(body)) return response(400,{error:'invalid_request'});
  try {
    if (body.action === 'start') {
      if (!['Redes','Banco de dados'].includes(body.topic) || !Number.isInteger(body.count) || body.count < 1 || body.count > 2)
        return response(400,{error:'invalid_request'});
      const qs = fixtures.filter(q=>q.topic===body.topic).slice(0,body.count);
      const id = await store.start(user, body.topic, qs.map(q=>q.id));
      return response(200,{id, questions:qs.map(visible)});
    }
    if (body.action === 'history') return response(200, await store.history(user));
    if (body.action === 'finish') {
      if (typeof body.id !== 'string' || !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(body.id) || !Array.isArray(body.answers))
        return response(400,{error:'invalid_request'});
      const session = await store.session(user,body.id);
      if (!session) return response(404,{error:'not_found'});
      const qs = session.question_ids.map(id=>fixtures.find(q=>q.id===id));
      if (qs.some(q=>!q) || body.answers.length!==qs.length || body.answers.some((a,i)=>!Number.isInteger(a)||a<0||a>=qs[i].options.length))
        return response(400,{error:'invalid_request'});
      const score = qs.filter((q,i)=>q.answer===body.answers[i]).length;
      const saved = await store.finish(user,body.id,body.answers,score);
      return response(200,{id:body.id,score:saved.score,answers:saved.answers,
        resolution:qs.map(q=>({id:q.id,answer:q.answer,explanation:q.explanation}))});
    }
    return response(400,{error:'invalid_request'});
  } catch (e) {
    const msg = String(e?.message ?? '');
    if (msg.includes('quota_exceeded')) return response(429,{error:'quota_exceeded'});
    if (msg.includes('access_denied')) return response(403,{error:'access_denied'});
    if (msg.includes('not_found')) return response(404,{error:'not_found'});
    return response(503,{error:'service_unavailable'});
  }
}

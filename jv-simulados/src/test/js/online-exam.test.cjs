const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const source = fs.readFileSync(
  path.join(__dirname, '../../main/resources/app/app.js'),
  'utf8',
);

const escaping = vm.createContext({});
vm.runInContext(source, escaping);
assert.equal(vm.runInContext("esc('<img src=x onerror=alert(1)>')", escaping),
  '&lt;img src=x onerror=alert(1)&gt;');
assert.equal(vm.runInContext(`esc('"&\\\'')`, escaping), '&quot;&amp;&#39;');

const quality={statement:'Confiabilidade é qual tipo de requisito?',options:['Funcional','Não funcional'],answerIndex:1};
escaping.quality=quality;
assert.match(vm.runInContext("basicExplanation(quality,1)",escaping),/Você acertou/);
assert.match(vm.runInContext("basicExplanation(quality,0)",escaping),/atributo de qualidade/);
assert.match(vm.runInContext("lessonQuery(quality)",escaping),/confiabilidade requisitos não funcionais/);
assert.match(vm.runInContext("basicExplanation({statement:'Desconhecido',options:['A','B'],answerIndex:0},0)",escaping),/indisponível/);

async function run(subject, mode, difficulty=0) {
  const context = vm.createContext({ requests: [], setInterval, clearInterval, performance, confirm:()=>true });
  vm.runInContext(source, context);
  vm.runInContext(`
    call = (method,...args) => method === 'mixedCandidates' ? [{id:'local:1',subject:args[0]==='Todas'?'Banco de Dados':args[0],topic:'SQL',statement:'Local',options:['A','B'],answerIndex:0,local:true}] : method === 'questCursor' ? '' : method === 'saveQuestCursor' ? true : method === 'studyOverview' ? {currentWeek: 0} : [
      {subject: 'Banco de Dados', topic: 'SQL'},
      {subject: 'Engenharia de Software', topic: 'Requisitos'},
    ];
    runAsync = async (method, ...args) => {
      requests.push({method,args});
      if (method === 'questFilter') {
        if (args[0] === 'bancas') return {items:['FCC']};
        if (args[0] === 'materias') return {items:[args[1]]};
        return {items:[]};
      }
      if (method === 'questQuote') return {count:args[0]};
      if (method === 'questSearch') {
        const filter = JSON.parse(args[0]);
        return {estimatedCredits:filter.limit*6,hasMore:false,items:Array.from({length:filter.limit},(_,i)=>({draft:{
          externalId:filter.subject+i, sourceRef:filter.subject+i,
          subject:filter.subject, topic:'', statement:'Questão', difficulty:filter.difficulty,
          options:['A','B'], answerIndex:0,
        }}))};
      }
      throw Error('Chamada inesperada: '+method);
    };
    show = () => {};
    startOnlineTicker = () => {};
    alertError = error => { throw error; };
  `, context);
  await vm.runInContext(`startOnlineExam({count:10,minutes:60,subject:${JSON.stringify(subject)},mode:${JSON.stringify(mode)},difficulty:${difficulty}})`, context);
  return {
    filters: vm.runInContext(`requests.filter(r=>r.method==='questSearch').map(r=>JSON.parse(r.args[0]))`, context),
    subjects: vm.runInContext(`state.onlineExam.questions.map(q=>q.subject)`, context),
  };
}

(async () => {
  const selected = await run('Banco de Dados', 'normal');
  assert.equal(selected.filters.length, 1);
  assert.equal(selected.filters[0].bank, null);
  assert.equal(selected.filters[0].subject, 'Banco de Dados');
  assert.equal(selected.filters[0].limit, 9);
  assert.equal(selected.subjects.length,10); assert.ok(selected.subjects.every(s=>s==='Banco de Dados'));

  const all = await run('Todas', 'normal');
  assert.equal(all.subjects.length,10);
  assert.ok(all.filters.length>=2);
  const filtered = await run('Banco de Dados', 'normal', 3);
  assert.equal(filtered.filters[0].difficulty, 3);
  for (const level of [0,1,2,3,4,5]) {
    const sample=await run('Todas','normal',level);
    assert.equal(sample.subjects.length,10);
    assert.ok(sample.filters.every(f=>level===0 ? f.difficulty==null : f.difficulty===level));
  }
  const level2 = await run('Todas','normal',2);
  assert.equal(level2.subjects.length,10);
  assert.ok(level2.filters.every(f=>f.difficulty===2));
  const networks = await run('Redes e Sistemas Operacionais', 'normal');
  assert.deepEqual(networks.filters.map(f=>f.subject), ['Redes de Computadores','Sistemas Operacionais']);
  assert.ok(networks.filters.every(f=>f.topic===null));
  assert.ok(networks.subjects.every(s=>['Redes e Sistemas Operacionais','Redes de Computadores','Sistemas Operacionais'].includes(s)));
  const context = vm.createContext({});
  vm.runInContext(source, context);
  vm.runInContext(`
    const cards=[{style:{}},{style:{}},{style:{}}];
    const stack={children:cards,parentNode:{insertBefore(button){globalThis.toggle=button}}};
    const content={querySelector:()=>stack,innerHTML:''};
    document={getElementById:()=>content,createElement:()=>({}),querySelectorAll:()=>[]};
    state.onlineResult={questions:[{id:'a',answerIndex:0,options:['A','B']},
      {id:'b',answerIndex:1,options:['A','B']},{id:'c',answerIndex:0,options:['A','B']}],
      answers:{a:0,b:0},usedSeconds:10,cost:18};
    renderOnlineResult();
    toggle.onclick();
  `, context);
  assert.deepEqual([...vm.runInContext('cards.map(c=>c.style.display)',context)], ['none','','']);
  vm.runInContext('toggle.onclick()',context);
  assert.deepEqual([...vm.runInContext('cards.map(c=>c.style.display)',context)], ['','','']);
  const paged = vm.createContext({ requests: [] });
  vm.runInContext(source, paged);
  vm.runInContext(`
    call=(method,...args)=>{
      if(method==='mixedCandidates')return [];
      if(method==='questCursor')return globalThis.saved||'';
      if(method==='saveQuestCursor'){globalThis.saved=args[1];return true;}
      throw Error(method);
    };
    runAsync=async(method,json)=>{
      if(method==='questFilter')return {items:['Banco de Dados']};
      if(method==='questQuote')return {count:json};
      if(method==='questSearch'){
        const f=JSON.parse(json);requests.push(f);
        return {items:Array.from({length:f.limit},(_,i)=>({draft:{
          externalId:(f.cursor||'start')+'-'+i,subject:f.subject,topic:'',
          statement:'Questão',options:['A','B'],answerIndex:0
        }})),skipped:[],hasMore:true,nextCursor:'cursor-'+requests.length,estimatedCredits:f.limit*6};
      }
      throw Error(method);
    };
    call=(method,...args)=>{
      if(method==='studyOverview')return {currentWeek:0};
      if(method==='mixedCandidates')return [];
      if(method==='studyWeek')return [];
      if(method==='saveQuestDraft'){globalThis.draft=JSON.parse(args[0]);return true;}
      if(method==='questCursor')return globalThis.saved||'';
      if(method==='saveQuestCursor'){globalThis.saved=args[1];return true;}
      throw Error(method);
    };
    show=()=>{};startOnlineTicker=()=>{};
  `, paged);
  await vm.runInContext(`startOnlineExam({count:30,minutes:60,subject:'Banco de Dados',mode:'normal'})`, paged);
  await vm.runInContext(`startOnlineExam({count:10,minutes:60,subject:'Banco de Dados',mode:'normal'})`, paged);
  const pages=vm.runInContext('requests',paged);
  assert.deepEqual([...pages].map(p=>[p.limit,p.cursor]), [[20,null],[10,'cursor-1'],[10,'cursor-2']]);
  console.log('Online exam filters: OK');
})().catch(error => { console.error(error); process.exitCode = 1; });

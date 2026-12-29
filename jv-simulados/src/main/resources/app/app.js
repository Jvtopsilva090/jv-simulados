const navItems = [
  ['dashboard', '▦', 'Dashboard'], ['simulados', '◷', 'Simulados'],
  ['banco', '▤', 'Banco de Questões'], ['beta', '⚗', 'Conta beta'], ['cronograma', '▦', 'Cronograma de Estudos'],
  ['revisao', '↺', 'Revisão de Erros'], ['historico', '◫', 'Histórico e Estatísticas'],
  ['discursivas', '✎', 'Estudos Discursivos'],
  ['config', '⚙', 'Configurações']
];
const state = { page: 'dashboard', data: null, exam: null, onlineExam: null, onlineResult: null, resultId: null, index: 0,
  bankSubject: 'Todas', bankFavoritesOnly: false, bankTab: 'questions', authorEditId: null, importRows: [], apiRows: [], apiCursor: null, onlineErrorsOnly: false,
  apiHasMore: false, apiBanks: [], apiSubjects: [], apiTopics: [], apiCommon: null,
  apiQuota: null, apiSelection: {bank:'',subject:'',topic:'',year:'',difficulty:'',limit:10},
  apiSearchKey: null,
  timer: null, monoStart: 0, monoRemaining: 0,
  setupMode: 'normal', setupWeek: null, studyWeek: null, essayId: null,
  essaySaveTimer: null, essayClock: null, essayMonoStart: 0, essayMonoRemaining: 0,
  calendarDay: null, calendarWeek: null, calendarWatcher: null };
const $ = id => document.getElementById(id);
const esc = value => String(value ?? '').replace(/[&<>"']/g, c =>
  ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const letters = 'ABCDEFGHIJ';
const asyncTasks = new Map();
let asyncNumber = 0;
function runAsync(method, ...args) {
  return new Promise((resolve, reject) => {
    const token = 'task-' + (++asyncNumber);
    asyncTasks.set(token, {resolve, reject});
    try { window.app[method](token, ...args); } catch (error) { asyncTasks.delete(token); reject(error); }
  });
}
function onAsyncResult(token, text) {
  const task = asyncTasks.get(token); if (!task) return;
  asyncTasks.delete(token);
  try { const result = JSON.parse(text); result.ok ? task.resolve(result.data) : task.reject(Error(result.error)); }
  catch (error) { task.reject(error); }
}
const duration = seconds => `${Math.floor(seconds / 60)} min ${seconds % 60} s`;
const localDate = iso => new Date(iso).toLocaleString('pt-BR', {dateStyle:'short', timeStyle:'short'});

function call(method, ...args) {
  const response = JSON.parse(window.app[method](...args));
  if (!response.ok) throw Error(response.error);
  return response.data;
}
let noticeTimer;
function notify(message, kind='error') {
  const box=$('notice');clearTimeout(noticeTimer);
  box.className='notice notice-'+kind;box.setAttribute('role',kind==='error'?'alert':'status');
  const icon=document.createElement('span');icon.className='notice-icon';icon.textContent=kind==='success'?'✓':kind==='info'?'i':'!';
  const body=document.createElement('span');body.textContent=message;
  const close=document.createElement('button');close.className='notice-close';close.textContent='×';close.setAttribute('aria-label','Fechar notificação');
  close.onclick=()=>{clearTimeout(noticeTimer);box.classList.add('hidden');};
  box.replaceChildren(icon,body,close);noticeTimer=setTimeout(()=>box.classList.add('hidden'),7000);
}
function alertError(error) { notify(error.message || String(error)); }
function nav() {
  $('nav').innerHTML = navItems.map(([key,icon,label]) =>
    `<button class="nav-item ${state.page === key || (state.page === 'resultado' && key === 'simulados') ? 'active' : ''}" data-page="${key}"><span class="nav-icon">${icon}</span>${label}</button>`).join('');
  document.querySelectorAll('[data-page]').forEach(button => button.onclick = () => show(button.dataset.page));
}
function show(page) {
  if (state.page === 'discursivas' && page !== 'discursivas') flushEssay();
  if (page !== 'discursivas' && state.essayClock) { clearInterval(state.essayClock); state.essayClock = null; }
  state.page = page; nav();
  $('page-title').textContent = page === 'resultado' ? 'Correção do Simulado' : navItems.find(item => item[0] === page)[2];
  try { render(); pendingQuestBanner(); document.querySelector('.main').scrollTop = 0; window.scrollTo(0, 0); }
  catch (error) { alertError(error); }
}
function boot() {
  try {
    let savedTheme=call('theme');
    try { if(savedTheme==='dark'&&localStorage.getItem('jv-theme')==='light') {call('setTheme','light');savedTheme='light';} }
    catch (_) { /* Packaged jar pages may not permit localStorage. */ }
    if (savedTheme === 'light') document.body.classList.add('light');
    $('theme-button').onclick = () => { try {const next=document.body.classList.contains('light')?'dark':'light';
      call('setTheme',next);document.body.classList.toggle('light',next==='light');
      try{localStorage.setItem('jv-theme',next)}catch(_){} } catch(error){alertError(error)} };
    state.data = call('bootstrap');
    $('updates-button').onclick = () => show('config');
    $('open-update').onclick = async () => {
      const button=$('open-update');button.disabled=true;button.textContent='Baixando e verificando…';
      try {const result=await runAsync('downloadAppUpdate',selectedUpdateChannel());
        notify('Instalador verificado: '+result.name,'success');
        button.textContent='Instalar atualização';
        button.onclick=()=>{try{call('installAppUpdate');notify('Instalador aberto. Siga as instruções.','info');}catch(error){alertError(error);}};
      } catch(error){alertError(error);button.textContent='Tentar novamente';}
      finally{button.disabled=false;}
    };
    $('dismiss-update').onclick = () => $('update-banner').classList.add('hidden');
    checkAppUpdates();
    window.addEventListener('focus', () => checkAppUpdates());
    watchCalendar();
    if (state.data.active?.id) { state.exam = state.data.active; startTicker(); show('simulados'); }
    else { show('dashboard'); restoreOnlineExam(); }
  } catch (error) { alertError(error); }
}
let lastUpdateCheck = 0, checkingAppUpdate = false;
function selectedUpdateChannel() { return call('updateChannel','') || 'beta'; }
async function checkAppUpdates(manual = false) {
  if (checkingAppUpdate || (!manual && Date.now() - lastUpdateCheck < 21600000)) return;
  checkingAppUpdate = true; lastUpdateCheck = Date.now();
  try {
    const result = await runAsync('checkAppUpdate',selectedUpdateChannel());
    $('update-label').textContent = result.version ? 'Versão ' + result.version + ' disponível no GitHub.' : '';
    $('update-banner').classList.toggle('hidden', !result.version);
    if (manual && !result.version) notify('Instalada: '+result.installed+' · Nenhuma versão mais recente no canal selecionado.','info');
    if (manual && result.version) $('open-update').click();
  } catch (_) {
    if (manual) alertError({message:'Confira a conexão e o acesso ao repositório GitHub.'});
  } finally { checkingAppUpdate = false; }
}
function refreshData() { state.data = call('bootstrap'); }
async function restoreOnlineExam() {
  try {
    const saved=await runAsync('restoreQuestDraft');
    if(!saved.questions?.length)return;
    if(saved.version!==1||saved.questions.length>70)throw Error('Progresso online inválido.');
    state.onlineRecovery=false;state.onlineExam=saved;state.index=Math.max(0,Math.min(saved.index||0,saved.questions.length-1));
    startOnlineTicker();show('simulados');
  } catch(error) {
    state.onlineRecovery=true;
    alertError({message:'Simulado online preservado. Confira a conexão e a chave para recuperá-lo.'});
    if(state.page==='dashboard')render();
  }
}
function saveOnlineExam() {
  if(!state.onlineExam)return;
  if(state.onlineExam.questions.some(q=>!q.local))return;
  try { call('saveQuestDraft',JSON.stringify({...state.onlineExam,version:1,index:state.index})); }
  catch(error){alertError(error);}
}
function localDayKey(date = new Date()) {
  return `${date.getFullYear()}-${String(date.getMonth()+1).padStart(2,'0')}-${String(date.getDate()).padStart(2,'0')}`;
}
function calendarDaysUntil(year, month, day, today = new Date()) {
  return Math.max(0, Math.round((Date.UTC(year,month-1,day)-Date.UTC(today.getFullYear(),today.getMonth(),today.getDate()))/86400000));
}
function watchCalendar() {
  state.calendarDay = localDayKey();
  state.calendarWeek = call('studyOverview').currentWeek;
  if (state.calendarWatcher) clearInterval(state.calendarWatcher);
  state.calendarWatcher = setInterval(checkCalendarDay, 30000);
  window.addEventListener('focus', checkCalendarDay);
  document.addEventListener('visibilitychange', checkCalendarDay);
}
function checkCalendarDay() {
  const today = localDayKey();
  if (today === state.calendarDay) return;
  try {
    const currentWeek = call('studyOverview').currentWeek;
    if (state.studyWeek === state.calendarWeek) state.studyWeek = currentWeek;
    if (state.setupWeek === state.calendarWeek) state.setupWeek = currentWeek;
    state.calendarDay = today;
    state.calendarWeek = currentWeek;
    if (!state.exam) refreshData();
    if (['dashboard','cronograma','revisao'].includes(state.page) || (state.page === 'simulados' && !state.exam)) render();
  } catch (error) { alertError(error); }
}
async function recoverQuestPending() {
  const raw=call('readQuestPending');if(!raw)return;
  const pending=JSON.parse(raw), answers=pending.answers||{}, marked=pending.marked||[];
  let correct=0;
  const questions=[];
  for(const q of pending.questions) {
    let index=q.answerIndex;
    if(!q.local && answers[q.id]!==undefined) {
      const options=q.trueFalse?['Certo','Errado']:Array.from({length:q.count},(_,i)=>letters[i]);
      index=await runAsync('questAnswer',q.id,JSON.stringify(options));
    }
    const right=answers[q.id]!==undefined && answers[q.id]===index;
    if(right)correct++;
    questions.push({...q,answerIndex:index,subject:q.subject||'Quest API'});
  }
  const usedSeconds=Math.max(0,Math.min(Math.floor((pending.finishedAt-pending.startedAt)/1000),Math.floor((pending.deadline-pending.startedAt)/1000)));
  // Store aggregate metrics only. External question content is unavailable offline.
  call('recordOnlineResult',JSON.stringify({...pending,questions,correct,usedSeconds,finishedAt:pending.finishedAt}));
  const localAnswers=Object.fromEntries(questions.filter(q=>q.local).map(q=>[q.id.slice(6),{answer:answers[q.id]??null,marked:marked.includes(q.id)}]));
  if(Object.keys(localAnswers).length)call('recordMixedAnswers',JSON.stringify(localAnswers));
  call('clearQuestPending');refreshData();notify('Correção recuperada no histórico.','success');show('historico');
}
function pendingQuestBanner() {
  let raw='';try{raw=call('readQuestPending');}catch(_) {return;}
  if(!raw)return;
  const box=document.createElement('div');box.className='card';
  box.textContent='Há respostas entregues com correção pendente. ';
  const button=document.createElement('button');button.className='btn';button.textContent='Tentar corrigir';
  button.onclick=async()=>{button.disabled=true;try{await recoverQuestPending();}catch(e){alertError(e);}finally{button.disabled=false;}};
  box.append(button);$('content').prepend(box);
}
function render() {
  if (state.page === 'dashboard') $('content').innerHTML = dashboard();
  else if (state.page === 'simulados') state.onlineExam ? renderOnlineExam() : state.exam ? renderExam() : renderSetup();
  else if (state.page === 'resultado') state.onlineResult ? renderOnlineResult() : renderResult(call('result', state.resultId));
  else if (state.page === 'beta') renderBeta();
  else if (state.page === 'banco') renderBank();
  else if (state.page === 'historico') renderHistory();
  else if (state.page === 'cronograma') renderSchedule();
  else if (state.page === 'revisao') renderReview();
  else if (state.page === 'discursivas') renderEssays();
  else if (state.page === 'config') $('content').innerHTML = config();
  else $('content').innerHTML = planned(state.page);
  wire();
  if(state.page==='historico') {
    const button=document.createElement('button');button.className='btn secondary';
    button.textContent='Revisar erros online';
    button.onclick=async()=>{
      button.disabled=true;
      try {
        const rows=await runAsync('questCompletedHistory');
        if(!rows.length){notify('Nenhuma correção recente disponível.','info');return;}
        const list=document.createElement('div');list.className='card stack';
        const title=document.createElement('h2');title.textContent='Correções online recentes';list.append(title);
        rows.forEach(row=>{
          const open=document.createElement('button');open.className='btn secondary';
          open.textContent=localDate(new Date(row.finishedAt||row.startedAt).toISOString());
          open.onclick=()=>{state.onlineResult=row;state.onlineErrorsOnly=true;show('resultado');};
          list.append(open);
        });
        $('content').querySelector('[data-quest-history]')?.remove();
        list.dataset.questHistory='true';$('content').append(list);
      } catch(error){alertError(Error('Verifique a conexão e a assinatura Quest API.'));}
      finally{button.disabled=false;}
    };
    $('content').prepend(button);
  }
  if(state.page==='dashboard'&&state.onlineRecovery) {
    const notice=document.createElement('div');notice.className='card';
    notice.innerHTML='<p>Há um simulado online salvo. Verifique a conexão para recuperá-lo.</p><button class="btn" id="retry-online">Recuperar simulado</button> <button class="btn secondary" id="drop-online">Descartar</button>';
    $('content').prepend(notice);
    $('retry-online').onclick=()=>restoreOnlineExam();
    $('drop-online').onclick=()=>{if(confirm('Descartar o progresso online salvo?')){call('clearQuestDraft');state.onlineRecovery=false;render();}};
  }
  animateContent($('content'));
}
function animateContent(element) {
  element.classList.remove('screen-enter'); void element.offsetWidth; element.classList.add('screen-enter');
}
function showResult(id) { state.onlineResult=null;state.resultId = id; show('resultado'); }

function dashboard() {
  const stats = state.data.stats;
  const goal = call('dailyGoal');
  const schedule = call('studyOverview'), review = call('reviewSummary');
  const today = new Date();
  const examDate = call('examDate');
  const plan=call('personalPlan');
  const [examYear, examMonth, examDay] = (examDate||'2000-01-01').split('-').map(Number);
  const days = examDate?Math.max(0,calendarDaysUntil(examYear, examMonth, examDay, today)):null;
  const examLabel = [examDay, examMonth, examYear].map(n => String(n).padStart(2, '0')).join('/');
  const todayLabel = today.toLocaleDateString('pt-BR', {weekday:'long', day:'numeric', month:'long', year:'numeric'});
  const weakest = stats.subjects[0], strongest = stats.subjects[stats.subjects.length - 1];
  return `<div class="grid">
    <div class="card hero span2"><span class="badge">${esc(plan.name || (plan.legacy?'Plano anterior':'Seu plano de estudos'))}</span><h2>Pratique com foco e acompanhe sua evolução.</h2><p>Com internet e chave ativa, o simulado consulta a Quest API. Sem conexão, usa o banco local.</p><button class="btn" data-go="simulados">${state.exam || state.onlineExam ? 'Continuar simulado' : 'Iniciar simulado'} →</button> <button class="btn secondary" id="edit-personal-plan">${plan.name||plan.legacy?'Editar seu plano':'Colocar seu plano'} →</button></div>
    <div class="card"><span class="tag">CONTAGEM REGRESSIVA</span><div class="stat-number">${days??'—'}</div><div class="muted">${examDate?'dias até '+examLabel:'Escolha a data da prova'}</div><div class="hint" style="margin-top:12px">Hoje: ${esc(todayLabel)}</div><label for="exam-date">Data da prova</label><input id="exam-date" type="date" min="2000-01-01" max="2100-12-31" value="${esc(examDate)}"><button class="btn secondary" id="pick-exam-date">Selecionar no calendário</button></div>
    <div class="card"><span class="tag">QUESTÕES HOJE</span><div class="stat-number">${stats.todayAnswers}</div><div class="muted">${stats.weekAnswers} respondidas nesta semana</div></div>
    <div class="card"><span class="tag">APROVEITAMENTO MÉDIO</span><div class="stat-number">${stats.exams ? stats.averagePercent + '%' : '—'}</div><div class="muted">${stats.exams} simulados entregues</div></div>
    <div class="card"><span class="tag">TEMPO DE TREINO</span><div class="stat-number">${duration(stats.studySeconds)}</div><div class="muted">em simulados locais e online concluídos</div></div>
    <div class="card span3"><div class="row" style="justify-content:space-between"><div><span class="tag">META DIÁRIA</span><h2>${Math.floor(goal.todaySeconds/60)} de ${goal.minutes} minutos hoje</h2></div><div class="row"><select id="daily-goal-minutes" aria-label="Meta diária em minutos">${[...new Set([0,10,15,20,25,30,40,45,50,60,90,120,180,240,360,480,goal.minutes])].sort((a,b)=>a-b).map(n=>`<option value="${n}" ${n===goal.minutes?'selected':''}>${n===0?'Sem meta':n+' min'}</option>`).join('')}</select><button class="btn secondary" id="save-daily-goal">Ajustar meta</button></div></div><div class="progress" style="margin-top:12px"><div style="width:${Math.min(100,Math.round(goal.todaySeconds/(Math.max(1,goal.minutes)*60)*100))}%"></div></div><div class="hint">Soma simulados locais concluídos e minutos registrados nos blocos de hoje.</div></div>
  </div><div class="grid" style="margin-top:18px">
    <div class="card span2"><div class="row" style="justify-content:space-between"><h2>Evolução semanal</h2><button class="btn secondary" data-go="historico">Ver histórico →</button></div>${evolutionChart(stats.evolution)}</div>
    <div class="card"><span class="tag">ANÁLISE POR DISCIPLINA</span><h2>Seus pontos de atenção</h2>${weakest ? `<p>Menor aproveitamento: <strong>${esc(weakest.subject)}</strong> (${weakest.percent}%).</p><p>Maior aproveitamento: <strong>${esc(strongest.subject)}</strong> (${strongest.percent}%).</p>` : '<p>Após entregar seu primeiro simulado, suas disciplinas aparecerão aqui.</p>'}<p class="muted">${state.data.available} questões autorais em ${state.data.subjects.length} disciplinas.</p></div>
  </div><div class="grid" style="margin-top:18px">
    <div class="card"><span class="tag">ACERTOS</span><div class="stat-number">${stats.correct}</div><div class="muted">questões corretas nos simulados</div></div>
    <div class="card"><span class="tag">ERROS</span><div class="stat-number">${stats.wrong}</div><div class="muted">questões para revisar</div></div>
    <div class="card"><span class="tag">EM BRANCO</span><div class="stat-number">${stats.blank}</div><div class="muted">questões não respondidas</div></div>
  </div><div class="grid" style="margin-top:18px"><div class="card span2"><div class="row" style="justify-content:space-between"><div><span class="tag">CRONOGRAMA</span><h2>${plan.name||plan.legacy?"Semana "+(schedule.currentWeek+1)+" de "+schedule.weeks.length:"Crie seu plano"}</h2></div><button class="btn secondary" data-go="cronograma">Abrir cronograma →</button></div><div class="progress"><div style="width:${Math.min(100,Math.round(schedule.doneMinutes/Math.max(1,schedule.plannedMinutes)*100))}%"></div></div><div class="hint">${Math.floor(schedule.doneMinutes/60)}h ${schedule.doneMinutes%60}min estudadas de ${Math.floor(schedule.plannedMinutes/60)}h planejadas</div></div><div class="card"><span class="tag">REVISÃO DE ERROS</span><div class="stat-number">${review.dueCount}</div><div class="muted">questões no prazo para revisão</div><button class="btn secondary" data-go="revisao" style="margin-top:16px">Revisar →</button></div></div><div class="card" style="margin-top:18px"><span class="tag">MEU CONTEÚDO • QUEST API</span><h2>Treino do cronograma</h2><p>Escolha automática de matéria e assunto do seu plano, em todas as bancas e com custo exibido antes da busca.</p><button class="btn" id="plan-quest">Preparar questões do meu plano →</button></div>`;
}
function evolutionChart(items) {
  if (!items.length) return '<div class="empty">O gráfico aparecerá após seu primeiro simulado entregue.</div>';
  return `<div class="chart">${items.map(item => `<div class="chart-column"><div class="chart-value">${item.percent}%</div><div class="chart-bar-track"><div class="chart-bar" style="height:${Math.max(item.percent, 2)}%"></div></div><small>${esc(item.week.slice(5))}</small></div>`).join('')}</div><div class="hint">Média de acertos por semana de entrega</div>`;
}

const difficultyNames=['Todas','1 · Básico','2 · Intermediário','3 · Avançado','4 · Complexo','5 · Especialista'];
function renderSetup() {
  const subjects = ['Todas', ...new Set([...state.data.subjects,...(call('personalPlan').topics||[]).map(t=>t.subject),
    'Português','Engenharia de Software','Matemática e Raciocínio Lógico','Banco de Dados',
    'Legislação Institucional','Segurança da Informação','Desenvolvimento de Sistemas',
    'Inteligência Artificial e sistemas agentivos','Redes e Sistemas Operacionais','Governança de TI ou Legislação de TI'])];
  const weeks = call('studyOverview');
  const hasApiKey=call('hasQuestKey');
  if (state.setupWeek===null || state.setupWeek < 0 || state.setupWeek > 10) state.setupWeek = weeks.currentWeek;
  $('content').innerHTML = `<div class="card"><span class="tag">NOVO TREINO</span><h2>Configurar simulado</h2><p>O banco contém ${state.data.available} questões locais revisadas.</p><div class="form-grid">
    <div><label for="exam-source">Fonte de questões</label><select id="exam-source"><option value="auto" ${hasApiKey?'':'disabled'}>Integrada: Quest API e banco local</option><option value="local" ${hasApiKey?'':'selected'}>Somente banco local</option></select><div class="hint">Ao iniciar, a Quest API pode cobrar pelas questões retornadas com gabarito. A busca usa até 20 por vez.</div></div>
    <div><label for="exam-mode">Tipo de treino</label><select id="exam-mode"><option value="normal" ${state.setupMode==='normal'?'selected':''}>Simulado normal</option><option value="weekly" ${state.setupMode==='weekly'?'selected':''}>Simulado da semana</option><option value="review" ${state.setupMode==='review'?'selected':''}>Refazer meus erros</option></select><div class="hint">Questões normais inéditas até esgotar o banco elegível.</div></div>
    <div><label for="count">Quantidade de questões</label><select id="count"><option>10</option><option>15</option><option>20</option><option selected>30</option><option>45</option><option>50</option><option>70</option><option value="custom">Personalizado</option></select><input id="custom-count" class="hidden" type="number" min="1" max="500" value="30"><div class="hint">A disponibilidade e o custo são conferidos antes de começar.</div></div>
    <div><label for="minutes">Duração</label><select id="minutes">${[15,30,45,60,90,120,180].map(n => `<option ${n === 60 ? 'selected' : ''}>${n}</option>`).join('')}</select><div class="hint">O prazo persiste ao fechar o aplicativo.</div></div>
    <div id="subject-field"><label for="subject">Disciplina</label><input id="subject-search" type="search" placeholder="Buscar disciplina" aria-label="Buscar disciplina"><select id="subject">${subjects.map(s => `<option>${esc(s)}</option>`).join('')}</select></div>
    <div id="difficulty-field"><label for="exam-difficulty">Dificuldade</label><select id="exam-difficulty"><option value="0">Todas, inclusive não classificadas</option>${[1,2,3,4,5].map(n=>`<option value="${n}">${difficultyNames[n]}</option>`).join('')}</select><div class="hint">O nível filtra a fonte selecionada.</div></div>
    <div id="week-field"><label for="week-number">Semana</label><select id="week-number">${weeks.weeks.map(w=>`<option value="${w.index}" ${w.index===state.setupWeek?'selected':''}>Semana ${w.index+1} • ${dateOnly(w.start)} a ${dateOnly(w.end)}</option>`).join('')}</select></div>
    <div id="repeat-field"><label class="check-label"><input type="checkbox" id="allow-repeat"> Incluir questões já respondidas</label><div class="hint">Use quando o banco inédito for insuficiente.</div></div>
    <div id="proportional-field"><label class="check-label"><input type="checkbox" id="proportional" checked> Distribuir proporcionalmente por disciplina</label><div class="hint">A quantidade de cada disciplina segue a participação dela no conjunto elegível.</div></div>
    </div><div id="setup-summary" class="hint" role="status"></div><div id="availability" class="availability-box"></div><div class="row" style="margin-top:26px"><button class="btn" id="start">Começar simulado →</button></div></div>`;
  $('exam-mode').onchange=()=>{state.setupMode=$('exam-mode').value;updateAvailability();};
  $('exam-source').onchange=updateAvailability;
  $('count').onchange = () => { $('custom-count').classList.toggle('hidden', $('count').value !== 'custom'); updateAvailability(); };
  $('subject-search').oninput=()=>{const query=$('subject-search').value.toLocaleLowerCase('pt-BR');
    for(const option of $('subject').options) option.hidden=option.value!=='Todas' && !option.value.toLocaleLowerCase('pt-BR').includes(query);};
  $('subject').onchange = updateAvailability; $('exam-difficulty').onchange=updateAvailability; $('week-number').onchange=()=>{state.setupWeek=Number($('week-number').value);updateAvailability();};
  $('allow-repeat').onchange=updateAvailability; $('custom-count').oninput = updateAvailability;
  const summary=()=>{const count=$('count').value==='custom'?$('custom-count').value:$('count').value;
    $('setup-summary').textContent=`${$('exam-mode').value} · ${$('subject').value} · ${difficultyNames[Number($('exam-difficulty').value)]} · ${count} questões · ${$('minutes').value} min`;};
  $('content').querySelectorAll('select,input').forEach(el=>el.addEventListener('change',summary));summary();
  updateAvailability();
  $('start').onclick = async () => { try {
    const count = $('count').value === 'custom' ? Number($('custom-count').value) : Number($('count').value);
    const minutes = Number($('minutes').value), subject = $('subject').value;
    const repeat=$('allow-repeat').checked, mode=$('exam-mode').value,difficulty=Number($('exam-difficulty').value),proportional=$('proportional').checked;
    if (!Number.isInteger(count) || count < 1) throw Error('Informe uma quantidade válida.');
    $('start').disabled=true;
    if(mode!=='review'&&$('exam-source').value==='auto') {
      state.preparingCancelled=false;
      $('availability').innerHTML='Aguarde, buscando questões no cache/API… <button class="btn secondary" id="cancel-prepare">Cancelar</button>';
      $('cancel-prepare').onclick=()=>{state.preparingCancelled=true;$('cancel-prepare').disabled=true;};
      let connected=false;
      try { await runAsync('questQuota'); connected=true; }
      catch (_) { $('availability').textContent='Quest API indisponível. Tentando banco local...'; }
      if(connected) {
        try { await startOnlineExam({count,minutes,subject,mode,difficulty,repeat}); return; }
        catch (error) {
          $('availability').textContent = 'Não foi possível iniciar pela Quest API. Selecione somente banco local para continuar.';
          $('exam-source').value = 'local';
          $('start').disabled = false;
          alertError(error);
          updateAvailability();
          return;
        }
      }
    }
    state.onlineResult=null;
    state.exam = mode==='weekly' ? call('startWeeklyConfigured',count,minutes,state.setupWeek,repeat,difficulty,proportional)
      : mode==='review' ? call('startReview',count,minutes) : call('startConfigured',count,minutes,subject,repeat,difficulty,proportional);
    state.index = 0; startTicker(); render();
  } catch (error) { $('start').disabled=false; alertError(error); } };
}
async function startOnlineExam({count,minutes,subject,mode,difficulty=0,repeat=false}) {
  const week=mode==='weekly'?state.setupWeek:call('studyOverview').currentWeek;
  const localPool=call('mixedCandidates',subject,week,mode==='weekly',repeat,difficulty,count);
  const local=localPool.slice(0,Math.ceil(count/2));
  const onlineWanted=count-local.length;
  if(!onlineWanted) {
    state.onlineExam={questions:local,answers:{},marked:[],startedAt:Date.now(),deadline:Date.now()+minutes*60000,cost:0,partialError:''};
    state.onlineResult=null;state.index=0;saveOnlineExam();startOnlineTicker();show('simulados');return;
  }
  const bank=null;
  const slots=call('studyWeek',week);
  const candidates=subject!=='Todas'&&mode==='normal'
    ? [{subject,topic:slots.find(slot=>normalizeStudyName(slot.subject)===normalizeStudyName(subject))?.topic||''}]
    : slots.filter(slot=>!slot.subject.startsWith('Questões e revisão')&&!slot.subject.startsWith('Estudo de caso'));
  const targets=[];
  for(const slot of candidates) {
    const requests=subject!=='Todas'&&mode==='normal'?questSubjectsFor(subject):[officialPlanMatter(slot.subject,slot.topic)];
    for(const requested of requests) {
      if(!requested||targets.some(t=>normalizeStudyName(t.subject)===normalizeStudyName(requested)))continue;
      const found=(await runAsync('questFilter','materias',requested,'')).items||[];
      const official=found.find(v=>normalizeStudyName(v)===normalizeStudyName(requested));
      if(!official)continue;
      let topic='';
      if(mode==='weekly'&&slot.topic) {
        const topics=(await runAsync('questFilter','assuntos',slot.topic,official)).items||[];
        topic=topics.find(v=>normalizeStudyName(v)===normalizeStudyName(slot.topic))||'';
        if(!topic)continue;
      }
      targets.push({subject:official,topic,cursor:call('questCursor',JSON.stringify([official,topic||null,difficulty||null]))||null,done:false});
    }
  }
  if(!targets.length)throw Error('Nenhuma matéria compatível no catálogo oficial.');
  const quote=await runAsync('questQuote',onlineWanted);
  const questions=[],ids=new Set();let spent=0,requests=0;
  while(questions.length<quote.count&&targets.some(t=>!t.done)&&requests<40) {
    for(const target of targets) {
      if(target.done||questions.length>=quote.count||requests>=40)continue;
      if(state.preparingCancelled)throw Error('Busca cancelada.');
      const criteria={bank,subject:target.subject,topic:target.topic||null,year:null,difficulty:difficulty||null,cursor:target.cursor,limit:Math.min(20,Math.max(1,Math.ceil((quote.count-questions.length)/targets.filter(t=>!t.done).length)))};
      const page=await runAsync('questSearch',JSON.stringify(criteria));requests++;
      spent+=page.estimatedCredits||0;
      for(const row of page.items||[]) {
        const q=row.draft,id=q.externalId||q.sourceRef;
        if(!id||ids.has(id)||normalizeStudyName(q.subject)!==normalizeStudyName(target.subject)||(difficulty&&q.difficulty!==difficulty))continue;
        if(target.topic&&normalizeStudyName(q.topic)!==normalizeStudyName(target.topic))continue;
        ids.add(id);questions.push({id,subject:q.subject,topic:q.topic,statement:q.statement,options:q.options,answerIndex:q.answerIndex,explanation:row.explanation||'',attribution:row.attribution||''});
      }
      target.done=!page.hasMore||!page.nextCursor||page.nextCursor===target.cursor||(!(page.items||[]).length&&!(page.skipped||[]).length);
      target.cursor=page.nextCursor;
      if(!target.done)call('saveQuestCursor',JSON.stringify([target.subject,target.topic||null,difficulty||null]),target.cursor);
    }
  }
  const mixed=[...local,...questions,...localPool.slice(local.length,local.length+Math.max(0,count-local.length-questions.length))];
  if(!mixed.length)throw Error('Nenhuma questão compatível foi encontrada.');
  if(mixed.length<count&&!confirm('Encontradas '+mixed.length+' de '+count+' questões com os filtros atuais. Continuar com essa quantidade?'))throw Error('Busca encerrada. Ajuste os filtros para tentar novamente.');
  for(let i=mixed.length-1;i>0;i--){const j=Math.floor(Math.random()*(i+1));[mixed[i],mixed[j]]=[mixed[j],mixed[i]];}
  state.onlineExam={questions:mixed,answers:{},marked:[],startedAt:Date.now(),deadline:Date.now()+minutes*60000,cost:spent,partialError:''};
  state.onlineResult=null;state.index=0;saveOnlineExam();startOnlineTicker();show('simulados');

}
function updateAvailability() {
  try { const mode=$('exam-mode').value,repeat=$('allow-repeat').checked,difficulty=Number($('exam-difficulty').value);
    $('subject-field').classList.toggle('hidden',mode!=='normal');
    $('week-field').classList.toggle('hidden',mode!=='weekly');
    $('repeat-field').classList.toggle('hidden',mode==='review');
    $('difficulty-field').classList.toggle('hidden',mode==='review');
    $('proportional-field').classList.toggle('hidden',mode==='review');
    let total, fresh, details='';
    if(mode==='normal'){const data=call('availabilityConfigured',$('subject').value,difficulty);total=data.total;fresh=data.new;}
    else if(mode==='weekly'){const preview=call('weekPreview',Number($('week-number').value));const data=call('weeklyAvailabilityConfigured',Number($('week-number').value),difficulty);total=data.total;fresh=data.new;
      details=`<p>${preview.withoutQuestions} de 12 blocos não têm questões no assunto exato. Ajuste os assuntos no cronograma ou reduza a quantidade.</p>
        <details><summary>Disponibilidade por assunto antes dos filtros</summary><ul>${preview.slots.map(slot=>
          `<li>${esc(slot.subject)} · ${esc(slot.topic)} — ${slot.available}</li>`).join('')}</ul></details>`;}
    else {const data=call('reviewSummary');total=data.active;fresh=total;details=`<p>${data.dueCount} revisões já estão no prazo.</p>`;}
    const available=mode==='review'||repeat?total:fresh;
    const online=mode!=='review'&&$('exam-source').value==='auto';
    $('availability').innerHTML=online?`<strong>Simulado integrado</strong><span class="muted"> Quest API e ${available} questões locais elegíveis. A busca online consome créditos.</span>${details}`:`<strong>${available} questões elegíveis</strong> <span class="muted">(${total} no conjunto; ${fresh} inéditas)</span>${details}`;
    const requested = $('count').value === 'custom' ? Number($('custom-count').value) : Number($('count').value);
    $('start').disabled = requested < 1 || (online ? requested>70 : requested>available);
  } catch (error) { alertError(error); }
}
function startOnlineTicker() {
  if(state.timer)clearInterval(state.timer);
  state.timer=setInterval(tickOnline,500);
  tickOnline();
}
function tickOnline() {
  const exam=state.onlineExam;if(!exam)return;
  const seconds=Math.max(0,Math.ceil((exam.deadline-Date.now())/1000));
  const timer=$('timer');if(timer)timer.textContent=`${String(Math.floor(seconds/60)).padStart(2,'0')}:${String(seconds%60).padStart(2,'0')}`;
  if(seconds===0)finishOnlineExam();
}
async function finishOnlineExam() {
  const exam=state.onlineExam;if(!exam||state.correctingOnline)return;
  state.correctingOnline=true;
  if(state.timer)clearInterval(state.timer);state.timer=null;
  try {
    exam.finishedAt ||= Date.now();
    call('saveQuestPending',JSON.stringify(exam));
    notify('Consultando gabaritos para corrigir o simulado…','info');
    for(const q of exam.questions) {
      if(!q.local && q.answerIndex<0)
        q.answerIndex=await runAsync('questAnswer',q.id,JSON.stringify(q.options));
    }
  } catch(error) {
    state.correctingOnline=false;
    alertError(Error('Correção pendente. Suas respostas permanecem nesta sessão. '+error.message));
    return;
  }
  state.correctingOnline=false;
  const usedSeconds=Math.max(0,Math.min(Math.floor((exam.finishedAt-exam.startedAt)/1000),Math.floor((exam.deadline-exam.startedAt)/1000)));
  const correct=exam.questions.filter(q=>exam.answers[q.id]===q.answerIndex).length;
  try{
    const completed={...exam,usedSeconds,correct};
    if(completed.questions.every(q=>q.local)) call('saveQuestCompleted',JSON.stringify(completed));
    const localAnswers=Object.fromEntries(exam.questions.filter(q=>q.local).map(q=>[q.id.slice(6),{answer:exam.answers[q.id]??null,marked:exam.marked.includes(q.id)}]));
    if(Object.keys(localAnswers).length)call('recordMixedAnswers',JSON.stringify(localAnswers));
    call('recordOnlineResult',JSON.stringify(completed));refreshData();
  }
  catch(error){alertError(error);startOnlineTicker();return;}
  try{call('clearQuestPending');call('clearQuestDraft');}catch(error){alertError(error)}
  state.onlineErrorsOnly=false;
  state.onlineResult={...exam,finishedAt:Date.now(),usedSeconds};
  state.onlineExam=null;show('resultado');notify('Simulado entregue. Sua correção está disponível.','success');
}
function renderOnlineExam() {
  const exam=state.onlineExam,q=exam.questions[state.index],answer=exam.answers[q.id];
  const marked=exam.marked.includes(q.id),answered=Object.keys(exam.answers).length;
  const numbers=exam.questions.map((item,i)=>`<button class="number ${i===state.index?'current':''} ${exam.answers[item.id]!==undefined?'answered':''} ${exam.marked.includes(item.id)?'marked':''}" data-index="${i}">${i+1}</button>`).join('');
  $('content').innerHTML=`<div class="question-layout"><div class="card"><span class="tag">SIMULADO • QUESTÃO ${state.index+1} DE ${exam.questions.length} • ${esc(q.subject)}</span><p class="muted">${esc(q.topic)}</p><div class="question-title">${esc(q.statement)}</div>${q.options.map((option,i)=>`<button class="option ${answer===i?'selected':''}" data-online-answer="${i}"><span class="letter">${letters[i]}</span><span>${esc(option)}</span></button>`).join('')}<div class="row" style="justify-content:space-between;margin-top:24px"><button class="btn secondary" id="prev" ${state.index===0?'disabled':''}>← Anterior</button><button class="btn secondary" id="mark">${marked?'★ Marcada':'☆ Marcar'}</button><button class="btn secondary" id="next" ${state.index===exam.questions.length-1?'disabled':''}>Próxima →</button></div></div><div class="stack"><div class="card"><span class="tag">TEMPO RESTANTE</span><div id="timer" class="timer">--:--</div><div class="hint">Progresso protegido no Windows.</div></div><div class="card"><strong>Progresso ${answered}/${exam.questions.length}</strong><div class="progress" style="margin:15px 0"><div style="width:${answered/exam.questions.length*100}%"></div></div><div class="number-grid">${numbers}</div><p class="hint">Custo estimado desta busca: ${exam.cost} créditos.</p></div><button class="btn danger" id="finish">Finalizar simulado</button><button class="btn secondary" id="discard-online">Descartar sessão</button></div></div>`;
  if(q.attribution) {
    const source=document.createElement('p');source.className='hint';source.textContent='Fonte: '+q.attribution;
    $('content').querySelector('.question-title').after(source);
  }
  document.querySelectorAll('[data-online-answer]').forEach(button=>button.onclick=()=>{exam.answers[q.id]=Number(button.dataset.onlineAnswer);saveOnlineExam();renderOnlineExam();});
  document.querySelectorAll('[data-index]').forEach(button=>button.onclick=()=>{state.index=Number(button.dataset.index);saveOnlineExam();renderOnlineExam();});
  $('prev').onclick=()=>{state.index--;saveOnlineExam();renderOnlineExam();};$('next').onclick=()=>{state.index++;saveOnlineExam();renderOnlineExam();};
  $('mark').onclick=()=>{exam.marked=marked?exam.marked.filter(id=>id!==q.id):[...exam.marked,q.id];saveOnlineExam();renderOnlineExam();};
  $('discard-online').onclick=()=>{if(confirm('Descartar este simulado online e suas respostas?')){call('clearQuestDraft');clearInterval(state.timer);state.timer=null;state.onlineExam=null;show('simulados');}};
  $('finish').onclick=()=>{if(confirm(`Finalizar agora? ${exam.questions.length-answered} questões estão em branco.`))finishOnlineExam();};
  tickOnline();
}
function lessonQuery(q) {
  const text=[q.topic||'',q.statement||''].join(' ');
  const concepts=[['requisitos nao funcionais','requisitos funcionais x não funcionais'],['nao funcional','requisitos funcionais x não funcionais'],['confiabilidade','confiabilidade requisitos não funcionais'],['TCP','TCP'],['UDP','UDP'],['DNS','DNS'],['SQL','SQL'],['REST','REST'],['Scrum','Scrum'],['UML','UML'],['SOLID','SOLID'],['deadlock','deadlock'],['normaliza','normalização de bancos de dados'],['versionamento','versionamento de software'],['testes unit','testes unitários'],['processo','processos sistemas operacionais'],['subnet','sub-redes'],['transaç','transações banco de dados'],['pontua','pontuação português']];
  const found=concepts.filter(([key])=>normalizeStudyName(text).includes(normalizeStudyName(key))).map(([,label])=>label);
  const topic=String(q.topic||'').trim();
  const generic=normalizeStudyName(topic)===normalizeStudyName(q.subject||'');
  const base=found.length?found.slice(0,2).join(' '):(!generic&&topic?topic.split(/[:;>]/)[0].slice(0,75):String(q.statement||'').replace(/[^\p{L}\s]/gu,' ').split(/\s+/).filter(w=>w.length>4).slice(0,5).join(' '));
  return (base||'conceitos')+' explicação questões concursos';
}
function qualityLesson(q) {
  const text=normalizeStudyName([q.statement,...q.options].join(' '));
  if(!text.includes('confiabilidade')||!text.includes('nao funcional'))return null;
  const correct=normalizeStudyName(q.options[q.answerIndex]||'');
  if(!correct.includes('nao funcional')&&!correct.includes('qualidade'))return null;
  return 'Confiabilidade descreve a capacidade de manter o serviço funcionando sob condições definidas. É um atributo de qualidade e um requisito não funcional. Para resolver, pergunte se a frase descreve uma ação do sistema ou uma qualidade dessa ação. Uma funcionalidade descreve o que o sistema faz.';
}
function basicExplanation(q, selected) {
  const official=q.explanation&&q.explanation.trim();
  const lesson=qualityLesson(q);
  const answer=letters[q.answerIndex]+' — '+(q.options[q.answerIndex]||'');
  const status=selected===undefined?'Em branco.':selected===q.answerIndex?'Você acertou.':'Sua resposta: '+letters[selected]+' — '+q.options[selected]+'.';
  return status+' Gabarito informado: '+answer+'. '+(official?'Comentário da fonte: '+official:lesson?'Explicação didática local: '+lesson:'Justificativa indisponível para este enunciado. Consulte uma fonte de estudo antes de concluir o raciocínio.');
}
function addBatchReview() {
  const buttons=[...document.querySelectorAll('[data-gemini-local],[data-gemini-review]')].filter(b=>!b.dataset.geminiReview || state.onlineResult?.questions[Number(b.dataset.geminiReview)]?.local);
  if(!buttons.length)return;
  const bar=document.createElement('div');bar.className='card';
  const start=document.createElement('button');start.className='btn secondary';start.textContent='Explicar todas com IA';
  const status=document.createElement('p');status.setAttribute('role','status');
  bar.append(start,status);$('content').prepend(bar);
  let offset=0;
  start.onclick=async()=>{
    const batch=buttons.slice(offset,offset+10);
    if(!confirm('Enviar até '+batch.length+' questões autorizadas ao Google para explicação? Confira a licença. Cada questão pode consumir cota.'))return;
    start.disabled=true;
    let done=0,failed=0;
    for(const button of batch){
      try{
        let data;
        if(button.dataset.geminiLocal)data=JSON.parse(button.dataset.geminiLocal);
        else {const q=state.onlineResult.questions[Number(button.dataset.geminiReview)];data={localId:q.local?Number(q.id.replace('local:','')):0,selected:state.onlineResult.answers[q.id]??-1};}
        if(!Number.isInteger(data.selected)||data.selected<0)delete data.selected;
        const r=await runAsync('geminiReview',JSON.stringify({...data,authorized:true}));
        if(r.cancelled)break;
        button.nextElementSibling.textContent=(r.cached?'Explicação de IA salva: ':'Explicação gerada por IA, sujeita a erros: ')+r.text;
        done++;
      }catch(e){failed++;button.nextElementSibling.textContent='Falha. Tente novamente nesta questão: '+e.message;}
      status.textContent=done+' explicadas · '+failed+' falhas · lote de '+batch.length;
    }
    offset+=batch.length;
    start.textContent=offset<buttons.length?'Explicar próximo lote com IA':'Lotes concluídos';
    start.disabled=offset>=buttons.length;
  };
}
function renderOnlineResult() {
  const result=state.onlineResult,total=result.questions.length;
  const correct=result.questions.filter(q=>result.answers[q.id]===q.answerIndex).length;
  const answered=Object.keys(result.answers).length;
  $('content').innerHTML=`<div class="card hero"><span class="badge">SIMULADO QUEST API CONCLUÍDO</span><h2>${correct} de ${total} acertos</h2><p>Tempo: ${duration(result.usedSeconds)} · ${answered} respondidas · custo estimado: ${result.cost} créditos.</p><p>As últimas 10 correções ficam protegidas por até 30 dias. A consulta posterior de conteúdo Quest exige assinatura válida.</p><div class="row"><button class="btn" data-go="historico">Ver histórico →</button><button class="btn secondary" data-go="simulados">Novo simulado</button></div></div><h2 class="section-title">Correção</h2><div class="stack">${result.questions.map((q,i)=>`<div class="card"><span class="tag">QUESTÃO ${i+1} • ${esc(q.subject)} / ${esc(q.topic)}</span><h2>${esc(q.statement)}</h2>${q.options.map((option,j)=>`<div class="result-option ${j===q.answerIndex?'correct-option':''} ${j===result.answers[q.id]&&j!==q.answerIndex?'wrong-option':''}"><span class="letter">${letters[j]}</span>${esc(option)} ${j===q.answerIndex?'• gabarito':''} ${j===result.answers[q.id]?'• sua resposta':''}</div>`).join('')}${q.local ? `<button class="btn secondary" data-gemini-review="${i}">Explicar com Gemini</button>` : '<p class="hint">Questão Quest sem autorização para envio à IA externa. Consulte a correção oficial.</p>'}<div class="commentary" id="gemini-${i}" role="status"></div><p class="hint">Pesquisa: ${esc(lessonQuery(q))}</p><button class="btn secondary" data-video-search="online" data-subject="${esc(q.subject)}" data-topic="${esc(lessonQuery(q))}">Buscar aulas no YouTube ↗</button></div>`).join('')}</div>`;
  document.querySelectorAll('[data-gemini-review]').forEach(button=>button.onclick=async()=>{
    const i=Number(button.dataset.geminiReview),q=result.questions[i],out=$('gemini-'+i);
    if(!confirm('Enviar somente este enunciado, alternativas, gabarito e resposta ao Google? Confira a licença. No nível gratuito o conteúdo pode ser usado para melhorar produtos.'))return;
    button.disabled=true;out.textContent='Aguardando Gemini…';
    try {
      const r=await runAsync('geminiReview',JSON.stringify({localId:q.local?Number(q.id.replace('local:','')):0,selected:result.answers[q.id]??-1,authorized:true}));
      out.textContent=r.cancelled?'Envio cancelado.':(r.cached?'Explicação de IA salva: ':'Explicação gerada por IA, sujeita a erros: ')+r.text;
    } catch(e){out.textContent=e.message;} finally{button.disabled=false;}
  });
  addBatchReview();
  const stack=$('content').querySelector('.stack');
  const cards=Array.from(stack.children);
  cards.forEach((card,i)=>{
    const q=result.questions[i];
    const explanation=document.createElement('p');explanation.className='commentary';
    explanation.textContent=basicExplanation(q,result.answers[q.id]);
    if(typeof card.append==='function')card.append(explanation);
    if(q.attribution&&typeof card.append==='function') {
      const source=document.createElement('p');source.className='hint';source.textContent='Fonte: '+q.attribution;card.append(source);
    }
  });
  const toggle=document.createElement('button');
  toggle.className='btn secondary';
  const applyFilter=()=>{
    toggle.textContent=state.onlineErrorsOnly?'Mostrar todas':'Mostrar erros e questões em branco';
    cards.forEach((card,i)=>{const q=result.questions[i];
      card.style.display=state.onlineErrorsOnly&&result.answers[q.id]===q.answerIndex&&!(result.marked||[]).includes(q.id)?'none':'';
    });
  };
  toggle.onclick=()=>{state.onlineErrorsOnly=!state.onlineErrorsOnly;applyFilter();};
  stack.parentNode.insertBefore(toggle,stack);
  applyFilter();
}
function dateOnly(iso){return new Date(`${iso}T12:00:00`).toLocaleDateString('pt-BR',{day:'2-digit',month:'2-digit'});}
function startTicker() {
  if (state.timer) clearInterval(state.timer);
  state.monoStart = performance.now(); state.monoRemaining = state.exam.remainingSeconds;
  state.timer = setInterval(tick, 500); tick();
}
function remaining() {
  if (!state.exam) return 0;
  const wall = (Date.parse(state.exam.deadline) - Date.now()) / 1000;
  const mono = state.monoRemaining - (performance.now() - state.monoStart) / 1000;
  return Math.max(0, Math.ceil(Math.min(wall, mono)));
}
function tick() {
  if (!state.exam) return;
  const left = remaining(), timer = $('timer');
  if (timer) timer.textContent = `${String(Math.floor(left / 60)).padStart(2,'0')}:${String(left % 60).padStart(2,'0')}`;
  if (left <= 0) { clearInterval(state.timer); try {
    const id = state.exam.id; call('finish', id); state.exam = null; refreshData(); showResult(id);
  } catch (error) { alertError(error); } }
}
function renderExam() {
  const exam = state.exam, q = exam.questions[state.index], answer = exam.answers[q.id];
  const marked = exam.marked.includes(q.id), answered = Object.keys(exam.answers).length;
  const numbers = exam.questions.map((item,i) => `<button class="number ${i === state.index ? 'current' : ''} ${exam.answers[item.id] !== undefined ? 'answered' : ''} ${exam.marked.includes(item.id) ? 'marked' : ''}" data-index="${i}">${i + 1}</button>`).join('');
  $('content').innerHTML = `<div class="question-layout"><div class="card"><div class="row" style="justify-content:space-between"><span class="tag">QUESTÃO ${state.index + 1} DE ${exam.questions.length} • ${esc(q.subject)}</span><span class="muted">${esc(q.topic)}</span></div><div class="question-title">${esc(q.statement)}</div>
    ${q.options.map((option,i) => `<button class="option ${answer === i ? 'selected' : ''}" data-answer="${i}"><span class="letter">${letters[i]}</span><span>${esc(option)}</span></button>`).join('')}
    <div class="row" style="justify-content:space-between;margin-top:24px"><button class="btn secondary" id="prev" ${state.index === 0 ? 'disabled' : ''}>← Anterior</button><button class="btn secondary" id="mark">${marked ? '★ Marcada para revisão' : '☆ Marcar para revisão'}</button><button class="btn secondary" id="next" ${state.index === exam.questions.length - 1 ? 'disabled' : ''}>Próxima →</button></div></div>
    <div class="stack"><div class="card"><span class="tag">TEMPO RESTANTE</span><div id="timer" class="timer">--:--</div><div class="hint">O prazo continua após minimizar ou fechar.</div></div>
    <div class="card"><div class="row" style="justify-content:space-between"><strong>Progresso</strong><span>${answered}/${exam.questions.length}</span></div><div class="progress" style="margin:15px 0"><div style="width:${answered / exam.questions.length * 100}%"></div></div><div class="number-grid">${numbers}</div><div class="hint">Verde: respondida • borda âmbar: marcada</div></div><button class="btn danger" id="finish">Finalizar simulado</button></div></div>`;
  document.querySelectorAll('[data-answer]').forEach(button => button.onclick = () => saveAnswer(Number(button.dataset.answer), marked));
  document.querySelectorAll('[data-index]').forEach(button => button.onclick = () => { state.index = Number(button.dataset.index); renderExam(); });
  $('prev').onclick = () => { state.index--; renderExam(); }; $('next').onclick = () => { state.index++; renderExam(); };
  $('mark').onclick = () => saveAnswer(answer === undefined ? -1 : answer, !marked);
  $('finish').onclick = () => { if (!confirm(`Finalizar agora? ${exam.questions.length - answered} questões estão em branco. Após a entrega, as respostas não poderão ser alteradas.`)) return;
    try { call('finish', exam.id); state.exam = null; clearInterval(state.timer); refreshData(); showResult(exam.id); }
    catch (error) { alertError(error); } };
  tick();
}
function saveAnswer(answer, marked) {
  const exam = state.exam, q = exam.questions[state.index];
  try { call('save', exam.id, q.id, answer, marked);
    if (answer < 0) delete exam.answers[q.id]; else exam.answers[q.id] = answer;
    if (marked && !exam.marked.includes(q.id)) exam.marked.push(q.id);
    if (!marked) exam.marked = exam.marked.filter(id => id !== q.id);
    renderExam();
  } catch (error) { alertError(error);
    try { const latest = call('reload', exam.id); if (latest.status !== 'ACTIVE') {
      state.exam = null; clearInterval(state.timer); refreshData(); showResult(exam.id);
    } } catch (_) {} }
}

function renderResult(result) {
  const total = result.correct + result.wrong + result.blank;
  const scores = result.subjects.map(s => `<div class="score-row"><span>${esc(s.subject)} <small class="muted">peso ${s.weight}</small></span><div class="score-track"><div style="width:${s.percent}%"></div></div><strong>${s.correct}/${s.total} • ${s.percent}%</strong></div>`).join('');
  $('content').innerHTML = `<div class="grid"><div class="card hero span2"><span class="badge">SIMULADO ENTREGUE</span><h2>${result.percent}% de aproveitamento</h2><p>${result.correct} acertos em ${total} questões válidas. ${result.voided ? result.voided + ' anulada(s) fora do cálculo.' : ''}</p><div class="row"><button class="btn" data-go="historico">Ver histórico →</button><button class="btn secondary" data-go="simulados">Novo simulado</button></div></div><div class="card"><span class="tag">PONTUAÇÃO PONDERADA</span><div class="stat-number">${result.weightedPercent}%</div><div class="muted">Estimativa de treino • gerais peso 1, específicas peso 2</div></div><div class="card"><span class="tag">ACERTOS</span><div class="stat-number">${result.correct}</div><div class="muted">questões corretas</div></div><div class="card"><span class="tag">ERROS E BRANCOS</span><div class="stat-number">${result.wrong} / ${result.blank}</div><div class="muted">erros / sem resposta</div></div><div class="card"><span class="tag">TEMPO UTILIZADO</span><div class="stat-number" style="font-size:29px">${duration(result.usedSeconds)}</div><div class="muted">Entregue em ${localDate(result.finishedAt)}</div></div></div>
    <div class="grid" style="margin-top:18px"><div class="card span3"><h2>Desempenho por disciplina</h2>${scores || '<p class="muted">Nenhuma questão válida.</p>'}</div></div><h2 class="section-title">Correção questão por questão</h2><div class="stack">${result.questions.map(resultQuestion).join('')}</div>`;
  addBatchReview();
}
function resultQuestion(q) {
  const statusText = {CORRECT:'Acerto',WRONG:'Erro',BLANK:'Em branco',VOID:'Anulada'}[q.status];
  const statusClass = q.status.toLowerCase();
  return `<div class="card result-question"><div class="row" style="justify-content:space-between"><span class="tag">QUESTÃO ${q.position + 1} • ${esc(q.subject)} / ${esc(q.topic)}</span><span class="result-status ${statusClass}">${statusText}</span></div><h2>${esc(q.statement)}</h2><div class="result-options">${q.options.map((option,i) => `<div class="result-option ${!q.voided && i === q.correctIndex ? 'correct-option' : ''} ${i === q.selectedIndex && i !== q.correctIndex ? 'wrong-option' : ''}"><span class="letter">${letters[i]}</span><span>${esc(option)}</span>${!q.voided && i === q.correctIndex ? '<strong>Gabarito</strong>' : ''}${i === q.selectedIndex ? '<small>Sua resposta</small>' : ''}</div>`).join('')}</div><div class="hint">${q.voided ? 'Questão anulada; excluída da pontuação.' : `Gabarito cadastrado: ${letters[q.correctIndex]} • ${esc(q.source)}`}</div>${q.voided ? '' : `<p class="commentary">${esc(basicExplanation({...q,answerIndex:q.correctIndex,explanation:q.commentary},q.selectedIndex == null || q.selectedIndex < 0 ? undefined : q.selectedIndex))}</p>`}${q.voided?'':`<button class="btn secondary" data-gemini-local="${esc(JSON.stringify({localId:q.id,selected:q.selectedIndex}))}">Explicar com Gemini</button><div class="commentary" role="status"></div>`}<button class="btn secondary" data-video-search="${q.id}" data-subject="" data-topic="${esc(lessonQuery(q))}">Buscar aulas no YouTube ↗</button></div>`;
}

function renderHistory() {
  const history = call('history'), onlineHistory = call('onlineHistory'), stats = call('stats'); state.data.stats = stats;
  $('content').innerHTML = `<div class="grid"><div class="card"><span class="tag">SIMULADOS ENTREGUES</span><div class="stat-number">${stats.exams}</div><div class="muted">${stats.correct} acertos • ${stats.wrong} erros • ${stats.blank} em branco</div></div><div class="card"><span class="tag">APROVEITAMENTO MÉDIO</span><div class="stat-number">${stats.exams ? stats.averagePercent + '%' : '—'}</div><div class="muted">média dos simulados</div></div><div class="card"><span class="tag">TEMPO TOTAL</span><div class="stat-number" style="font-size:29px">${duration(stats.studySeconds)}</div><div class="muted">tempo de simulados entregues</div></div><div class="card span2"><h2>Evolução por semana</h2>${evolutionChart(stats.evolution)}</div><div class="card"><h2>Disciplinas</h2>${stats.subjects.length ? stats.subjects.map(s => `<div class="mini-subject"><span>${esc(s.subject)}</span><strong>${s.percent}%</strong></div>`).join('') : '<p class="muted">Sem resultados ainda.</p>'}</div></div>
    <div class="row" style="justify-content:space-between;margin-top:24px"><h2 class="section-title" style="margin:0">Simulados anteriores</h2><div class="row"><button class="btn secondary" data-export-results="csv">Exportar CSV</button><button class="btn secondary" data-export-results="pdf">Exportar PDF</button></div></div><div class="stack" style="margin-top:16px">${history.length ? history.map(item => `<div class="card history-row"><div><span class="tag">${localDate(item.finishedAt)}</span><h2>Simulado #${item.id}</h2><div class="muted">${item.correct} acertos • ${item.wrong} erros • ${item.blank} em branco • ${duration(item.usedSeconds)}</div></div><div class="row"><strong>${item.percent}%</strong><button class="btn secondary" data-result="${item.id}">Ver correção →</button></div></div>`).join('') : '<div class="card empty">Nenhum simulado local entregue ainda.</div>'}</div><h2 class="section-title" style="margin-top:24px">Sessões Quest API</h2><div class="stack">${onlineHistory.length ? onlineHistory.map(item => `<div class="card history-row"><div><span class="tag">${localDate(item.finishedAt)}</span><h2>Sessão online #${item.id}</h2><div class="muted">${item.correct} acertos de ${item.total} • ${duration(item.usedSeconds)}</div><small class="muted">Correções recentes exigem conexão e assinatura válida.</small></div><div class="row"><strong>${item.total ? Math.round(item.correct * 100 / item.total) : 0}%</strong><button class="btn secondary" data-online-correction="${item.id}">Ver correção →</button></div></div>`).join('') : '<div class="card empty">Nenhuma sessão online concluída ainda.</div>'}</div>`;
  document.querySelectorAll('[data-online-correction]').forEach(button=>button.onclick=async()=>{
    button.disabled=true;
    try {const row=await runAsync('onlineCorrection',button.dataset.onlineCorrection);
      state.onlineResult=row;state.onlineErrorsOnly=false;show('resultado');
    } catch(error){alertError(error);} finally{button.disabled=false;}
  });
}
function renderBank() {
  $('content').innerHTML = `<div class="bank-tabs">${[['questions','Questões disponíveis'],['author','Questões autorais'],['import','Importar CSV/JSON'],['api','Quest API'],['pending','Conferir gabaritos']].map(([key,label]) => `<button class="tab ${state.bankTab === key ? 'active' : ''}" data-bank-tab="${key}">${label}</button>`).join('')}</div><div id="bank-panel"></div>`;
  document.querySelectorAll('[data-bank-tab]').forEach(button => button.onclick = () => { state.bankTab = button.dataset.bankTab; renderBank(); });
  if (state.bankTab === 'questions') renderLocalBank();
  else if (state.bankTab === 'author') renderAuthorial();
  else if (state.bankTab === 'import') renderImport();
  else if (state.bankTab === 'pending') renderPending();
  else renderQuest();
  animateContent($('bank-panel'));
}
function renderLocalBank() {
  const subjects = ['Todas', ...state.data.subjects];
  $('bank-panel').innerHTML = `<div class="card"><div class="row" style="justify-content:space-between"><div><span class="tag">BANCO LOCAL REVISADO</span><h2>Questões disponíveis para simulado</h2></div><select id="bank-subject">${subjects.map(s => `<option ${s === state.bankSubject ? 'selected' : ''}>${esc(s)}</option>`).join('')}</select></div><label class="row" style="margin:14px 0"><input type="checkbox" id="bank-favorites-only" ${state.bankFavoritesOnly?'checked':''}> Mostrar somente favoritas</label><div id="bank-list"></div></div>`;
  $('bank-subject').onchange = () => { state.bankSubject = $('bank-subject').value; fillBank(); };
  $('bank-favorites-only').onchange = () => { state.bankFavoritesOnly = $('bank-favorites-only').checked; fillBank(); };
  fillBank();
}
function fillBank() {
  try { const favorites = new Set(call('favoriteIds'));
    const questions = call('bank', state.bankSubject).filter(q => !state.bankFavoritesOnly || favorites.has(q.id));
    $('bank-list').innerHTML = questions.length ? questions.map((q,i) => `<div class="bank-row"><div class="row" style="justify-content:space-between"><span class="tag">${esc(q.subject)} • ${esc(q.topic)}</span><button class="btn secondary" data-favorite-id="${q.id}" title="${favorites.has(q.id)?'Remover dos favoritos':'Adicionar aos favoritos'}">${favorites.has(q.id)?'★':'☆'}</button></div><strong>${i + 1}. ${esc(q.statement)}</strong><small class="muted">${esc(q.source)} • gabarito visível apenas na correção após a entrega</small></div>`).join('') : '<div class="empty">Nenhuma questão encontrada.</div>';
    document.querySelectorAll('[data-favorite-id]').forEach(button => button.onclick = () => { try { call('toggleFavorite', Number(button.dataset.favoriteId)); fillBank(); } catch(error) { alertError(error); } });
  } catch (error) { alertError(error); }
}
function renderAuthorial() {
  const rows=call('authorialQuestions'),editing=rows.find(q=>q.id===state.authorEditId);
  const q=editing||{subject:'',topic:'',statement:'',options:['','','',''],answerIndex:0,difficulty:null,explanation:'',videoUrl:''};
  $('bank-panel').innerHTML=`<div class="card"><span class="tag">QUESTÃO AUTORAL</span><h2>${editing?'Editar questão #'+editing.id:'Cadastrar questão'}</h2><p>Questões criadas aqui ficam pendentes até você conferir o gabarito. Explique a resposta e indique um vídeo se tiver uma aula confiável. Questões já usadas em simulados não podem ser alteradas para preservar os resultados.</p><div class="draft-fields"><div><label>Disciplina</label><input id="author-subject" maxlength="120" value="${esc(q.subject)}"></div><div><label>Assunto</label><input id="author-topic" maxlength="180" value="${esc(q.topic)}"></div><div class="wide"><label>Enunciado</label><textarea id="author-statement">${esc(q.statement)}</textarea></div><div class="wide"><label>Alternativas (uma por linha; 2 a 10)</label><textarea id="author-options">${esc(q.options.join('\n'))}</textarea></div><div class="wide"><label>Explicação do gabarito</label><textarea id="author-explanation" placeholder="Por que a correta está certa? Por que as outras não estão?">${esc(q.explanation)}</textarea></div><div class="wide"><label>Vídeo no YouTube (opcional)</label><input id="author-video" type="url" placeholder="https://www.youtube.com/watch?v=..." value="${esc(q.videoUrl)}"></div><div><label>Gabarito a conferir</label><select id="author-answer"></select></div><div><label>Dificuldade</label><select id="author-difficulty"><option value="0">Não classificada</option>${[1,2,3,4,5].map(n=>`<option value="${n}" ${q.difficulty===n?'selected':''}>${difficultyNames[n]}</option>`).join('')}</select></div></div><div class="row" style="margin-top:18px"><button class="btn" id="save-author">${editing?'Salvar revisão':'Adicionar como pendente'}</button>${editing?'<button class="btn secondary" id="cancel-author">Cancelar edição</button>':''}</div></div><div class="card" style="margin-top:18px"><h2>Suas questões autorais</h2>${rows.length?rows.map(row=>`<div class="bank-row"><span class="tag">${esc(row.subject)} / ${esc(row.topic)} • ${row.status==='PENDING'?'PENDENTE':'REVISADA'}</span><strong>${esc(row.statement)}</strong><small class="muted">${row.uses} uso(s) em simulados</small><div style="margin-top:10px"><button class="btn secondary" data-edit-author="${row.id}" ${row.uses?'disabled':''}>Editar</button></div></div>`).join(''):'<div class="empty">Nenhuma questão autoral cadastrada ainda.</div>'}</div>`;
  let firstAnswerRender=true;
  const refreshAnswers=()=>{const count=$('author-options').value.split('\n').filter(x=>x.trim()).length;
    const previous=firstAnswerRender?q.answerIndex:Number($('author-answer').value);firstAnswerRender=false;
    $('author-answer').innerHTML=Array.from({length:Math.min(count,10)},(_,i)=>`<option value="${i}">${letters[i]}</option>`).join('');
    $('author-answer').value=String(Number.isInteger(previous)&&previous<count?previous:0);};
  refreshAnswers();$('author-options').oninput=refreshAnswers;
  $('save-author').onclick=()=>{try{const input={subject:$('author-subject').value.trim(),topic:$('author-topic').value.trim(),statement:$('author-statement').value.trim(),
    options:$('author-options').value.split('\n').map(x=>x.trim()).filter(Boolean),answerIndex:Number($('author-answer').value),difficulty:Number($('author-difficulty').value)||null,explanation:$('author-explanation').value.trim(),videoUrl:$('author-video').value.trim()};
    const saved=call('saveAuthorial',editing?.id||0,JSON.stringify(input));
    if(saved.duplicates)throw Error('Questão duplicada no banco.');
    state.authorEditId=null;refreshData();renderAuthorial();alertError({message:'Questão salva como pendente. Confira e aprove o gabarito na aba correspondente.'});
  }catch(error){alertError(error)}};
  if($('cancel-author'))$('cancel-author').onclick=()=>{state.authorEditId=null;renderAuthorial();};
  document.querySelectorAll('[data-edit-author]').forEach(button=>button.onclick=()=>{state.authorEditId=Number(button.dataset.editAuthor);renderAuthorial();});
}
function renderImport() {
  $('bank-panel').innerHTML = `<div class="card"><span class="tag">IMPORTAÇÃO LOCAL</span><h2>Importar questões CSV ou JSON</h2><p>Confira enunciado, alternativas e gabarito antes de aprovar. Novas questões ficam pendentes e não entram nos simulados até sua revisão.</p><button class="btn" id="choose-import">Selecionar arquivo</button><div class="hint">Até 5 MB e 1000 registros. CSV aceita vírgula ou ponto e vírgula.</div><div id="import-status"></div></div><div id="import-preview"></div>`;
  $('choose-import').onclick = async () => { try { const file = call('chooseImportFile'); if (!file.selected) return;
    $('import-status').textContent = `Lendo ${file.name}...`;
    state.importRows = await runAsync('previewImport'); renderImport(); $('import-status').textContent = `${state.importRows.length} registros em ${file.name}`;
  } catch (error) { alertError(error); } };
  const bundled=document.createElement('button');bundled.className='btn secondary';bundled.textContent='Conferir pacote POSCOMP';
  $('choose-import').insertAdjacentElement('afterend',bundled);
  bundled.onclick=async()=>{try{
    bundled.disabled=true;$('import-status').textContent='Preparando pacote POSCOMP...';
    state.importRows=await runAsync('previewPoscomp');renderImport();
    $('import-status').textContent='POSCOMP · Maritaca AI · CC BY 4.0. Confira os gabaritos antes de aprovar.';
  }catch(error){bundled.disabled=false;alertError(error)}};
  for(const number of [1,2]) {
    const button=document.createElement('button');button.className='btn secondary';
    button.textContent='Conferir MMLU '+number;
    $('choose-import').insertAdjacentElement('afterend',button);
    button.onclick=async()=>{try {
      button.disabled=true;$('import-status').textContent='Preparando pacote MMLU...';
      state.importRows=await runAsync('previewMmlu',number);renderImport();
      $('import-status').textContent='MMLU traduzido · MIT. Confira os enunciados e gabaritos antes de aprovar.';
    }catch(error){button.disabled=false;alertError(error);}};
  }
  if (state.importRows.length) renderDraftRows('import-preview',state.importRows,'import');
}
function draftEditor(row,index,kind) {
  const draft = row.draft, errors = row.errors || [];
  return `<details class="card draft-row" data-draft-index="${index}" ${errors.length ? 'open' : ''}><summary><span class="tag">${kind === 'api' ? 'QUEST API' : 'LINHA ' + (row.row || index + 1)}</span> ${esc(draft.statement || 'Enunciado ausente')} <span class="draft-status ${errors.length ? 'invalid' : ''}">${errors.length ? esc(errors.join(' • ')) : 'Estrutura válida • conferir sentido do gabarito'}</span></summary><div class="draft-fields"><div><label>Disciplina</label><input data-field="subject" value="${esc(draft.subject)}"></div><div><label>Assunto</label><input data-field="topic" value="${esc(draft.topic)}"></div><div class="wide"><label>Enunciado</label><textarea data-field="statement">${esc(draft.statement)}</textarea></div><div class="wide"><label>Alternativas (uma por linha)</label><textarea data-field="options">${esc((draft.options || []).join('\n'))}</textarea></div><div><label>Gabarito</label><select data-field="answerIndex">${(draft.options || []).map((_,i) => `<option value="${i}" ${i === draft.answerIndex ? 'selected' : ''}>${letters[i]}</option>`).join('')}</select></div><div><label>Origem</label><input data-field="source" value="${esc(draft.source)}"></div><div class="wide"><label>Referência de origem</label><input data-field="sourceRef" value="${esc(draft.sourceRef)}"></div></div><p class="hint">Selecione a alternativa que realmente responde ao enunciado antes de aprovar esta questão.</p></details>`;
}
let draftPage=0;
function renderDraftRows(target,rows,kind) {
  const pageSize=30;
  draftPage=Math.min(draftPage,Math.max(0,Math.ceil(rows.length/pageSize)-1));
  const start=draftPage*pageSize;
  $(target).innerHTML = `<div class="draft-heading"><h2>${rows.length} questões para conferir</h2><button class="btn" id="save-drafts">Adicionar válidas como pendentes</button></div><div class="stack">${rows.slice(start,start+pageSize).map((row,i) => draftEditor(row,start+i,kind)).join('')}</div>`;
  document.querySelectorAll('[data-draft-index] [data-field]').forEach(input=>{
    input.onchange=()=>{
      const index=Number(input.closest('[data-draft-index]').dataset.draftIndex);
      const name=input.dataset.field;
      rows[index].draft[name]=name==='options'?input.value.split('\n').map(x=>x.trim()).filter(Boolean):
        name==='answerIndex'?Number(input.value):input.value.trim();
    };
  });
  if(rows.length>pageSize) {
    const controls=document.createElement('div');controls.className='row';
    for(const [label,delta] of [['Anterior',-1],['Próxima',1]]) {
      const button=document.createElement('button');button.className='btn secondary';button.textContent=label;
      button.disabled=draftPage+delta<0||(draftPage+delta)*pageSize>=rows.length;
      button.onclick=()=>{draftPage+=delta;renderDraftRows(target,rows,kind);};controls.append(button);
    }
    $(target).prepend(controls);
  }
  document.querySelectorAll('[data-draft-index] textarea[data-field="options"]').forEach(input => input.oninput = () => {
    const container=input.closest('[data-draft-index]'), select=container.querySelector('[data-field="answerIndex"]');
    const old=Number(select.value), length=input.value.split('\n').filter(x=>x.trim()).length;
    select.innerHTML=Array.from({length},(_,i)=>`<option value="${i}" ${i===old?'selected':''}>${letters[i]||i}</option>`).join('');
  });
  $('save-drafts').onclick = async () => { try {
    const drafts = rows.map((row,i) => { const root=document.querySelector(`[data-draft-index="${i}"]`), fields={...row.draft};
      if(!root)return fields;
      root.querySelectorAll('[data-field]').forEach(input => { const name=input.dataset.field;
        fields[name] = name === 'options' ? input.value.split('\n').map(x=>x.trim()).filter(Boolean) : name === 'answerIndex' ? Number(input.value) : input.value.trim(); });
      return fields; });
    $('save-drafts').disabled=true;
    const result=await runAsync('saveImport',JSON.stringify(drafts));
    refreshData(); alertError({message:`${result.inserted} adicionadas para revisão; ${result.duplicates} duplicatas; ${result.invalid} inválidas. Abra “Conferir gabaritos” para aprovar.`});
    state.importRows=[];state.apiRows=[];renderBank();
  } catch (error) { $('save-drafts').disabled=false; alertError(error); } };
}
let pendingVisible = 30;
const reviewedPending = new Set();
function renderPending() {
  try { const rows=call('pendingQuestions');
    $('bank-panel').innerHTML = `<div class="card"><span class="tag">REVISÃO HUMANA</span><h2>Conferir gabaritos</h2><p>Leia a pergunta e todas as alternativas. A indicação da origem é uma referência, não uma validação semântica automática. Corrija o gabarito se necessário antes de liberar a questão.</p></div><div class="stack" style="margin-top:18px">${rows.length ? rows.slice(0,pendingVisible).map(row => `<div class="card pending-card" data-pending="${row.id}"><span class="tag">${esc(row.sourceKind)} • ${esc(row.subject)} / ${esc(row.topic)}</span><h2>${esc(row.statement)}</h2>${row.options.map((option,i)=>`<div class="pending-option ${i===row.answerIndex?'suggested':''}"><strong>${letters[i]}</strong> ${esc(option)}</div>`).join('')}<div class="hint">Origem: ${esc(row.source)} • ${esc(row.sourceRef)}${row.providerAnswer ? ' • gabarito recebido: ' + esc(row.providerAnswer) : ''}</div><div class="row" style="margin-top:15px"><select data-review-answer>${row.options.map((_,i)=>`<option value="${i}" ${i===row.answerIndex?'selected':''}>Resposta correta: ${letters[i]}</option>`).join('')}</select><button class="btn" data-review="approve">Conferi e aprovo</button><button class="btn secondary" data-review="reject">Rejeitar</button></div></div>`).join('') : '<div class="card empty">Nenhuma questão pendente.</div>'}</div>`;
    const controls=document.createElement('div');controls.className='row';
    const approve=document.createElement('button');approve.className='btn';
    const update=()=>{approve.textContent=`Aprovar conferidas (${reviewedPending.size})`;approve.disabled=!reviewedPending.size;};
    update();controls.append(approve);$('bank-panel').prepend(controls);
    document.querySelectorAll('[data-pending]').forEach(card=>{
      const id=Number(card.dataset.pending),label=document.createElement('label'),box=document.createElement('input');
      box.type='checkbox';box.checked=reviewedPending.has(id);label.append(box,' Conferi esta questão');card.append(label);
      box.onchange=()=>{if(box.checked)reviewedPending.add(id);else reviewedPending.delete(id);update();};
    });
    approve.onclick=()=>{try {
      if(!confirm(`Você conferiu o enunciado e o gabarito das ${reviewedPending.size} questões selecionadas?`))return;
      call('approveReviewed',JSON.stringify([...reviewedPending]));reviewedPending.clear();refreshData();renderPending();
    }catch(error){alertError(error);}};
    if(rows.length>pendingVisible) {
      const more=document.createElement('button');more.className='btn secondary';
      more.textContent='Mostrar mais pendentes ('+(rows.length-pendingVisible)+')';
      more.onclick=()=>{pendingVisible+=30;renderPending();};$('bank-panel').append(more);
    }
    document.querySelectorAll('[data-review]').forEach(button => button.onclick = () => { const card=button.closest('[data-pending]');
      try { call('reviewQuestion',Number(card.dataset.pending),Number(card.querySelector('[data-review-answer]').value),button.dataset.review==='approve');
        reviewedPending.delete(Number(card.dataset.pending));refreshData();renderPending(); } catch(error){alertError(error);} });
  } catch(error){alertError(error);}
}
function apiSelect(id,values,selected,emptyLabel) {
  return `<select id="${id}"><option value="">${emptyLabel}</option>${values.map(value => `<option value="${esc(value)}" ${String(value)===String(selected)?'selected':''}>${esc(value)}</option>`).join('')}</select>`;
}
function readApiSelection() {
  for(const [field,id] of [['bank','api-bank'],['subject','api-subject'],['topic','api-topic'],['year','api-year'],['difficulty','api-difficulty'],['limit','api-limit']]) {
    if($(id))state.apiSelection[field]=$(id).value;
  }
  if($('api-matter-query'))state.apiMatterQuery=$('api-matter-query').value;
  if($('api-topic-query'))state.apiTopicQuery=$('api-topic-query').value;
}
const normalizeStudyName=value=>String(value||'').normalize('NFD').replace(/[\u0300-\u036f]/g,'').toLowerCase().replace(/\s+/g,' ').trim();
function officialPlanMatter(subject,topic) {
  const name=normalizeStudyName(subject), detail=normalizeStudyName(topic);
  if(name==='portugues')return 'Língua Portuguesa';
  if(name==='matematica e raciocinio logico')return detail.includes('logica')||detail.includes('raciocinio')?'Raciocínio Lógico':'Matemática';
  if(name==='desenvolvimento de sistemas')return 'Desenvolvimento de Software';
  if(name==='inteligencia artificial e sistemas agentivos')return 'Inteligência Artificial';
  if(name==='redes e sistemas operacionais')return detail.includes('sistemas operacionais')?'Sistemas Operacionais':'Redes de Computadores';
  if(name==='governanca de ti ou legislacao de ti')return detail.includes('governanca')?'Governança de TI':null;
  if(name==='legislacao institucional')return null;
  return subject;
}
function questSubjectsFor(subject) {
  switch(normalizeStudyName(subject)) {
    case 'redes e sistemas operacionais': return ['Redes de Computadores','Sistemas Operacionais'];
    case 'redes': case 'redes de computadores': return ['Redes de Computadores'];
    case 'matematica e raciocinio logico': return ['Matemática','Raciocínio Lógico'];
    case 'portugues': case 'lingua portuguesa': return ['Língua Portuguesa'];
    case 'desenvolvimento de sistemas': case 'engenharia de software': return ['Desenvolvimento de Software'];
    case 'inteligencia artificial e sistemas agentivos': return ['Inteligência Artificial'];
    case 'governanca de ti ou legislacao de ti': return ['Governança de TI','Legislação de TI'];
    default: return [subject];
  }
}
async function prepareMyPlan() {
  try {
    $('api-status').textContent='Preparando filtros do cronograma sem gastar créditos...';
    const currentWeek=call('studyOverview').currentWeek;
    const weekday=new Date().getDay()||7;
    const slots=call('studyWeek',currentWeek).sort((a,b)=>{
      const ar=(a.day-weekday+7)%7,br=(b.day-weekday+7)%7;
      return ar-br||a.slot-b.slot;
    });
    const banks=[];
    const selectedBank='';
    let selectedSlot=null,selectedSubject=null,subjects=[];
    for(const slot of slots){
      if(slot.subject.startsWith('Questões e revisão')||slot.subject.startsWith('Estudo de caso'))continue;
      const requested=officialPlanMatter(slot.subject,slot.topic);
      if(!requested)continue;
      const found=(await runAsync('questFilter','materias',requested,'')).items||[];
      const match=found.find(value=>normalizeStudyName(value)===normalizeStudyName(requested));
      if(match){selectedSlot=slot;selectedSubject=match;subjects=found;break;}
    }
    if(!selectedSlot)throw Error('Nenhuma matéria do cronograma corresponde ao filtro oficial. Ajuste o plano ou escolha manualmente.');
    const topics=(await runAsync('questFilter','assuntos',selectedSlot.topic,selectedSubject)).items||[];
    const selectedTopic=topics.find(value=>normalizeStudyName(value)===normalizeStudyName(selectedSlot.topic))||'';
    state.apiBanks=banks;state.apiSubjects=subjects;state.apiTopics=topics;
    state.apiSelection={bank:selectedBank,subject:selectedSubject,topic:selectedTopic,year:'',difficulty:'',limit:5};
    renderQuest();
    const quote=await runAsync('questQuote',5);
    const topicNotice=selectedTopic?'':` O assunto "${selectedSlot.topic}" não tem filtro exato; a busca usará toda a matéria.`;
    $('api-status').textContent=`Plano: ${selectedSubject}${selectedTopic?' / '+selectedTopic:''}.${topicNotice} Até ${quote.count} questões, no máximo ${quote.maximumCost} créditos.`;
    if(confirm(`Buscar ${quote.count} questões de ${selectedSubject}?${topicNotice} Custo máximo estimado: ${quote.maximumCost} créditos. O conteúdo será temporário e não será gravado no banco local.`))
      await searchApi(false);
  }catch(error){alertError(error)}
}
function renderQuest() {
  const hasKey=call('hasQuestKey');
  if(!hasKey) {
    $('bank-panel').innerHTML='<div class="card"><span class="tag">QUEST API V2</span><h2>Configure sua API Key</h2><p>Crie sua conta no site da Quest API e gere sua própria chave no painel. O Windows protege a chave para seu usuário.</p><div class="row"><button class="btn" id="api-set-key">Configurar chave</button><button class="btn secondary" id="api-create-key">Criar minha chave no site ↗</button></div></div>';
    $('api-create-key').onclick=()=>{try{call('openQuestWebsite')}catch(error){alertError(error)}};
    $('api-set-key').onclick=async()=>{try{await runAsync('configureQuestKey');renderQuest()}catch(error){alertError(error)}};
    return;
  }
  const f=state.apiSelection, years=state.apiCommon?.anos||[], difficulties=state.apiCommon?.dificuldades||[];
  const quota=state.apiQuota;
  $('bank-panel').innerHTML=`<div class="card"><div class="row" style="justify-content:space-between"><div><span class="tag">QUEST API V2</span><h2>Buscar questões reais</h2></div><button class="btn secondary" id="load-api-filters">${state.apiCommon?'Atualizar filtros':'Carregar filtros oficiais'}</button></div><p>Os filtros são gratuitos. A busca com gabarito consome créditos. O conteúdo da API fica temporário conforme os termos do fornecedor.</p><button class="btn" id="my-plan-api">Preparar questões do meu plano →</button><p class="hint">Escolhe matéria e assunto do cronograma automaticamente e mostra o custo antes da busca.</p><div class="api-quota">${quota ? (quota.unlimited ? 'Plano sem limite de créditos' : `Créditos restantes: ${quota.remaining} • usados: ${quota.used}`) : 'Cota ainda não consultada'} <button class="btn secondary" id="check-quota">Consultar cota</button></div><div class="form-grid" style="margin-top:20px"><div><label>Banca</label>${apiSelect('api-bank',state.apiBanks,f.bank,'Todas as bancas')}</div><div><label>Matéria oficial</label><div class="row"><input id="api-matter-query" placeholder="Buscar matéria" value="${esc(state.apiMatterQuery||'')}"><button class="btn secondary" id="find-matter">Buscar</button></div>${apiSelect('api-subject',state.apiSubjects,f.subject,'Todas as matérias')}</div><div><label>Assunto oficial</label><div class="row"><input id="api-topic-query" placeholder="Buscar assunto" value="${esc(state.apiTopicQuery||'')}"><button class="btn secondary" id="find-topic">Buscar</button></div>${apiSelect('api-topic',state.apiTopics,f.topic,'Todos os assuntos')}</div><div><label>Ano</label>${apiSelect('api-year',years,f.year,'Todos os anos')}</div><div><label>Dificuldade</label>${apiSelect('api-difficulty',difficulties,f.difficulty,'Todas')}</div><div><label>Por página</label><select id="api-limit">${[5,10,20].map(n=>`<option ${String(n)===String(f.limit)?'selected':''}>${n}</option>`).join('')}</select></div></div><div class="row" style="margin-top:20px"><button class="btn" id="search-api" ${f.bank||f.subject?'':'disabled'}>Buscar questões com gabarito</button><span class="hint">A cota e o preço atual são consultados antes da busca.</span></div><div id="api-status" class="hint"></div></div><div id="api-preview"></div>`;
  $('my-plan-api').onclick=prepareMyPlan;
  $('load-api-filters').onclick=async()=>{try{readApiSelection();$('api-status').textContent='Carregando filtros gratuitos...';
    state.apiCommon=await runAsync('questCommonFilters');const banks=await runAsync('questFilter','bancas','FCC','');state.apiBanks=banks.items||[];
    if(!state.apiBanks.includes(f.bank))f.bank=state.apiBanks.includes('FCC')?'FCC':'';renderQuest();
  }catch(error){alertError(error)}};
  $('check-quota').onclick=async()=>{try{readApiSelection();$('api-status').textContent='Consultando cota...';state.apiQuota=await runAsync('questQuota');renderQuest()}catch(error){alertError(error)}};
  $('find-matter').onclick=async()=>{try{readApiSelection();$('api-status').textContent='Buscando matérias oficiais...';const data=await runAsync('questFilter','materias',state.apiMatterQuery||'','');state.apiSubjects=data.items||[];f.subject='';f.topic='';state.apiTopics=[];renderQuest()}catch(error){alertError(error)}};
  $('find-topic').onclick=async()=>{try{readApiSelection();if(!f.subject)throw Error('Selecione uma matéria oficial antes de buscar assuntos');$('api-status').textContent='Buscando assuntos oficiais...';const data=await runAsync('questFilter','assuntos',state.apiTopicQuery||'',f.subject);state.apiTopics=data.items||[];f.topic='';renderQuest()}catch(error){alertError(error)}};
  $('api-subject').onchange=()=>{readApiSelection();f.topic='';state.apiTopics=[];renderQuest()};
  $('search-api').onclick=()=>searchApi(false);
  if(state.apiRows.length)renderApiPreview();
  if(state.apiHasMore){const button=document.createElement('button');button.className='btn secondary';button.textContent='Buscar próxima página';button.onclick=()=>searchApi(true);$('api-preview').appendChild(button);}
}
function renderApiPreview() {
  $('api-preview').innerHTML = `<div class="card" style="margin-top:18px"><span class="tag">CONSULTA TEMPORÁRIA</span><h2>Questões recebidas</h2><p>Os termos da Quest API não permitem guardar o conteúdo no banco local. Esta prévia existe apenas enquanto o aplicativo está aberto e não entra nos simulados offline.</p></div><div class="stack" style="margin-top:18px">${state.apiRows.map((row,i) => { const q=row.draft; return `<div class="card"><span class="tag">QUESTÃO ${i+1} • ${esc(q.subject)} / ${esc(q.topic)}</span><h2>${esc(q.statement)}</h2>${q.options.map((option,j)=>`<div class="pending-option ${j===q.answerIndex?'suggested':''}"><strong>${letters[j]}</strong> ${esc(option)}${j===q.answerIndex?' • gabarito informado pela API':''}</div>`).join('')}<p class="hint">Origem: ${esc(q.source)} • ${esc(q.sourceRef)}</p>${row.errors?.length?`<p class="hint">${esc(row.errors.join(' • '))}</p>`:''}</div>`; }).join('')}</div>`;
}
async function searchApi(next) {
  try {readApiSelection();const f=state.apiSelection;
    if(f.bank&&!state.apiBanks.includes(f.bank))throw Error('Selecione uma banca retornada pelos filtros oficiais');
    if(!f.bank&&!f.subject)throw Error('Selecione uma matéria ou banca oficial');
    if(f.subject&&!state.apiSubjects.includes(f.subject))throw Error('Selecione uma matéria retornada pela API');
    if(f.topic&&!state.apiTopics.includes(f.topic))throw Error('Selecione um assunto retornado pela API');
    const searchKey=JSON.stringify([f.bank,f.subject,f.topic,f.year,f.difficulty,f.limit]);
    if(next && state.apiSearchKey!==searchKey)throw Error('Os filtros mudaram. Inicie uma nova busca antes de usar o cursor.');
    if(!next){state.apiCursor=null;state.apiRows=[];state.apiSearchKey=searchKey;}
    const criteria={bank:f.bank,subject:f.subject||null,topic:f.topic||null,year:f.year||null,difficulty:f.difficulty?Number(f.difficulty):null,cursor:next?state.apiCursor:null,limit:Number(f.limit)};
    $('api-status').textContent='Consultando cota e buscando questões...';$('search-api').disabled=true;
    const page=await runAsync('questSearch',JSON.stringify(criteria));
    state.apiRows=state.apiRows.concat(page.items);state.apiCursor=page.nextCursor;state.apiHasMore=page.hasMore;
    if(state.apiQuota&&!state.apiQuota.unlimited)state.apiQuota.remaining=Math.max(0,state.apiQuota.remaining-page.estimatedCredits);
    renderQuest();$('api-status').textContent=`${page.items.length} recebidas nesta página; ${page.skipped.length} ignoradas por formato ou mídia. Custo estimado: ${page.estimatedCredits} créditos.${page.items.length?' Confira os gabaritos antes de adicionar.':' Nenhum resultado elegível.'}`;
  }catch(error){if($('search-api'))$('search-api').disabled=false;alertError(error)}
}
function openPersonalPlan() {
  const existing=call('personalPlan'), now=new Date(), monday=new Date(now.getFullYear(),now.getMonth(),now.getDate()-((now.getDay()+6)%7));
  const iso=d=>[d.getFullYear(),String(d.getMonth()+1).padStart(2,'0'),String(d.getDate()).padStart(2,'0')].join('-');
  const plan=existing.name?existing:{name:'',start:iso(monday),weeks:8,minutes:60,days:[1,2,3,4,5],topics:[]};
  const dialog=document.createElement('div');dialog.className='card';dialog.setAttribute('role','dialog');dialog.setAttribute('aria-modal','true');
  dialog.style.cssText='position:fixed;top:8%;left:50%;transform:translateX(-50%);z-index:1000;width: min(620px,92vw);max-height:85vh;overflow:auto;color:inherit;background:var(--panel,#17273c);box-shadow:0 12px 70px #0009';
  dialog.innerHTML=`<form id="personal-form"><h2>Seu plano de estudos</h2><label>Nome do plano<input id="plan-name" required maxlength="120" value="${esc(plan.name)}" placeholder="Ex. Concurso de TI"></label><label>Segunda-feira inicial<input id="plan-start" type="date" required value="${esc(plan.start)}"></label><label>Semanas<input id="plan-weeks" type="number" min="1" max="52" required value="${plan.weeks}"></label><label>Minutos por dia de estudo<input id="plan-minutes" type="number" min="15" max="480" required value="${plan.minutes}"></label><p>Quando estudar</p><div class="row">${['Seg','Ter','Qua','Qui','Sex','Sáb','Dom'].map((d,i)=>`<label><input type="checkbox" name="day" value="${i+1}" ${plan.days.includes(i+1)?'checked':''}> ${d}</label>`).join('')}</div><h3>Matérias e assuntos</h3><details><summary>Colar lista</summary><textarea id="plan-paste" placeholder="Redes: TCP/IP"></textarea><button type="button" id="import-topics">Adicionar lista</button></details><div class="row"><input id="catalog-query" placeholder="Buscar matéria na Quest API"><button type="button" id="catalog-search">Buscar</button></div><select id="catalog-results" aria-label="Matérias oficiais"><option value="">Escolher matéria</option></select><p id="catalog-status" class="hint">Também pode digitar uma matéria manualmente.</p><label>Matéria<input id="plan-subject" maxlength="120"></label><label>Assunto<input id="plan-topic" maxlength="180"></label><button type="button" id="add-topic">Adicionar assunto</button><div id="plan-topics"></div><p id="plan-error" role="alert"></p><div class="row"><button type="button" id="cancel-plan">Cancelar</button><button class="btn" type="submit">Salvar plano</button></div></form>`;
  document.body.append(dialog); const topics=plan.topics.map(t=>({...t}));
  const draw=()=>{dialog.querySelector('#plan-topics').innerHTML=topics.map((t,i)=>`<p>${esc(t.subject)} · ${esc(t.topic)} <button type="button" data-remove="${i}">Remover</button></p>`).join('');dialog.querySelectorAll('[data-remove]').forEach(b=>b.onclick=()=>{topics.splice(+b.dataset.remove,1);draw()})};
  const el=id=>dialog.querySelector('#'+id);draw();
  el('catalog-search').onclick=async()=>{try{el('catalog-status').textContent='Buscando matérias...';const data=await runAsync('questFilter','materias',el('catalog-query').value,'');el('catalog-results').replaceChildren(new Option('Escolher matéria',''),...(data.items||[]).map(x=>new Option(x,x)));el('catalog-status').textContent='Resultados oficiais. Refine a busca para encontrar outras matérias.'}catch(e){el('catalog-status').textContent=e.message||String(e)}};
  el('catalog-results').onchange=()=>{if(el('catalog-results').value)el('plan-subject').value=el('catalog-results').value};
  el('import-topics').onclick=()=>{const rows=el('plan-paste').value.split(/\r?\n/).map(x=>x.trim()).filter(Boolean).map(x=>x.replace(/^[-•]\s*/,'').split(/\s*[:|]\s*|\s+·\s+/));
    if(rows.some(r=>r.length<2||!r[0]||!r.slice(1).join(': ')||r[0].length>120||r.slice(1).join(': ').length>180)||topics.length+rows.length>100){el('plan-error').textContent='Use Matéria: Assunto por linha, até 100 assuntos.';return}
    topics.push(...rows.map(r=>({subject:r[0],topic:r.slice(1).join(': ')})));el('plan-paste').value='';el('plan-error').textContent='';draw()};
  el('add-topic').onclick=()=>{const subject=el('plan-subject').value.trim(),topic=el('plan-topic').value.trim();if(!subject||!topic||topics.length>=100){el('plan-error').textContent='Informe matéria e assunto, até 100 assuntos.';return}topics.push({subject,topic});el('plan-topic').value='';el('plan-error').textContent='';draw()};
  el('cancel-plan').onclick=()=>{dialog.remove()};
  el('personal-form').onsubmit=e=>{e.preventDefault();try{call('savePersonalPlan',JSON.stringify({name:el('plan-name').value,start:el('plan-start').value,weeks:+el('plan-weeks').value,minutes:+el('plan-minutes').value,days:[...dialog.querySelectorAll('[name=day]:checked')].map(x=>+x.value),topics}));state.studyWeek=null;dialog.remove();render()}catch(err){el('plan-error').textContent=err.message}};
  el('plan-name').focus();
}
function renderSchedule() {
  const plan=call('personalPlan');
  if(!plan.name&&!plan.legacy){$('content').innerHTML='<div class="card"><h2>Monte seu cronograma</h2><p>Escolha matérias, dias e tempo de estudo.</p><button class="btn" id="edit-personal-plan">Colocar seu plano</button></div>';$('edit-personal-plan').onclick=openPersonalPlan;return}
  const overview=call('studyOverview');
  if(state.studyWeek===null)state.studyWeek=overview.currentWeek;
  const preview=call('weekPreview',state.studyWeek);
  const week=overview.weeks[state.studyWeek];
  const pct=Math.min(100,Math.round(overview.doneMinutes/Math.max(1,overview.plannedMinutes)*100));
  $('content').innerHTML=`<div class="grid"><div class="card span2"><span class="tag">${overview.weeks.length} SEMANAS</span><h2>${esc(plan.name||'Plano anterior')}</h2><p>Registre o tempo estudado em cada bloco.</p><button class="btn secondary" id="edit-personal-plan">Editar plano</button><div class="progress"><div style="width:${pct}%"></div></div><div class="hint">${Math.floor(overview.doneMinutes/60)}h ${overview.doneMinutes%60}min registradas de ${Math.floor(overview.plannedMinutes/60)}h planejadas</div></div><div class="card"><span class="tag">SEMANA SELECIONADA</span><div class="stat-number">${state.studyWeek+1}/${overview.weeks.length}</div><div class="muted">${dateOnly(week.start)} a ${dateOnly(week.end)}</div></div></div>
  <div class="week-strip">${overview.weeks.map(w=>`<button class="week-tab ${w.index===state.studyWeek?'active':''}" data-week="${w.index}"><strong>${w.index+1}</strong><small>${dateOnly(w.start)}</small></button>`).join('')}</div>
  <div class="grid"><div class="card span2"><span class="tag">PLANO DA SEMANA</span><h2>Assuntos e tempo de estudo</h2><div class="study-days">${[1,2,3,4,5,6,7].filter(day=>preview.slots.some(s=>s.day===day)).map(day=>{const slots=preview.slots.filter(s=>s.day===day);return `<section class="study-day"><h3>${esc(slots[0].dayName)} • ${dateOnly(slots[0].date)}</h3>${slots.map(s=>`<div class="study-slot" data-slot="${s.id}"><div><label>Disciplina</label><input data-study-subject ${plan.name?'readonly':''} value="${esc(s.subject)}"></div><div><label>Assunto da semana</label><input data-study-topic ${plan.name?'readonly':''} value="${esc(s.topic)}"></div><div><label>Minutos estudados</label><input data-study-minutes type="number" min="0" max="480" value="${s.completedMinutes}"></div><button class="btn secondary" data-save-slot="${s.id}">Salvar</button><small class="muted">${s.available} questão(ões) neste assunto</small></div>`).join('')}</section>`}).join('')}</div></div>
  <div class="card"><span class="tag">SIMULADO DA SEMANA</span><h2>${preview.available} questões relacionadas</h2><p>Seleção pelo assunto exato do calendário, junto da disciplina. ${preview.withoutQuestions} blocos ainda não têm questões locais correspondentes.</p><p>${preview.new} questões inéditas neste conjunto.</p><button class="btn" id="week-exam" ${preview.available?'':'disabled'}>Configurar simulado →</button><div class="hint">Se faltar questão, edite o assunto ou use uma quantidade menor.</div></div></div>`;
  $('edit-personal-plan').onclick=openPersonalPlan;
  if(!plan.legacy && plan.name && call('hasLegacyPlan')) {
    const back=document.createElement('button');back.className='btn secondary';back.textContent='Consultar plano anterior';
    back.onclick=()=>{try{call('setPlanMode','legacy');state.studyWeek=null;render()}catch(error){alertError(error)}};
    $('edit-personal-plan').after(back);
  } else if(plan.legacy && call('hasPersonalPlan')) {
    const back=document.createElement('button');back.className='btn secondary';back.textContent='Voltar ao plano pessoal';
    back.onclick=()=>{try{call('setPlanMode','personal');state.studyWeek=null;render()}catch(error){alertError(error)}};
    // Only show when a personal plan has previously been saved.
    $('edit-personal-plan').after(back);
  }
  document.querySelectorAll('[data-week]').forEach(button=>button.onclick=()=>{state.studyWeek=Number(button.dataset.week);renderSchedule();});
  document.querySelectorAll('[data-save-slot]').forEach(button=>button.onclick=()=>{try{const root=button.closest('[data-slot]');
    call('saveStudySlot',Number(button.dataset.saveSlot),root.querySelector('[data-study-subject]').value,
      root.querySelector('[data-study-topic]').value,Number(root.querySelector('[data-study-minutes]').value));renderSchedule();
  }catch(error){alertError(error)}});
  $('week-exam').onclick=()=>{state.setupMode='weekly';state.setupWeek=state.studyWeek;show('simulados');};
}
function renderReview() {
  const data=call('reviewSummary');
  $('content').innerHTML=`<div class="grid"><div class="card hero span2"><span class="tag">REVISÃO ESPAÇADA</span><h2>Retome os assuntos que precisam de atenção</h2><p>Erros entram no ciclo após 1 dia; questões marcadas ficam disponíveis ao terminar o simulado. Você pode refazer as pendentes antes do prazo.</p><button class="btn" id="review-start" ${data.active?'':'disabled'}>Montar simulado de revisão →</button></div><div class="card"><span class="tag">REVISÕES PENDENTES</span><div class="stat-number">${data.active}</div><div class="muted">${data.dueCount} para hoje • ${data.mastered} concluídas</div></div></div>
  <div class="grid" style="margin-top:18px"><div class="card span2"><h2>Todas as revisões pendentes</h2>${data.all.length?data.all.map(q=>`<div class="review-row"><span class="tag">${esc(q.subject)} / ${esc(q.topic)} • ciclo ${q.stage} dia(s)</span><strong>${esc(q.statement)}</strong><small class="muted">${new Date(q.dueAt)>new Date()?'Agendada para':'Disponível desde'} ${localDate(q.dueAt)}</small><div class="row"><button class="btn secondary" data-review-detail="${q.id}">Ver explicação</button><button class="btn secondary" data-video-search="${q.id}" data-subject="${esc(q.subject)}" data-topic="${esc(q.topic)}">Buscar aulas ↗</button></div><div id="review-detail-${q.id}"></div></div>`).join(''):'<p class="muted">Nenhuma revisão local pendente. Consulte as sessões Quest acima, se houver.</p>'}</div><div class="card"><h2>Assuntos mais difíceis</h2>${data.weakTopics.length?data.weakTopics.map(t=>`<div class="mini-subject"><span>${esc(t.subject)} / ${esc(t.topic)}</span><strong>${t.wrong}/${t.total}</strong></div>`).join(''):'<p class="muted">Os assuntos aparecerão após corrigir simulados.</p>'}</div></div>`;
  const sessions=call('onlineHistory');
  if(sessions.length){
    const section=document.createElement('div');section.className='card';
    const heading=document.createElement('h2');heading.textContent='Quest API · sessões para revisão';section.append(heading);
    const note=document.createElement('p');note.textContent='Abra uma sessão para consultar erros e marcações. Detalhes exigem assinatura e chave válidas.';section.append(note);
    for(const session of sessions){
      const button=document.createElement('button');button.className='btn secondary';
      button.textContent='Revisar sessão #'+session.id+' · '+session.correct+'/'+session.total+' acertos';
      button.onclick=async()=>{button.disabled=true;try{
        const row=await runAsync('onlineCorrection',String(session.id));
        state.onlineResult=row;state.onlineErrorsOnly=true;show('resultado');
      }catch(e){alertError(e);}finally{button.disabled=false;}};
      section.append(button);
    }
    $('content').prepend(section);
  }
  $('review-start').onclick=()=>{state.setupMode='review';show('simulados');$('count').value='custom';$('custom-count').classList.remove('hidden');
    $('custom-count').value=Math.min(10,data.active);updateAvailability();};
  document.querySelectorAll('[data-review-detail]').forEach(button=>button.onclick=()=>{try{
    const id=Number(button.dataset.reviewDetail),details=call('questionStudyDetails',id),box=$(`review-detail-${id}`);
    box.innerHTML=`<p class="commentary">${details.explanation?esc(details.explanation):'Sem explicação cadastrada. Use a busca por assunto para estudar.'}</p>${details.videoUrl?`<button class="btn secondary" data-video-direct="${id}">Abrir vídeo indicado ↗</button>`:''}`;
    const direct=box.querySelector('[data-video-direct]');if(direct)direct.onclick=()=>{try{call('openStudyVideos','','',details.videoUrl)}catch(error){alertError(error)}};
  }catch(error){alertError(error)}});
}
function tutorPanel() {
  const panel=document.createElement('div');panel.className='card';panel.style.marginTop='18px';
  panel.innerHTML=`<span class="tag">GERAÇÃO OPCIONAL · IA</span><h2>Criar exercícios de treino</h2>
    <div class="form-grid"><div><label>Disciplina</label><input id="tg-subject" list="tg-subjects" placeholder="Ex. Banco de Dados" required><datalist id="tg-subjects">${state.data.subjects.map(v=>`<option value="${esc(v)}">`).join('')}</datalist></div>
    <div><label>Assunto ou subassunto</label><input id="tg-topic"></div>
    <div><label>Estilo</label><select id="tg-style"><option value="conceitual">Conceitual</option><option value="pratica">Aplicação prática</option><option value="caso">Estudo de caso</option></select></div>
    <div><label>Formato</label><select id="tg-format"><option value="discursiva">Discursiva</option><option value="multipla">Múltipla escolha</option><option value="certo_errado">Certo/errado</option></select></div>
    <div><label>Quantidade</label><input id="tg-count" type="number" min="1" max="10" value="3"></div>
    <div><label>Nível</label><select id="tg-level">${[1,2,3,4,5].map(n=>`<option value="${n}">${difficultyNames[n]}</option>`).join('')}</select></div></div>
    <label>Trecho autorizado do edital ou conteúdo (opcional)</label><textarea id="tg-excerpt" maxlength="6000"></textarea>
    <p class="hint" id="tg-summary" role="status"></p><button class="btn" id="tg-go">Gerar com Gemini</button><div id="tg-results" role="status"></div>
    <h3>Banco de treino IA</h3><div id="tg-bank"></div>`;
  $('content').prepend(panel);
  const summary=()=>{$('tg-summary').textContent=`${$('tg-subject').value||'Disciplina obrigatória'} · ${$('tg-topic').value||'Assunto livre'} · ${$('tg-format').value} · ${difficultyNames[Number($('tg-level').value)]} · ${$('tg-count').value} questões · Gemini opcional`;};
  panel.querySelectorAll('input,select').forEach(e=>e.addEventListener('input',summary));summary();
  const rubric=q=>`<details class="rubric-review"><summary>Critérios de treino · ${(q.criteria||[]).reduce((n,c)=>n+Number(c.points||0),0)} pontos</summary><ul>${(q.criteria||[]).map(c=>`<li>${esc(c.name)} <strong>${Number(c.points)} pts</strong></li>`).join('')}</ul></details>`;
  const review=q=>q.format==='discursiva'?rubric(q):`<details><summary>Alternativas e gabarito de treino</summary>${(q.options||[]).map((o,j)=>`<p>${letters[j]} · ${esc(o)} ${j===q.answerIndex?' · correta':''}</p>`).join('')}</details>`;
  const practice=q=>{
    const area=document.createElement('div');area.className='card';area.innerHTML=`<span class="tag">TREINO IA</span><h3>${esc(q.statement)}</h3>`;
    if(q.format==='discursiva') {
      try {const attempt=call('startTutorEssay',q.statement);state.essayId=attempt.id;renderEssays();return;}
      catch(e){const error=document.createElement('p');error.textContent='Não foi possível iniciar: '+e.message;area.append(error);}
    } else {
      (q.options||[]).forEach((o,j)=>{const b=document.createElement('button');b.className='btn secondary';b.textContent=letters[j]+' · '+o;area.append(b);
        b.onclick=()=>{area.querySelectorAll('button').forEach(x=>x.disabled=true);const result=document.createElement('p');result.textContent=(j===q.answerIndex?'Acerto':'Erro')+' · Gabarito de treino: '+letters[q.answerIndex];area.append(result);};});
    }
    $('tg-bank').prepend(area);area.scrollIntoView({behavior:'smooth',block:'nearest'});
  };
  const bank=()=>{const rows=call('tutorItems');$('tg-bank').innerHTML=rows.map((q,i)=>`<details class="card"><summary>${esc(q.subject)} · ${esc(q.topic)} · ${esc(q.format)} · IA</summary><p>${esc(q.statement)}</p><button class="btn" data-tutor-practice="${i}">Iniciar treino</button>${review(q)}</details>`).join('')||'Nenhum exercício salvo.';};
  bank();
  $('tg-bank').onclick=e=>{const b=e.target.closest('[data-tutor-practice]');if(b)practice(call('tutorItems')[Number(b.dataset.tutorPractice)]);};
  $('tg-go').onclick=async()=>{
    const spec={subject:$('tg-subject').value.trim(),topic:$('tg-topic').value.trim(),excerpt:$('tg-excerpt').value.trim(),
      style:$('tg-style').value,format:$('tg-format').value,count:Number($('tg-count').value),level:Number($('tg-level').value)};
    if(!confirm('Enviar esta seleção e o trecho autorizado ao Google?'))return;
    $('tg-go').disabled=true;$('tg-results').textContent='Gerando e validando '+spec.count+' questões…';
    try {const r=await runAsync('tutorGenerate',JSON.stringify(spec));const box=$('tg-results');box.replaceChildren();
      if(r.cancelled)return;
      const summary=document.createElement('p');summary.textContent=`Solicitadas: ${r.requested} · Válidas: ${r.items.length} · Salve após revisar. ${(r.rejected||[]).join(' | ')}`;box.append(summary);
      r.items.forEach(q=>{const card=document.createElement('div');card.className='card';
        const text=document.createElement('p');text.textContent='Gerada por IA · '+q.statement;card.append(text);
        const detail=document.createElement('div');detail.innerHTML=review(q);card.append(detail);
        let saved=false;
        const persist=()=>{if(!saved){call('tutorSave',JSON.stringify(q));saved=true;save.disabled=true;start.disabled=true;discard.disabled=true;bank();status.textContent='Exercício salvo no banco local.';}};
        const save=document.createElement('button');save.className='btn';save.textContent='Salvar no banco';save.onclick=()=>{try{persist();}catch(e){status.textContent='Falha ao salvar: '+e.message;}};
        const start=document.createElement('button');start.className='btn secondary';start.textContent='Salvar e começar treino';start.onclick=()=>{try{persist();practice(q);}catch(e){status.textContent='Falha ao salvar: '+e.message;}};
        const discard=document.createElement('button');discard.className='btn secondary';discard.textContent='Descartar';discard.onclick=()=>card.remove();
        const status=document.createElement('p');status.setAttribute('role','status');card.append(status);
        card.append(save,start,discard);box.append(card);
      });
    }catch(e){$('tg-results').textContent=e.message;}finally{$('tg-go').disabled=false;}
  };
}
function tutorCorrection(attempt) {
  const box=document.createElement('div');box.className='card';box.style.marginTop='18px';
  box.innerHTML=`<span class="tag">CORREÇÃO DIDÁTICA · IA</span><h2>Critérios de treino</h2>
    <p>Informe critérios que somem 100. Use o espelho oficial somente se autorizado e disponível.</p>
    <div id="tc-rubric"></div><button class="btn secondary" id="tc-add">Adicionar critério</button><input type="hidden" id="tc-criteria">
    <label>Espelho fornecido (opcional)</label><textarea id="tc-mirror" maxlength="6000"></textarea>
    <button class="btn" id="tc-go">Corrigir com Gemini</button><button class="btn secondary" id="tc-cancel" hidden>Cancelar correção</button><div id="tc-result" role="status"></div>`;
  $('content').append(box);
  const showFeedback=r=>{const out=$('tc-result');out.replaceChildren();if(!r.feedback){out.textContent='Ainda não avaliada. Configure Gemini e solicite a correção.';return;}
    const title=document.createElement('h3');title.textContent='Nota estimada por IA: '+r.estimated+'/100';out.append(title);
    for(const [k,label] of Object.entries({scores:'Pontos por critério',correct:'Pontos corretos',omissions:'Omissões',errors:'Erros',concepts:'Conceitos',structure:'Clareza e estrutura',model:'Resposta modelo',rewrite:'Sugestão de reescrita'})){
      if(k==='scores'){const h=document.createElement('h4');h.textContent=label;out.append(h);for(const [i,v] of (r.feedback.scores||[]).entries()){const p=document.createElement('p');p.textContent=v.name+' · '+v.points+' / '+(r.criteria?.[i]?.points??'?')+' pts';out.append(p);}continue;}
      const p=document.createElement('p');p.textContent=label+': '+(r.feedback[k]||'');out.append(p);}
  };
  const generated=call('tutorItems').find(q=>q.format==='discursiva'&&q.statement===attempt.statement);
  const previous=call('tutorFeedback',attempt.id);
  $('tc-result').textContent='Ainda não avaliada por IA. Sua resposta está salva.';
  let criteria=previous.criteria || generated?.criteria || [{name:'Domínio técnico',points:40},{name:'Aplicação e argumentação',points:40},{name:'Clareza e estrutura',points:20}];
  const sync=()=>{criteria=[...$('tc-rubric').querySelectorAll('.rubric-row')].map(row=>({name:row.querySelector('input').value,points:Number(row.querySelector('input[type=number]').value)}));$('tc-criteria').value=JSON.stringify(criteria);};
  const draw=()=>{$('tc-rubric').replaceChildren();criteria.forEach(c=>{const row=document.createElement('div');row.className='rubric-row row';
    const name=document.createElement('input');name.value=c.name;name.setAttribute('aria-label','Nome do critério');
    const points=document.createElement('input');points.type='number';points.min=1;points.max=100;points.value=c.points;points.setAttribute('aria-label','Pontos');
    const remove=document.createElement('button');remove.className='btn secondary';remove.textContent='Remover';remove.onclick=()=>{row.remove();sync();};
    row.append(name,points,remove);row.oninput=sync;$('tc-rubric').append(row);});sync();};
  $('tc-add').onclick=()=>{sync();criteria.push({name:'',points:1});draw();};draw();
  if(previous.mirror)$('tc-mirror').value=previous.mirror;
  showFeedback(previous);
  $('tc-go').onclick=async()=>{if(!confirm('Enviar enunciado, resposta e critérios ao Google? Confira a licença e remova dados pessoais.'))return;
    $('tc-go').disabled=true;$('tc-result').textContent='Corrigindo sua resposta… A resposta já está salva.';
    $('tc-cancel').hidden=false;
    $('tc-cancel').onclick=()=>{call('cancelTutorCorrection');$('tc-result').textContent='Correção cancelada. Resposta preservada.';$('tc-cancel').hidden=true;};
    try{const criteria=JSON.stringify(JSON.parse($('tc-criteria').value));
      const r=await runAsync('tutorCorrect',attempt.id,criteria,$('tc-mirror').value);if(!r.cancelled)showFeedback(r);
    }catch(e){$('tc-result').textContent=e.message;}finally{$('tc-go').disabled=false;$('tc-cancel').hidden=true;}};
}
function renderEssays() {
  if(state.essayId){renderEssayEditor();return;}
  const prompts=call('essayPrompts'),attempts=call('essayAttempts');
  const filter=document.createElement('div');filter.className='card';
  filter.innerHTML='<label for="essay-filter">Buscar enunciado ou disciplina</label><input id="essay-filter" type="search" placeholder="Todas as disciplinas">';

  $('content').innerHTML=`<div class="card hero"><span class="tag">ESTUDOS DE CASO</span><h2>Pratique respostas técnicas por escrito</h2><p>Rascunho salvo localmente, prazo persistido e autoavaliação por quatro critérios. Os enunciados são autorais demonstrativos.</p></div><h2 class="section-title">Seus estudos</h2><div class="grid">${attempts.length?attempts.map(a=>`<div class="card"><span class="tag">${a.status==='DRAFT'?'RASCUNHO':'FINALIZADO'} • ${esc(a.subject)}</span><h2>${esc(a.title)}</h2><p>Atualizado em ${localDate(a.updatedAt)}</p><button class="btn secondary" data-open-essay="${a.id}">${a.status==='DRAFT'?'Continuar':'Ver resposta'} →</button></div>`).join(''):'<div class="card span3 empty">Nenhum estudo de caso iniciado.</div>'}</div><h2 class="section-title">Enunciados autorais</h2><div class="grid">${prompts.map(p=>`<div class="card"><span class="tag">${esc(p.subject)}</span><h2>${esc(p.title)}</h2><p>${esc(p.statement)}</p><div class="row"><select data-essay-minutes="${p.id}">${[30,45,60,90].map(n=>`<option ${n===45?'selected':''} value="${n}">${n} minutos</option>`).join('')}</select><button class="btn" data-start-essay="${p.id}">Iniciar →</button></div></div>`).join('')}</div>`;
  document.querySelectorAll('[data-open-essay]').forEach(b=>b.onclick=()=>{state.essayId=Number(b.dataset.openEssay);renderEssays();});
  document.querySelectorAll('[data-start-essay]').forEach(b=>b.onclick=()=>{try{const id=Number(b.dataset.startEssay),minutes=Number(document.querySelector(`[data-essay-minutes="${id}"]`).value);
    state.essayId=call('startEssay',id,minutes).id;renderEssays();}catch(error){alertError(error)}});
  $('content').prepend(filter);
  $('essay-filter').oninput=()=>{const query=$('essay-filter').value.toLocaleLowerCase('pt-BR');
    document.querySelectorAll('[data-start-essay]').forEach(b=>{const card=b.closest('.card');card.hidden=!card.textContent.toLocaleLowerCase('pt-BR').includes(query);});};
  const weights=call('essayRubric');
  $('content').insertAdjacentHTML('beforeend',`<div class="card" style="margin-top:18px"><span class="tag">RUBRICA CONFIGURÁVEL</span><h2>Pesos da autoavaliação</h2><p>Defina a importância de cada critério de 0 a 5. Este ajuste serve apenas para orientar seus estudos.</p><div class="form-grid">${[['technical','Domínio técnico'],['argument','Argumentação'],['organization','Organização'],['clarity','Clareza']].map(([key,label])=>`<div><label>${label}</label><input type="number" min="0" max="5" data-rubric-weight="${key}" value="${weights[key]}"></div>`).join('')}</div><button class="btn secondary" id="save-rubric" style="margin-top:18px">Salvar pesos</button></div>`);
  $('save-rubric').onclick=()=>{try{const weight=key=>Number(document.querySelector(`[data-rubric-weight="${key}"]`).value);
    call('configureEssayRubric',weight('technical'),weight('argument'),weight('organization'),weight('clarity'));
    alertError({message:'Pesos da rubrica salvos.'});}catch(error){alertError(error)}};
  tutorPanel();
}

function flushEssay() {
  if(state.essaySaveTimer){clearTimeout(state.essaySaveTimer);state.essaySaveTimer=null;}
  const field=$('essay-response');if(!state.essayId||!field||field.readOnly)return;
  try{call('saveEssay',state.essayId,field.value);if($('essay-save-status'))$('essay-save-status').textContent='Salvo agora';}
  catch(error){alertError(error);}
}
function renderEssayEditor() {
  const a=call('essayAttempt',state.essayId),finished=a.status==='FINISHED';
  $('content').innerHTML=`<div class="row" style="margin-bottom:18px"><button class="btn secondary" id="essay-back">← Todos os estudos</button><span class="tag">${finished?'FINALIZADO':'RASCUNHO'}</span></div><div class="grid"><div class="card span2"><span class="tag">${esc(a.subject)} • ${esc(a.source)}</span><h2>${esc(a.title)}</h2><p>${esc(a.statement)}</p><label for="essay-response">Sua resposta</label><textarea id="essay-response" class="essay-response" maxlength="50000" ${finished?'readonly':''}>${esc(a.response)}</textarea><div class="row" style="justify-content:space-between"><span class="hint" id="essay-word-count"></span><span class="hint" id="essay-save-status">${finished?'Resposta finalizada':'Salvo em '+localDate(a.updatedAt)}</span></div>${finished?'':`<div class="row" style="margin-top:15px"><button class="btn secondary" id="essay-save">Salvar rascunho</button><button class="btn" id="essay-finish">Finalizar resposta</button></div>`}</div><div class="card"><span class="tag">TEMPO DO ESTUDO</span><div class="timer" id="essay-timer">${finished?'Encerrado':'--:--'}</div><p>Iniciado em ${localDate(a.startedAt)}. O prazo continua ao fechar o app.</p><div class="row"><button class="btn secondary" id="essay-export">Exportar TXT</button><button class="btn secondary" id="essay-export-pdf">Exportar PDF</button></div></div></div>
  ${finished?`<div class="card" style="margin-top:18px"><span class="tag">AUTOAVALIAÇÃO • NÃO É NOTA OFICIAL</span><h2>Rubrica de estudo</h2><div class="form-grid">${[['technical','Domínio técnico'],['argument','Argumentação'],['organization','Organização'],['clarity','Clareza']].map(([key,label])=>`<div><label>${label}</label><select data-rubric="${key}">${[0,1,2,3,4,5].map(n=>`<option value="${n}" ${Number(a[key])===n?'selected':''}>${n}/5</option>`).join('')}</select></div>`).join('')}</div><label for="essay-notes" style="margin-top:18px">Observações</label><textarea id="essay-notes" maxlength="5000">${esc(a.notes)}</textarea><button class="btn" id="essay-assess" style="margin-top:14px">Salvar autoavaliação</button></div>`:''}`;
  if(finished){
    tutorCorrection(a);
    const weights=call('essayRubric'),keys=['technical','argument','organization','clarity'];
    const weighted=keys.reduce((sum,key)=>sum+Number(a[key]??0)*Number(weights[key]),0);
    const maximum=keys.reduce((sum,key)=>sum+5*Number(weights[key]),0);
    const estimate=maximum ? Math.round(weighted/maximum*100) : 0;
    $('content').insertAdjacentHTML('beforeend',`<div class="card" style="margin-top:18px"><span class="tag">TCE-GO • ESTUDO DE CASO</span><h2>Autoavaliação estimada: ${estimate}/100</h2><p>O edital prevê uma questão prática, escala de 0 a 100 e habilitação a partir de 50. A FCC não publicou pesos para estes quatro critérios; os pesos acima são apenas um guia de treino e podem ser alterados.</p></div>`);
  }
  const count=()=>{$('essay-word-count').textContent=`${$('essay-response').value.trim()?$('essay-response').value.trim().split(/\s+/).length:0} palavras`;};count();
  $('essay-back').onclick=()=>{flushEssay();state.essayId=null;if(state.essayClock)clearInterval(state.essayClock);state.essayClock=null;renderEssays();};
  $('essay-export').onclick=()=>{try{const result=call('exportEssay',a.id,'txt');if(result.saved)alertError({message:`Exportado: ${result.name}`});}catch(error){alertError(error)}};
  $('essay-export-pdf').onclick=()=>{try{const result=call('exportEssay',a.id,'pdf');if(result.saved)alertError({message:`Exportado: ${result.name}`});}catch(error){alertError(error)}};
  if(finished){$('essay-assess').onclick=()=>{try{const score=key=>Number(document.querySelector(`[data-rubric="${key}"]`).value);
    call('assessEssay',a.id,score('technical'),score('argument'),score('organization'),score('clarity'),$('essay-notes').value);renderEssayEditor();alertError({message:'Autoavaliação salva.'});
  }catch(error){alertError(error)}};return;}
  $('essay-response').oninput=()=>{count();$('essay-save-status').textContent='Alterações pendentes';
    if(state.essaySaveTimer)clearTimeout(state.essaySaveTimer);state.essaySaveTimer=setTimeout(flushEssay,500);};
  $('essay-response').onblur=flushEssay;
  $('essay-save').onclick=flushEssay;
  $('essay-finish').onclick=()=>{if(!confirm('Finalizar a resposta? Depois disso ela não poderá ser editada.'))return;
    try{if(state.essaySaveTimer)clearTimeout(state.essaySaveTimer);call('finishEssay',a.id,$('essay-response').value);
      if(state.essayClock)clearInterval(state.essayClock);state.essayClock=null;renderEssayEditor();
      if(call('hasGemini')) $('tc-go').click();
      $('tc-result').scrollIntoView({behavior:'smooth',block:'nearest'});}catch(error){alertError(error)}};
  if(state.essayClock)clearInterval(state.essayClock);
  state.essayMonoStart=performance.now();state.essayMonoRemaining=Math.max(0,(Date.parse(a.deadline)-Date.now())/1000);
  const tickEssay=()=>{const wall=(Date.parse(a.deadline)-Date.now())/1000;
    const mono=state.essayMonoRemaining-(performance.now()-state.essayMonoStart)/1000;
    const left=Math.max(0,Math.ceil(Math.min(wall,mono)));
    if($('essay-timer'))$('essay-timer').textContent=`${String(Math.floor(left/60)).padStart(2,'0')}:${String(left%60).padStart(2,'0')}`;
    if(left===0){clearInterval(state.essayClock);state.essayClock=null;try{call('finishEssay',a.id,$('essay-response').value);renderEssays();}
      catch(error){alertError(error)}}};
  state.essayClock=setInterval(tickEssay,500);tickEssay();
}
function config() { const key = call('hasQuestKey');
  return `<div class="grid"><div class="card span2"><span class="tag">APARÊNCIA</span><h2>Tema</h2><p>Use o botão ☾ no canto superior direito para alternar entre modo escuro e claro.</p></div><div class="card"><span class="tag">QUEST API</span><h2>${key ? 'Chave configurada' : 'Chave não configurada'}</h2><p>A chave é protegida para o usuário atual do Windows.</p><div class="row"><button class="btn" id="configure-key">${key ? 'Trocar chave' : 'Configurar chave'}</button>${key ? '<button class="btn secondary" id="remove-key">Remover</button>' : ''}</div></div><div class="card span2"><span class="tag">PONTUAÇÃO DE TREINO</span><h2>Pesos TCE-GO</h2><p>Conhecimentos gerais: peso 1. Conhecimentos específicos: peso 2. A pontuação ponderada é uma estimativa de treino, não uma nota oficial.</p></div><div class="card"><span class="tag">ARMAZENAMENTO</span><h2>Dados locais</h2><p>Questões, simulados, respostas e resultados são gravados em SQLite na pasta de dados do usuário Windows.</p><button class="btn secondary" id="backup-studies">Exportar backup dos estudos</button><p class="hint">A chave da Quest API é removida da cópia.</p><button class="btn secondary" id="restore-studies">Restaurar backup</button><button class="btn secondary" id="recover-studies">Recuperar última cópia anterior</button></div></div>`; }
function wire() {
  if ($('content') && state.page === 'config') {
    const integration=call('integrationStatus');
    $('content').insertAdjacentHTML('afterbegin',`<div class="card"><span class="tag">CONFIGURAÇÕES</span><h2>Integrações / APIs</h2>
      <p>Use suas próprias chaves. O treino offline funciona sem elas.</p>
      <div class="grid"><div class="card"><h3>Quest API</h3><p>${integration.quest?'Configurada':'Sem chave'}</p>
      <p>Crie sua conta no site oficial, copie a chave do painel e cole em Configurar. A consulta de cota não busca questões.</p>
      <button class="btn secondary" id="site-quest">Site oficial</button><button class="btn" id="int-quest">Configurar / testar</button>
      ${integration.quest?'<button class="btn secondary" id="int-remove-quest">Remover</button>':''}</div>
      <div class="card"><h3>Gemini · IA</h3><p>${integration.gemini?'Configurada':'Sem chave'}</p>
      <p>Crie uma chave no Google AI Studio, copie e cole. O teste consulta o modelo sem enviar questões. Confira custos e privacidade.</p>
      <button class="btn secondary" id="site-gemini">Criar chave</button><button class="btn" id="int-gemini">Configurar / testar</button>
      ${integration.gemini?'<button class="btn secondary" id="int-remove-gemini">Remover</button>':''}
      <button class="btn secondary" id="gemini-terms">Custos e termos</button></div></div></div>`);
    $('site-quest').onclick=()=>call('openIntegrationSite','quest');
    $('site-gemini').onclick=()=>call('openIntegrationSite','gemini');
    $('gemini-terms').onclick=()=>call('openGeminiTerms');
    $('int-quest').onclick=async()=>{try{await runAsync('configureQuestKey');show('config');}catch(e){alertError(e)}};
    $('int-gemini').onclick=async()=>{try{const r=await runAsync('configureGemini');show('config');if(r.tested)notify('Gemini testado.','success');}catch(e){alertError(e)}};
    if($('int-remove-quest'))$('int-remove-quest').onclick=()=>{call('removeQuestKey');show('config')};
    if($('int-remove-gemini'))$('int-remove-gemini').onclick=()=>{if(confirm('Remover chave Gemini?')){call('removeGemini');show('config')}};

    $('content').insertAdjacentHTML('afterbegin', `<div class="card" style="margin-bottom:18px"><span class="tag">GITHUB</span><h2>Atualizações do aplicativo</h2><p>Escolha o canal de atualizações públicas sem token GitHub.</p><label>Canal <select id="update-channel"><option value="beta">Beta</option><option value="stable">Estável</option></select></label><div class="row"><button class="btn" id="check-updates">Verificar atualizações</button><button class="btn secondary" id="latest-release">Baixar atualização</button></div></div>`);
    $('update-channel').value=selectedUpdateChannel();
    $('update-channel').onchange=()=>{call('updateChannel',$('update-channel').value);lastUpdateCheck=0;};
    $('check-updates').onclick = () => checkAppUpdates(true);
    $('content').insertAdjacentHTML('afterbegin', '<div class="card"><span class="tag">SOBRE</span><h2>J.V. Simulados · Windows 0.1.60</h2><p>Desenvolvimento e créditos do projeto · João Vitor Ferreira da Silva</p><p>Uso educacional. Respeite os direitos dos autores e os termos da Quest API. Questões externas seguem suas licenças próprias.</p><p>JavaFX, SQLite, Jackson, jsoup e PDFBox são componentes de terceiros. Consulte os avisos de licença no repositório.</p><div class="row"><button class="btn secondary" id="quest-site">Acessar site da Quest API ↗</button><button class="btn secondary" id="legal-site">Termos e licenças ↗</button></div></div>');
    $('quest-site').onclick = () => { try { call('openQuestWebsite'); } catch(error) { alertError(error); } };
    $('legal-site').onclick = () => { try { call('openLegalPage'); } catch(error) { alertError(error); } };
    $('latest-release').onclick = async () => {
      const b=$('latest-release');b.disabled=true;b.textContent='Baixando…';
      try {const r=await runAsync('downloadAppUpdate',selectedUpdateChannel());b.textContent='Instalar '+r.name;
        b.onclick=()=>{try{call('installAppUpdate');notify('Instalador aberto.','info')}catch(e){alertError(e)}};
        notify('Download verificado por SHA-256.','success');
      } catch(e){alertError(e);b.textContent='Tentar novamente';} finally{b.disabled=false;}
    };
  }
  if($('pick-exam-date'))$('pick-exam-date').onclick=()=>{try{const date=call('pickExamDate');if(date){call('setExamDate',date);render()}}catch(error){alertError(error)}};
  if($('edit-personal-plan'))$('edit-personal-plan').onclick=()=>openPersonalPlan();
  if($('exam-date'))$('exam-date').onchange=()=>{try{
    const value=$('exam-date').value;if(!value)return;
    call('setExamDate',value);render();
  }catch(error){alertError(error)}};
  if($('recover-studies'))$('recover-studies').onclick=()=>{try{
    const result=call('restorePreviousBackup');if(result.restored){refreshData();show('dashboard');}
  }catch(error){alertError(error)}};
  if($('restore-studies'))$('restore-studies').onclick=()=>{try{
    const result=call('restoreStudyBackup');if(result.restored){refreshData();show('dashboard');alertError({message:'Backup restaurado.'});}
  }catch(error){alertError(error)}};
  if($('backup-studies'))$('backup-studies').onclick=()=>{try{
    const result=call('exportStudyBackup');if(result.saved)alertError({message:'Backup salvo: '+result.name});
  }catch(error){alertError(error)}};
  if($('save-daily-goal'))$('save-daily-goal').onclick=()=>{try{call('setDailyGoal',Number($('daily-goal-minutes').value));render();}catch(error){alertError(error)}};
  if($('plan-quest'))$('plan-quest').onclick=()=>{state.bankTab='api';show('banco');prepareMyPlan();};
  document.querySelectorAll('[data-gemini-local]').forEach(button=>button.onclick=async()=>{
    if(!confirm('Enviar esta questão ao Google? Confira a licença. O nível gratuito pode usar o conteúdo para melhorar produtos.'))return;
    const out=button.nextElementSibling;button.disabled=true;out.textContent='Aguardando Gemini…';
    try {const r=await runAsync('geminiReview',JSON.stringify({...JSON.parse(button.dataset.geminiLocal),authorized:true}));
      out.textContent=r.cancelled?'Envio cancelado.':(r.cached?'Explicação de IA salva: ':'Explicação gerada por IA, sujeita a erros: ')+r.text;
    }catch(e){out.textContent=e.message;}finally{button.disabled=false;}
  });
  document.querySelectorAll('[data-video-search]').forEach(button=>button.onclick=()=>{try{call('openStudyVideos','',button.dataset.topic,'')}catch(error){alertError(error)}});
  document.querySelectorAll('[data-go]').forEach(button => button.onclick = () => show(button.dataset.go));
  document.querySelectorAll('[data-result]').forEach(button => button.onclick = () => showResult(Number(button.dataset.result)));
  document.querySelectorAll('[data-export-results]').forEach(button => button.onclick = () => {try{
    const result=call('exportResults',button.dataset.exportResults);if(result.saved)notify(`Relatório exportado: ${result.name}`,'success');
  }catch(error){alertError(error)}});
  if($('configure-key'))$('configure-key').onclick=async()=>{try{await runAsync('configureQuestKey');show('config')}catch(error){alertError(error)}};
  if($('remove-key'))$('remove-key').onclick=()=>{try{call('removeQuestKey');show('config')}catch(error){alertError(error)}};
}

const betaState = {googleEnabled:null,checked:false,resetting:false,signed:false,exam:null,answers:[],topic:'Redes',message:'',history:[]};
function renderBeta() {
  if(!betaState.checked && call('betaConfigured')) {
    betaState.checked=true;
    runAsync('betaGoogleStatus').then(enabled=>{betaState.googleEnabled=enabled;if(state.page==='beta')renderBeta();}).catch(()=>{});
    runAsync('betaRestore').then(signed=>{betaState.signed=signed;if(state.page==='beta')renderBeta();})
      .catch(error=>{betaState.message=error.message;if(state.page==='beta')renderBeta();});
  }
  const root=$('content');
  if(!call('betaConfigured')) {
    root.innerHTML='<div class="card stack"><h2>Conta beta</h2><p>Informe a URL e a chave publicável do projeto Supabase dedicado ao Simulados.</p><form id="beta-config" class="stack"><label>URL HTTPS<input id="beta-url" type="url" required></label><label>Chave publicável<input id="beta-key" type="password" required autocomplete="off"></label><button class="btn">Salvar servidor</button></form><p id="beta-config-message"></p></div>';
    $('beta-config').onsubmit=e=>{e.preventDefault();try{call('betaConfigure',$('beta-url').value,$('beta-key').value);$('beta-key').value='';renderBeta();}catch(error){$('beta-config-message').textContent=error.message;}};
    return;
  }
  const b=betaState;
  root.innerHTML='<div class="card stack"><h2>Beta privada</h2><p>Questões autorais de teste. Seus estudos locais permanecem disponíveis.</p><div id="beta-body"></div><p id="beta-message"></p></div>';
  const body=$('beta-body'), msg=$('beta-message'); msg.textContent=b.message;
  const report=e=>{b.message=e.message;msg.textContent=b.message;};
  if(!b.signed) {
    body.innerHTML='<button class="btn" id="beta-google">Entrar com Google</button><form id="beta-login" class="stack"><label>E-mail convidado<input id="beta-email" type="email" required autocomplete="username"></label><label>Senha<input id="beta-password" type="password" required autocomplete="current-password"></label><button class="btn">Entrar</button><button type="button" class="btn secondary" id="beta-recover">Recuperar senha</button></form>';
    $('beta-google').disabled=b.googleEnabled!==true;
    if(b.googleEnabled===false)msg.textContent='Google ainda não está habilitado no Supabase.';
    $('beta-google').onclick=async()=>{try{await runAsync('betaGoogleLogin');b.signed=true;b.message='';renderBeta();}catch(error){report(error);}};
    $('beta-recover').onclick=async()=>{try{await runAsync('betaRecover',$('beta-email').value);b.signed=true;b.resetting=true;b.message='Informe a nova senha.';renderBeta();}catch(error){report(error);}};
    $('beta-login').onsubmit=async e=>{e.preventDefault();const password=$('beta-password').value;
      try {await runAsync('betaLogin',$('beta-email').value,password);b.signed=true;b.message='';renderBeta();}catch(error){report(error);}
    }; return;
  }
  if(b.resetting) {
    body.innerHTML='<form id="beta-reset"><label>Nova senha<input id="beta-new-password" type="password" minlength="8" required autocomplete="new-password"></label><button class="btn">Salvar senha</button></form>';
    $('beta-reset').onsubmit=async e=>{e.preventDefault();try{await runAsync('betaSetPassword',$('beta-new-password').value);b.resetting=false;b.message='Senha alterada.';renderBeta();}catch(error){report(error);}};
    return;
  }
  const action=(name,id='',answers=[])=>runAsync('betaAction',name,b.topic,2,id,JSON.stringify(answers));
  if(!b.exam) {
    body.innerHTML='<label>Assunto <select id="beta-topic"><option>Redes</option><option>Banco de dados</option></select></label><div class="row"><button class="btn" id="beta-start">Iniciar simulado beta</button><button class="btn secondary" id="beta-history">Histórico</button><button class="btn secondary" id="beta-out">Sair</button></div><div id="beta-list"></div>';
    $('beta-topic').value=b.topic;
    $('beta-topic').onchange=e=>b.topic=e.target.value;
    $('beta-start').onclick=async e=>{e.target.disabled=true;try{b.exam=await action('start');b.answers=Array(b.exam.questions.length).fill(-1);b.message='';renderBeta();}catch(error){report(error);e.target.disabled=false;}};
    $('beta-history').onclick=async()=>{try{const r=await action('history');$('beta-list').textContent=r.sessions.map(s=>s.topic+' · '+(s.score??'em andamento')).join(' | ')||'Sem sessões.';}catch(error){report(error);}};
    $('beta-out').onclick=()=>{call('betaLogout');b.signed=false;b.message='';renderBeta();}; return;
  }
  b.exam.questions.forEach((q,i)=>{
    const block=document.createElement('div'),title=document.createElement('h3');title.textContent=(i+1)+'. '+q.statement;block.append(title);
    q.options.forEach((opt,j)=>{const label=document.createElement('label'),radio=document.createElement('input');
      radio.type='radio';radio.name='beta-'+i;radio.checked=b.answers[i]===j;radio.onchange=()=>b.answers[i]=j;
      label.append(radio,document.createTextNode(' '+opt));block.append(label,document.createElement('br'));});body.append(block);
  });
  const finish=document.createElement('button');finish.className='btn';finish.textContent='Corrigir';body.append(finish);
  finish.onclick=async()=>{finish.disabled=true;try{const r=await action('finish',b.exam.id,b.answers);
    b.message='Acertos: '+r.score+'. '+r.resolution.map(x=>x.explanation).join(' ');b.exam=null;renderBeta();
    }catch(error){report(error);finish.disabled=false;}};
}

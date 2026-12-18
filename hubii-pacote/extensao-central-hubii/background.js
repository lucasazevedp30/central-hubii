// Baixa Hubii: um único escritor por perfil. A fila sobrevive ao fechamento
// do Chrome, mas a autorização da aba só vale na sessão atual do navegador.
const BAIXA = 'baixaHubii', DONA = 'central_aba_baixa';
let filaBaixa = Promise.resolve();
const serializarBaixa = fn => {
  const tarefa = filaBaixa.then(fn);
  filaBaixa = tarefa.catch(() => {}); // um erro não trava as próximas solicitações
  return tarefa;
};
const pendenciasBaixa = u => u.searchParams.get('p') === 'caixa' && u.searchParams.get('s') === 'pendencias';
const emAberto = s => s && s.fase !== 'fim' && s.fase !== 'testefim';
const gravarBaixa = estado => chrome.storage.local.set({ [BAIXA]: estado });
const interromperBaixa = async dona => {
  const s = (await chrome.storage.local.get(BAIXA))[BAIXA];
  if (emAberto(s) && s.execucao === dona.execucao) {
    await gravarBaixa({ ...s, rodando: false, status: 'Aba responsável fechada. Confira o andamento antes de continuar.' });
  }
  await chrome.storage.session.remove(DONA);
};
chrome.tabs.onRemoved.addListener(id => {
  serializarBaixa(async () => {
    const dona = (await chrome.storage.session.get(DONA))[DONA];
    if (dona && dona.aba === id) await interromperBaixa(dona);
  });
});
async function controlarBaixa(m, sender) {
  const aba = sender.tab && sender.tab.id, doc = sender.documentId;
  const u = new URL(sender.url);
  const negar = { bloqueada: true };
  if (!Number.isInteger(aba) || aba < 0 || sender.frameId !== 0 || !doc ||
      (sender.documentLifecycle && sender.documentLifecycle !== 'active') ||
      u.protocol !== 'https:' || !u.hostname.endsWith('.onepet.com.br') || u.hostname === 'onehub.onepet.com.br') return negar;
  const pend = pendenciasBaixa(u);
  let dona = (await chrome.storage.session.get(DONA))[DONA];
  // Uma consulta de produto não precisa receber a fila.
  if (!pend && (!dona || dona.aba !== aba)) return negar;
  const s = (await chrome.storage.local.get(BAIXA))[BAIXA] || null;
  if (!s || !dona || s.execucao !== dona.execucao) dona = null;
  if (dona && dona.aba !== aba && emAberto(s)) {
    // Recupera também se o worker perdeu o evento de fechamento.
    const abertas = await chrome.tabs.query({});
    if (abertas.some(t => t.id === dona.aba)) return negar;
    await interromperBaixa(dona);
    dona = null;
  }
  const mesma = dona && dona.aba === aba && dona.origem === u.origin;
  const titular = mesma && dona.doc === doc && s.execucao === m.execucao;
  if (m.acao === 'salvar') {
    if (!titular || !emAberto(s) || !s.rodando || m.estado.execucao !== s.execucao) return negar;
    await gravarBaixa(m.estado);
    return { ok: true };
  }
  if (!pend && !(mesma && s.rodando && ['pdv', 'verifica'].includes(s.fase))) return negar;
  if (emAberto(s) && dona && !mesma) return negar;
  const anterior = s && (s.execucao || 'legado');
  if (m.acao === 'ler') {
    if (emAberto(s) && !dona) {
      if (s.urlPend && new URL(s.urlPend).origin !== u.origin) return negar;
      return { recuperar: true, execucao: anterior, i: s.i, total: s.fila.length, fase: s.faseParou || s.fase };
    }
    if (mesma && dona.doc !== doc && emAberto(s)) {
      await chrome.storage.session.set({ [DONA]: { ...dona, doc } });
    }
    return { ok: true, estado: s, execucao: anterior };
  }
  // Comparação com a lista vista pelo operador, inclusive em duas telas já abertas.
  if (!pend || m.execucao !== anterior) return negar;
  if (m.acao === 'limpar') {
    if (s && !s.rodando && (!emAberto(s) || titular)) {
      await chrome.storage.local.remove(BAIXA);
      await chrome.storage.session.remove(DONA);
      return { ok: true };
    }
    return negar;
  }
  let estado;
  if (m.acao === 'recuperar' && !dona && emAberto(s) && m.confirmado === true) {
    if (s.urlPend && new URL(s.urlPend).origin !== u.origin) return negar;
    estado = { ...s, rodando: false, status: 'Andamento recuperado. Confira o registro antes de continuar.' };
  } else if (m.acao === 'retomar' && titular && emAberto(s) && !s.rodando) {
    if (m.estado.execucao !== s.execucao || !m.estado.rodando) return negar;
    estado = m.estado;
  } else if (m.acao === 'iniciar' && !emAberto(s) && m.estado.fase === 'busca' && m.estado.rodando) {
    estado = m.estado;
  } else return negar;
  estado.execucao = crypto.randomUUID();
  // Se a gravação falhar entre as duas operações, chaves diferentes exigem
  // recuperação explícita. Uma autorização antiga nunca serve para outra fila.
  await chrome.storage.session.set({ [DONA]: { aba, doc, origem: u.origin, execucao: estado.execucao } });
  await gravarBaixa(estado);
  return { ok: true, estado, execucao: estado.execucao };
}
chrome.runtime.onMessage.addListener((m, sender, responder) => {
  if (!m || m.central !== 'baixa') return;
  serializarBaixa(() => controlarBaixa(m, sender)).then(responder, () => responder({ erro: true }));
  return true;
});

// Fecha a aba da etiqueta aberta pelo Hubii quando a Central está só LENDO o código BR (sem imprimir).
// A Central avisa "ativo" na aba do Hubii; qualquer aba aberta a partir dela é fechada logo depois.
const guardar = ativos => { try { chrome.storage.session.set({ central_fechar_abas: ativos }); } catch (e) {} };
const ler = () => new Promise(r => { try { chrome.storage.session.get('central_fechar_abas', o => r((o && o.central_fechar_abas) || [])); } catch (e) { r([]); } });
chrome.runtime.onMessage.addListener((m, s) => {
  if (!m || m.central !== 'fechar-abas' || !s || !s.tab) return;
  ler().then(a => { const t = s.tab.id; const i = a.indexOf(t); if (m.ativo && i < 0) a.push(t); if (!m.ativo && i >= 0) a.splice(i, 1); guardar(a); });
});
// abas abertas a partir de outra (a etiqueta abre assim): lembra por 2 min para a impressão direta do Linux fechar a certa
const filhas = new Map(); // id da aba nova -> { pai, t }
chrome.tabs.onCreated.addListener(async tab => {
  try {
    if (tab.openerTabId == null) return;
    filhas.set(tab.id, { pai: tab.openerTabId, t: Date.now() });
    for (const [k, v] of filhas) if (Date.now() - v.t > 120000) filhas.delete(k);
    const a = await ler(); if (!a.includes(tab.openerTabId)) return;
    setTimeout(() => { chrome.tabs.remove(tab.id).catch(() => {}); }, 700);
  } catch (e) {}
});

// ---------- Linux (2.28.0): a etiqueta vai direto para a impressora (CUPS) pelo painel, sem ajudante nem Ctrl+P.
// A página do Hubii manda o PDF; aqui ele segue para o painel e, se imprimiu, a aba da etiqueta é fechada.
const fecharFilhaDe = async (pai, desde) => {
  for (let i = 0; i < 20; i++) {
    const ids = [...filhas].filter(([, v]) => v.pai === pai && v.t >= desde - 2000).map(([k]) => k);
    if (ids.length) { for (const k of ids) { filhas.delete(k); try { await chrome.tabs.remove(k); } catch (e) {} } return true; }
    await new Promise(r => setTimeout(r, 250));
  }
  return false;
};
chrome.runtime.onMessage.addListener((m, s, responder) => {
  if (!m || m.central !== 'imprimir-pdf' || !s || !s.tab) return;
  const desde = m.desde || Date.now() - 30000;
  (async () => {
    try {
      const r = await fetch('http://localhost:8765/api/imprimir', { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Central': '1' }, body: JSON.stringify({ tipo: m.tipo, pedido: String(m.pedido), pdf: m.pdf }) });
      const j = await r.json();
      if (j && j.ok) await fecharFilhaDe(s.tab.id, desde);
      responder(j || { ok: false, msg: 'resposta vazia do painel' });
    } catch (e) { responder({ ok: false, msg: 'o painel não respondeu (ele está ligado?)' }); }
  })();
  return true;
});

// ---------- Painel local da Central (http://localhost:8765)
// Junta os números do dia (registro de rotinas, etiquetas impressas, pendências coletadas) e o que as páginas abertas
// informam (painel-ponte.js) e manda ao painel. Se o painel estiver desligado, não faz nada. Nada sai do computador.
const PAINEL = 'http://localhost:8765/api/ext';
const paginas = new Map(); // id da aba -> { t, d }
let ultimoEnvio = 0, enviando = false, cacheDia = { t: 0, v: null };
const fonteId = async () => {
  const o = await chrome.storage.local.get('painel_fonte');
  if (o && o.painel_fonte) return o.painel_fonte;
  const id = 'f' + Math.random().toString(36).slice(2, 10);
  await chrome.storage.local.set({ painel_fonte: id }); return id;
};
const resumoDia = async () => {
  if (cacheDia.v && Date.now() - cacheDia.t < 8000) return cacheDia.v;
  const todo = await chrome.storage.local.get(null);
  const ini = new Date(); ini.setHours(0, 0, 0, 0); const t0 = ini.getTime();
  const hoje = { descritivos: { n: 0, ult: 0 }, etiquetas: { n: 0, ult: 0 } };
  let coleta = null; const evAck = todo.painel_ev_ack || 0; const evNovos = [];
  for (const k in todo) {
    if (!k.startsWith('ev_')) continue;
    const e = todo[k]; if (!e || !e.t) continue;
    if (e.t > evAck) evNovos.push(Object.assign({ _k: k }, e));
    if ((e.k === 'descritivos' || e.k === 'etiquetas') && e.t >= t0) { hoje[e.k].n += e.n || 0; hoje[e.k].ult = Math.max(hoje[e.k].ult, e.t); }
    if (e.k === 'coleta' && (!coleta || e.t > coleta.t)) coleta = { t: e.t, n: e.n || 0, hub: e.hub };
  }
  // etiquetas: o histórico é gravado a cada etiqueta (o registro só no fim da rodada): vale o histórico, sem repetidos
  try {
    const h = todo.espelho_hubii_etiquetas_historico; const lista = h && h.v ? JSON.parse(h.v) : [];
    const dia = new Date().toLocaleDateString('pt-BR');
    const doDia = lista.filter(x => x && x.dia === dia);
    // conta cada pedido uma vez só (pausas, rodadas repetidas ou reimpressões não somam em dobro), como a conferência
    const distintos = new Set(doDia.map(x => String(x.id)));
    if (distintos.size) { hoje.etiquetas.n = distintos.size; hoje.etiquetas.ult = Math.max(hoje.etiquetas.ult, ...doDia.map(x => x.t || 0)); }
  } catch (e) {}
  let pend = null;
  // coletas novas (2.18.1+) trazem quantas são do Hubii; nas antigas, usa a contagem da lista coletada se for da mesma coleta
  if (coleta) pend = { t: coleta.t, lidas: coleta.n, n: coleta.hub != null ? coleta.hub : (todo.painel_pend && todo.painel_pend.n != null && todo.painel_pend.t >= coleta.t - 600000) ? todo.painel_pend.n : null };
  evNovos.sort((a, b) => a.t - b.t);
  cacheDia = { t: Date.now(), v: { hoje, pend, ev: evNovos.slice(0, 300), base: todo.central_base || null } };
  return cacheDia.v;
};
const enviarPainel = async forcar => {
  if (enviando || (!forcar && Date.now() - ultimoEnvio < 3000)) return;
  enviando = true; ultimoEnvio = Date.now();
  try {
    const agora = Date.now();
    for (const [k, v] of paginas) if (agora - v.t > 20000) paginas.delete(k);
    const r0 = await resumoDia();
    const fonte = await fonteId();
    const hist = await histParaEnviar();
    const pd = await pendParaEnviar();
    const souCentral = !!((await chrome.storage.local.get('central_chrome')).central_chrome);
    const corpo = { fonte, souCentral, versao: chrome.runtime.getManifest().version, t: agora, dia: new Date().toLocaleDateString('pt-BR'), hoje: r0.hoje, pend: r0.pend, paginas: [...paginas.values()].map(v => v.d), hist: hist.map(h => JSON.stringify(Object.assign({ fonte }, h))), eventos: (r0.ev || []).map(e => JSON.stringify(e)), base: r0.base };
    if (pd) corpo.pendDados = pd.dados;
    const r = await fetch(PAINEL, { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Central': '1' }, body: JSON.stringify(corpo) });
    if (r.ok) {
      const j = await r.json();
      if (j.histOk && hist.length) await histConfirmar(hist);
      if (j.evOk && r0.ev && r0.ev.length) { await chrome.storage.local.set({ painel_ev_ack: Math.max(...r0.ev.map(e => e.t)) }); cacheDia.t = 0; }
      if (pd && j.pendOk) pendEnviado = pd.sig;
      if (j.sistema) { const sis = { central_sistema: j.sistema, central_imps: j.imps || {} }; const at = await chrome.storage.local.get(['central_sistema', 'central_imps']); if (JSON.stringify(at) !== JSON.stringify(sis)) await chrome.storage.local.set(sis); }
      (j.ordens || []).forEach(o => {
        if (o.acao === 'parar') for (const id of paginas.keys()) chrome.tabs.sendMessage(id, { central: 'painel-parar' }).catch(() => {});
        if (o.acao === 'backup') fazerBackup(o.id, fonte).catch(() => {});
        if (o.acao === 'restaurar') restaurar(o.id, fonte).catch(() => {});
        if (o.acao === 'recarregar') recarregarExtensao().catch(() => {});
        if (o.acao === 'iniciar') abrirRotina(o.modo).catch(() => {});
      });
    }
  } catch (e) { /* painel desligado: tudo bem */ }
  finally { enviando = false; }
};
// Imprimir descritivos/etiquetas pelo painel SEM reiniciar o Chrome (2.27.0): reaproveita a aba do Hubii que já está
// aberta (a ativa, se houver), recarregando-a com ?central=<modo>, que é o mesmo início dos .bat. Sem aba do Hubii, abre uma.
const abrirRotina = async modo => {
  if (!['descritivos', 'etiquetas', 'reimprimir'].includes(modo)) return;
  const url = 'https://hub.hubii.co/pedidos?central=' + modo;
  const agora = Date.now();
  const hub = [...paginas.entries()].filter(([, v]) => v.d && v.d.host === 'hub.hubii.co' && agora - v.t < 20000);
  if (hub.some(([, v]) => v.d.rotina && v.d.rotina.rodando)) return; // já tem rotina rodando: não interrompe
  let alvo = null;
  for (const [id] of hub.sort((a, b) => b[1].t - a[1].t)) {
    try { const t = await chrome.tabs.get(id); if (t && (!alvo || (t.active && !alvo.active))) alvo = t; } catch (e) {}
  }
  if (alvo) {
    await chrome.tabs.update(alvo.id, { url, active: true });
    try { await chrome.windows.update(alvo.windowId, { focused: true }); } catch (e) {}
    return;
  }
  let w = null; try { w = await chrome.windows.getLastFocused(); } catch (e) {}
  if (w && w.id != null) { await chrome.tabs.create({ windowId: w.id, url, active: true }); try { await chrome.windows.update(w.id, { focused: true }); } catch (e) {} }
  else await chrome.windows.create({ url, focused: true });
};
chrome.runtime.onMessage.addListener((m, s) => {
  if (!m || m.central !== 'painel' || !s || !s.tab) return;
  paginas.set(s.tab.id, { t: Date.now(), d: m.d || {} });
  if (m.d && m.d.pend && m.d.pend.n != null) {
    chrome.storage.local.get('painel_pend').then(o => {
      const a = o && o.painel_pend;
      if (!a || a.n !== m.d.pend.n) { chrome.storage.local.set({ painel_pend: { n: m.d.pend.n, t: Date.now() } }); cacheDia.t = 0; }
    }).catch(() => {});
  }
  enviarPainel(false);
});
chrome.tabs.onRemoved.addListener(id => paginas.delete(id));

// histórico por pedido: manda ao painel os registros "h_<pedido>" que mudaram desde o último envio confirmado
const histSujos = new Set(); let histVarrido = false;
chrome.storage.onChanged.addListener((ch, area) => {
  if (area !== 'local') return;
  let novo = false;
  for (const k in ch) if (k.startsWith('h_') && ch[k].newValue) { histSujos.add(k); novo = true; }
  if (novo) setTimeout(() => enviarPainel(true), 1500);
});
const histParaEnviar = async () => {
  if (!histVarrido) { // uma vez por partida do background: confere tudo que ainda não foi confirmado
    histVarrido = true;
    const todo = await chrome.storage.local.get(null); const ack = todo.painel_hist_ack || 0;
    const velhos = [];
    for (const k in todo) if (k.startsWith('h_') && todo[k]) { if ((todo[k].u || 0) > ack) histSujos.add(k); else if (todo[k].u < Date.now() - 60 * 86400000) velhos.push(k); }
    if (velhos.length) await chrome.storage.local.remove(velhos); // já estão no arquivo do painel
  }
  if (!histSujos.size) return [];
  const o = await chrome.storage.local.get([...histSujos]);
  for (const k of [...histSujos]) if (!o[k]) histSujos.delete(k);
  return Object.values(o).filter(Boolean).sort((a, b) => (a.u || 0) - (b.u || 0)).slice(0, 300); // mais antigos primeiro
};
const histConfirmar = async enviados => {
  const o = await chrome.storage.local.get(enviados.map(h => 'h_' + h.id));
  let max = (await chrome.storage.local.get('painel_hist_ack')).painel_hist_ack || 0;
  enviados.forEach(h => { const k = 'h_' + h.id; const atual = o[k]; if (!atual || atual.u === h.u) histSujos.delete(k); max = Math.max(max, h.u || 0); });
  await chrome.storage.local.set({ painel_hist_ack: max });
};
try {
  chrome.alarms.create('central-painel', { periodInMinutes: 0.5 });
  chrome.alarms.onAlarm.addListener(a => { if (a && a.name === 'central-painel') enviarPainel(true); });
} catch (e) {}
enviarPainel(true);

// ---------- pendências verificadas (Painel Hubii e OneHub): o painel mostra o resultado e a ação de cada uma
let pendEnviado = '';
const pendParaEnviar = async () => {
  const o = await chrome.storage.local.get(['central_dados_hub', 'central_dados_oh', 'central_plan_opcoes']);
  if (!o.central_dados_hub && !o.central_dados_oh) return null;
  const sig = (o.central_dados_hub ? o.central_dados_hub.t : 0) + '|' + (o.central_dados_oh ? o.central_dados_oh.t : 0) + '|' + JSON.stringify(o.central_plan_opcoes || {});
  if (sig === pendEnviado) return null;
  return { sig, dados: { hub: o.central_dados_hub || null, oh: o.central_dados_oh || null, opc: o.central_plan_opcoes || {} } };
};
chrome.storage.onChanged.addListener((ch, area) => { if (area === 'local' && (ch.central_dados_hub || ch.central_dados_oh)) setTimeout(() => enviarPainel(true), 2500); });

// ---------- backup e restauração (pedidos pelo painel)
// Backup: manda ao painel tudo o que esta extensão guarda neste Chrome (relatório, memórias, códigos BR, pendências...).
const BASE = 'http://localhost:8765';
const fazerBackup = async (id, fonte) => {
  const todo = await chrome.storage.local.get(null);
  const corpo = JSON.stringify({ id, fonte, versao: chrome.runtime.getManifest().version, t: Date.now(), dados: todo });
  await fetch(BASE + '/api/backup-ext', { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Central': '1' }, body: corpo });
};
// Restauração: grava só o que está FALTANDO neste Chrome (nunca apaga nem troca o que já existe).
// Não restaura o histórico por pedido (ele volta direto para o arquivo do painel) nem a identificação deste Chrome.
const restaurar = async (id, fonte) => {
  const r = await fetch(BASE + '/api/restaurar-dados?id=' + encodeURIComponent(id), { cache: 'no-store' });
  if (!r.ok) return;
  const b = await r.json(); const atual = await chrome.storage.local.get(null);
  const novo = {}; let n = 0;
  Object.values(b.storages || {}).forEach(d => {
    for (const k in (d || {})) {
      if (k.startsWith('h_') || k.startsWith('painel_') || k in atual || k in novo) continue;
      novo[k] = d[k]; n++;
    }
  });
  if (n) await chrome.storage.local.set(novo);
  cacheDia.t = 0;
  await fetch(BASE + '/api/restaurar-ok', { method: 'POST', headers: { 'Content-Type': 'application/json', 'X-Central': '1' }, body: JSON.stringify({ id, fonte, n }) });
};

// ---------- atualização pelo painel: a extensão se recarrega sozinha (sem abrir chrome://extensions)
// e, ao voltar, atualiza as abas do Hubii/OnePet que estavam abertas, para elas usarem a versão nova.
const recarregarExtensao = async () => {
  await chrome.storage.local.set({ painel_recarregar_abas: { t: Date.now(), abas: [...paginas.keys()] } });
  setTimeout(() => chrome.runtime.reload(), 500);
};
(async () => {
  try {
    const o = await chrome.storage.local.get('painel_recarregar_abas'); const r = o && o.painel_recarregar_abas;
    if (!r) return;
    await chrome.storage.local.remove('painel_recarregar_abas');
    if (Date.now() - r.t > 5 * 60000) return;
    setTimeout(() => (r.abas || []).forEach(id => chrome.tabs.reload(id).catch(() => {})), 1500);
  } catch (e) {}
})();


// Conferência: os bipes saem de um documento da extensão, mesmo com o Hubii silenciado.
const AUDIO_URL = 'conferencia-audio.html';
let criandoAudio;
let filaAudio = Promise.resolve();
async function prepararAudio() {
  if (criandoAudio) return criandoAudio;
  criandoAudio = (async () => {
    const url = chrome.runtime.getURL(AUDIO_URL);
    const abertos = chrome.runtime.getContexts
      ? await chrome.runtime.getContexts({ contextTypes: ['OFFSCREEN_DOCUMENT'], documentUrls: [url] })
      : (await clients.matchAll()).filter(c => c.url === url);
    if (!abertos.length) await chrome.offscreen.createDocument({
      url: AUDIO_URL,
      reasons: ['AUDIO_PLAYBACK'],
      justification: 'Reproduzir avisos da conferência independentemente do áudio do Hubii.'
    });
  })();
  try { await criandoAudio; } finally { criandoAudio = null; }
}
async function somConferencia(m) {
  const aviso = { central: 'conferencia-audio-offscreen', tipo: m.tipo, vol: m.vol };
  await prepararAudio();
  try {
    return await chrome.runtime.sendMessage(aviso);
  } catch (e) {
    // O Chrome fecha o documento após 30 segundos sem áudio. Pode ter fechado
    // entre a verificação e o envio; repetir só se não havia receptor.
    if (!String(e.message).includes('Receiving end does not exist')) throw e;
    await prepararAudio();
    return await chrome.runtime.sendMessage(aviso);
  }
}
chrome.runtime.onMessage.addListener((m, sender, responder) => {
  if (!m || m.central !== 'conferencia-audio') return;
  if (!sender.tab || sender.frameId !== 0 || sender.origin !== 'https://hub.hubii.co' ||
      !['ok', 'rep', 'err'].includes(m.tipo) || ![1, 0.55, 0.25].includes(m.vol)) {
    responder({ ok: false }); return;
  }
  const tarefa = filaAudio.then(() => somConferencia(m));
  filaAudio = tarefa.catch(() => {});
  tarefa.then(r => responder(r || { ok: false }), () => responder({ ok: false }));
  return true;
});

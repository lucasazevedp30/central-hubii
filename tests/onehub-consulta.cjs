const assert = require('node:assert/strict');
const vm = require('node:vm');
const fs = require('node:fs');
const path = require('node:path');
const dir = process.argv[2] || path.join(__dirname, '../hubii-pacote/extensao-central-hubii');
const read = f => fs.readFileSync(path.join(dir,f),'utf8');
const tick = () => new Promise(r => setImmediate(r));
const saved = {}, local = {}, listeners = new Set();
class El {
  constructor(tag) { this.tag = tag; this.children=[]; this.style={}; this._text=''; this.value=''; }
  set textContent(t) { this._text=t; this.children=[]; }
  get textContent() { return this._text; }
  appendChild(e) { e.remove(); e.parent=this; this.children.push(e); return e; }
  append(...items) { items.forEach(e=>this.appendChild(e)); }
  remove() { if(this.parent) this.parent.children=this.parent.children.filter(x=>x!==this); this.parent=null; }
  contains(e) { return e===this || this.children.some(x=>x.contains(e)); }
  get isConnected() { return body.contains(this); }
  addEventListener() {}
}
const body=new El('body');
const find=(e,p)=>p(e)?e:e.children.map(x=>find(x,p)).find(Boolean);
const document={body,createElement:t=>new El(t),createTextNode:t=>Object.assign(new El('text'),{textContent:t}),getElementById:id=>find(body,e=>e.id===id)};
let fail=false;
const changed=(key,oldValue,newValue)=>{for(const fn of listeners) fn({[key]:{oldValue,newValue}},'local');};
const chrome={runtime:{},storage:{local:{
 get:(keys,cb)=>cb(Object.fromEntries(keys.map(k=>[k,saved[k]]))),
 set:(obj,cb)=>{ if(fail){chrome.runtime.lastError={message:'simulated failure'};cb();delete chrome.runtime.lastError;return;} for(const [k,v] of Object.entries(obj)){const old=saved[k];saved[k]=v;changed(k,old,v);}cb(); },
 remove:(k,cb)=>{const old=saved[k];delete saved[k];changed(k,old,undefined);cb();}
},onChanged:{addListener:f=>listeners.add(f),removeListener:f=>listeners.delete(f)}}};
const context=vm.createContext({document,chrome,console,Date,TextEncoder,Blob,URL,setTimeout,clearTimeout,localStorage:{getItem:k=>local[k]??null,setItem:(k,v)=>local[k]=v},navigator:{locks:{request:async (_n,_o,f)=>f({})}},window:{addEventListener(){}}});
vm.runInContext(read('planilha.js'),context);
const plan=context.window.__centralPlan;
const key='central_dados_oh';
const hub='Cliente;Código;Status;Total\nPessoa fictícia;123456789;Não localizado;10,00';
saved.central_dados_hub={t:1,csv:hub};
let status='Entregue', count=0, stopAfter=false;
context.mockQuery=async () => {count++; return status;};
let source=read('onehub.js');
// Simula apenas as fronteiras OneHub (busca, interação e manter acordado), não as rotinas de salvar/retomar.
source=source.replace(/function manterAcordado\(\) \{[\s\S]*?\n\}\nconst qs/, 'function manterAcordado() {}\nconst qs')
 .replace(/const campoBusca = \(\) => \{[\s\S]*?\n\};/,'const campoBusca = () => ({});')
 .replace(/async function processar\(p\) \{[\s\S]*?\n\}\nasync function rodar/,'async function processar(p) { guardar(p,{pedido:"1234567", status:await mockQuery(), totalH:p.total}); if (globalThis.stopAfter) parar=true; }\nasync function rodar');
vm.runInContext(source,context);
const btn=t=>find(body,e=>e.tag==='button'&&e.textContent===t);
const input=()=>find(body,e=>e.tag==='textarea');
const run=()=>btn('Iniciar').onclick();
(async()=>{
 await context.window.__centralBM.onehub();
 input().value='123456789\tPessoa fictícia\t10,00\t17/12/2026';
 await run();
 assert.equal(count,1);
 assert.equal(plan.parseCsv(saved[key].csv)[0]['Status (OneHub)'],'Entregue');
 const first=saved[key];
 // Mesma lista completa, segunda consulta: consulta de novo e atualiza o status.
 status='Cancelado'; await run();
 assert.equal(count,2);
 assert.equal(plan.parseCsv(saved[key].csv)[0]['Status (OneHub)'],'Cancelado');
 assert.notEqual(saved[key],first);
 const second=saved[key];
 // Nova lista não mistura os códigos da anterior; interrupção preserva a última concluída.
 input().value='123456780\tA fictícia\t10,00\t17/12/2026\n123456781\tB fictícia\t10,00\t17/12/2026';
 context.stopAfter=true; await run(); assert.equal(count,3);assert.equal(saved[key],second);
 context.stopAfter=false; await run(); assert.equal(count,4);
 assert.deepEqual(Array.from(plan.parseCsv(saved[key].csv),x=>x['Código']),['123456780','123456781']);
 const third=saved[key];
 // Reabrir painel não grava novamente o CSV antigo.
 context.window.__ohPainel.remove(); await context.window.__centralBM.onehub();assert.equal(saved[key],third);
 // Falha de gravação é informada, não declarada como sucesso.
 fail=true; await assert.rejects(plan.salvarAgora('oh','x'.repeat(30)),/simulated failure/);fail=false;
 // A planilha já aberta reflete outra consulta guardada.
 await plan.abrir();
 const novo='Cliente;Código;Pedido (OneHub);Status (OneHub);Total (OneHub)\nPessoa fictícia;123456789;1234567;Entregue;10,00';
 await plan.salvarAgora('oh',novo); await tick();
 assert.ok(find(body,e=>String(e.textContent).startsWith('1 pendência(s), guardado em')));
 assert.ok(find(body,e=>String(e.textContent).includes('Dados atualizados.')));
 const ultima=await plan.ultimaParaBaixa();
 assert.ok(ultima.abas.some(a=>a.nome==='Dar baixa' && a.rows.length>1));
 console.log('OK: duas consultas, troca de lista, pausa/retomada, reabertura, erro de gravação e atualização da planilha.');
})().catch(e=>{console.error(e);process.exitCode=1;});
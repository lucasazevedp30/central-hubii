const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const source = fs.readFileSync(path.join(__dirname, '../hubii-pacote/extensao-central-hubii/conferir.js'), 'utf8');
const K = 'hubii_conferencia';
const A = '1000001', B = '1000002', C = '1000003', D = '1000004';
const saved = { [K]: JSON.stringify({ t0: 1, origem:'teste', lista:[A,B,C,D],
  conf:{[A]:{t:2,m:1},[B]:{t:4,m:0},[C]:{t:3,m:1}}, fora:[], ult:null }),
  hubii_conf_volume:'0' };
class El {
  constructor(tag){this.tagName=tag.toUpperCase();this.children=[];this.style={};this.value='';this._text='';}
  set textContent(t){this._text=t;this.children=[];}
  get textContent(){return this._text;}
  appendChild(e){e.remove();e.parent=this;this.children.push(e);return e;}
  append(...els){els.forEach(e=>this.appendChild(e));}
  remove(){if(this.parent)this.parent.children=this.parent.children.filter(e=>e!==this);this.parent=null;}
  contains(e){return e===this||this.children.some(x=>x.contains(e));}
  focus(){} blur(){} addEventListener(){}
}
const body=new El('body');
const find=(e,p)=>p(e)?e:e.children.map(x=>find(x,p)).find(Boolean);
const doc={body,createElement:t=>new El(t),getElementById:id=>find(body,e=>e.id===id),addEventListener(){},removeEventListener(){}};
let now=100, ids=[A,B,C,D];class FakeDate extends Date{static now(){return now;}}
const context=vm.createContext({document:doc,window:{__centralConfDados:{brs:()=>({}),lerExpedicao:async()=>({ids})}},Date:FakeDate,
 localStorage:{getItem:k=>saved[k]??null,setItem:(k,v)=>saved[k]=v,removeItem:k=>delete saved[k]},
 setTimeout:()=>0,clearTimeout(){},confirm:()=>true});
vm.runInContext(source,context);
const open=()=>context.window.__centralConf.abrir();
const button=t=>find(body,e=>e.tagName==='BUTTON'&&e.textContent===t);
const state=()=>JSON.parse(saved[K]);
const undo=()=>button('Desfazer o último').onclick();
const scan=id=>{find(body,e=>(e.placeholder||'').startsWith('Bipe aqui')).value=id;button('OK').onclick();};
const remaining=()=>Object.keys(state().conf).sort();
(async()=>{
 open();
 // Conferência já existente, inclusive depois de desfazer na versão antiga.
 undo();assert.deepEqual(remaining(),[A,C]);assert.ok(find(body,e=>e.textContent=== 'Desfeito: o pedido #'+B+' voltou para "Faltam".'));
 open();undo();assert.deepEqual(remaining(),[A]);
 undo();assert.deepEqual(remaining(),[]);
 undo();assert.ok(find(body,e=>e.textContent==='Nenhum pedido conferido para desfazer.'));
 // Marcações no mesmo milissegundo devem respeitar a ordem real, não a ordem da lista.
 scan(C);scan(A);scan(B);scan(C); // repetido não entra de novo
 assert.deepEqual(remaining(),[A,B,C]);
 undo();assert.deepEqual(remaining(),[A,C]);
 scan(B); undo();assert.deepEqual(remaining(),[A,C]);
 undo();assert.deepEqual(remaining(),[C]);
 undo();assert.deepEqual(remaining(),[]);
 // Bipe fora da lista, depois marca outro, e inclui aquele ao reler.
 const extra='1000005';scan(extra);scan(D);ids=[A,B,C,D,extra];
 await button('Ler de novo (incluir pedidos novos)').onclick();
 assert.deepEqual(remaining(),[D,extra]);
 undo();assert.deepEqual(remaining(),[extra]);undo();assert.deepEqual(remaining(),[]);
 assert.equal(state().lista.length,5);
 console.log('OK: desfazer sucessivo, retomada, rodadas antigas, empate de horário, repetição e inclusão na releitura.');
})().catch(e=>{console.error(e);process.exitCode=1;});

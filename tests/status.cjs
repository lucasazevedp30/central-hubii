// node tests/status.cjs — simula o filtro sem a opção procurada.
const assert = require('node:assert/strict');
const src = require('node:fs').readFileSync(__dirname + '/../hubii-pacote/extensao-central-hubii/content.js', 'utf8');
const trecho = (a,b) => src.slice(src.indexOf(a),src.indexOf(b,src.indexOf(a)));
const nfe = 'Esperando NFe do Hub', exp = 'Esperando Expedição';
const outros = ['Aguardando Adensamento','Aguardando Etiqueta da Transportadora','Etiqueta Hub Disponível não baixou'];
const nt = s => s.normalize('NFD').replace(/[̀-ͯ]/g,'').toLowerCase();
let pedidos, pagina, semApi;
const ctx = {
  nt, TODOS:false, log(){}, sleep(){}, esperar: fn => fn(), document:{body:{}},
  abaDespacho:()=>({}), abaAtiva:()=>true, todasFolhas:()=>[], botaoFiltros:()=>({click(){}}),
  totalNaTela:()=>400, pagControles:()=>[1,2,3,4], paraPrimeira:()=>{ pagina=0; },
  linhasBrutas:()=>pedidos.slice(pagina*100,pagina*100+100).map(o=>({id:o.order_id,status:nt(o.delivery_status_str)})),
  percorrer:async fn=>{ for (pagina=0;pagina<4;pagina++) fn(); },
  pedirLista({page, delivery_status_str}) {
    if (semApi) throw Error('sem resposta');
    const rows = delivery_status_str ? pedidos.filter(o=>JSON.parse(delivery_status_str)[0]===o.delivery_status_str) : pedidos;
    return {data:rows.slice((page-1)*100,page*100),total:rows.length,total_pages:Math.ceil(rows.length/100)};
  }
};
require('node:vm').runInNewContext(
  trecho('const lerLista =','const pagInfo =') + trecho('const prepararTela =','const primeiroDaLista') +
  trecho('let ignoradasStatus =','const naLista =') + trecho('async function lerApi(','async function acharPedido(') +
  trecho('async function lerPedidosParaEtiquetas()', 'function avisoNaoApareceu') +
  'globalThis.preparar = prepararTela;',ctx);
(async()=>{
  for (const alvo of [nfe,exp]) for (const quantidade of [30,350]) for (semApi of [false,true]) {
    pagina=0;
    const outro = alvo===exp ? nfe : exp;
    pedidos=Array.from({length:400},(_,i)=>({order_id:String(1000000+i),
      delivery_status_str:i<quantidade ? alvo : i<380 ? outro : outros[i%3]}));
    if (quantidade===30) pedidos.reverse();
    ctx.MODO={status:nt(alvo),marcar:nt(alvo)};
    assert.equal(await ctx.preparar(true),true);
    const r=await ctx.lerPedidosDoStatus();
    assert.equal(r.total,quantidade);
    assert.deepEqual([...r.ids],pedidos.filter(o=>o.delivery_status_str===alvo).map(o=>o.order_id));
  }
  for (semApi of [false,true]) for (const inverter of [false,true]) {
    pagina=0;
    pedidos=Array.from({length:400},(_,i)=>({order_id:String(1000000+i),
      delivery_status_str:i<120 ? exp : i<250 ? nfe : i<370 ? 'Etiqueta Disponível Hub não baixou' : outros[i%3]}));
    if(inverter) pedidos.reverse();
    ctx.MODO={status:nt(exp),marcar:nt(exp),doisStatus:true};
    const r=await ctx.lerPedidosDoStatus();
    const alvo=pedidos.filter(o=>[exp,'Etiqueta Disponível Hub não baixou',outros[2]].includes(o.delivery_status_str));
    assert.equal(r.total,250);
    assert.deepEqual([...r.ids],alvo.map(o=>o.order_id));
  }
  console.log('OK: 12 cenários com 400 pedidos, filtros simples e impressão em dois status, com e sem API.');
})().catch(e=>{console.error(e);process.exitCode=1;});

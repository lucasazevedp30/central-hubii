// Executar com node tests/paginacao.cjs. Sem conexão com o Hubii.
const assert = require('node:assert/strict');
const src = require('node:fs').readFileSync(__dirname + '/../hubii-pacote/extensao-central-hubii/content.js', 'utf8');
const ids = Array.from({length:402}, (_,i) => String(1000000+i));
let falha, busca, chamadas, status;
const ctx = {
  linhasBrutas: () => [{}], listaOk: () => true, ignoradasStatus: [], nt: s => s, log() {}, totalNaTela: () => 402,
  varrerPaginas: async () => ids.slice(0,318),
  campoBuscaH: () => true, setBuscaH: (_, id) => { busca = id; },
  limparBusca() {}, esperar: f => f(), sleep() {}, lerLista: () => [{id:busca}],
  pedirLista({order_by, page, delivery_status_str}) {
    chamadas++;
    assert.deepEqual(JSON.parse(delivery_status_str), [status]);
    const lista = falha || order_by === 'next_sla' ? ids.slice(0,318).concat(ids.slice(0,84)) : ids;
    const data = lista.slice((page-1)*100,page*100).map(order_id => ({order_id,delivery_status_str:status}));
    return {data,total:402,total_pages:5};
  }
};
require('node:vm').runInNewContext(src.slice(src.indexOf('async function lerApi('), src.indexOf('async function acharPedido(')), ctx);
(async () => {
  for (status of ['Esperando NFe do Hub','Esperando Expedição']) {
    ctx.MODO = {marcar:status.includes('NFe') ? 'esperando nfe do hub' : 'esperando expedicao'};
    chamadas = 0;
    const r = await ctx.lerPedidosDoStatus();
    assert.deepEqual([...r.ids],ids);
    assert.equal(chamadas,10);
    assert.equal(r.total,402);
  }
  falha = true;
  const r = await ctx.lerPedidosDoStatus();
  assert.equal(r.ids.length,318);
  assert.equal(r.total,402);
  await ctx.completarPelaBusca(r.ids,ids.concat('9999999'),r.total);
  assert.deepEqual(r.ids,ids);
  Object.assign(ctx, {
    ocupado:false, manterAcordado() {}, MODOS:{etiquetas:ctx.MODO},
    estaNoDetalhe:()=>false, prepararTela:()=>true, histLer:()=>[], filaLer:()=>[]
  });
  const inicio = src.indexOf('lerExpedicao: async');
  const ler = require('node:vm').runInNewContext('({' + src.slice(inicio,src.indexOf('\n};',inicio)) + '}).lerExpedicao',ctx);
  await assert.rejects(ler(), /318 pedidos diferentes de 402/);
  assert.equal(ctx.ocupado,false);
  falha = false;
  assert.deepEqual([...(await ler()).ids],ids);
  console.log('OK: 5 páginas, dois filtros, repetição persistente e busca de 84 pedidos.');
})().catch(e => { console.error(e); process.exitCode=1; });

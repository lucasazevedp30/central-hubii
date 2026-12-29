// node tests/etiquetas-status.cjs — relógio, Hubii e impressoras simulados.
const assert = require('node:assert/strict');
const vm = require('node:vm');
const src = require('node:fs').readFileSync(__dirname + '/../hubii-pacote/extensao-central-hubii/content.js','utf8');
const trecho = (a,b) => {
  const i = src.indexOf(a), j = src.indexOf(b,i);
  assert.ok(i >= 0 && j > i, a);
  return src.slice(i,j);
};
const A='1000001', B='1000002', C='1000003', D='1000004', E='1000005', F='1000006';
const exp='Esperando Expedição', disp='Etiqueta Disponível Hub não baixou', outra='Etiqueta Hub Disponivel não baixou';
const status = {[A]:disp, [B]:exp, [C]:outra, [D]:'Aguardando Etiqueta da Transportadora', [E]:'Esperando NFe do Hub', [F]:'Aguardando Adensamento'};
const leitura = [B,D,C,A,E,F];
const marca = [...leitura];
let agora=2000000000, aberto=null, api=true, oculto=false, popup=true, linux=false;
let bloqueio=()=>false, aoEsperar=()=>{}, chamadas=0, mudarNaReabertura=false;
const impresso=[], aberturas=[], salvo={}, logs=[];
const historico=()=>JSON.parse(salvo.hubii_etiquetas_historico || '[]').map(h=>h.id);
const rodada=()=>JSON.parse(salvo.hubii_rodada);
const imprimir={
  textContent:'Imprimir etiqueta', getClientRects:()=>[{}], matches:()=>false,
  closest:()=>null, get disabled(){return bloqueio();},
  click(){assert.ok(aberto && !this.disabled);impresso.push(aberto);if(!linux && popup)oculto=true;}
};
const voltar={closest:()=>null,textContent:'Voltar',click(){aberto=null;}};
const doc={body:{get innerText(){return aberto?'Pedido #'+aberto:'';}},documentElement:{dataset:{}},
  get hidden(){return oculto;},get visibilityState(){return oculto?'hidden':'visible';},
  querySelectorAll:()=>aberto?[voltar,imprimir]:[]};
const filtros={aberto:false,click(){this.aberto=!this.aberto;}};
const cab={textContent:'Status do pedido'};
let filtroAtual=exp;
const opcao={get textContent(){return filtroAtual;},parentElement:{contains:x=>x===cab},click(){filtroAtual='';}};
const ctx={
  Date:class extends Date{static now(){return agora;}}, console, document:doc,
  getComputedStyle:()=>({visibility:'visible',pointerEvents:'auto',opacity:'1'}),
  localStorage:{getItem:k=>salvo[k]??null,setItem:(k,v)=>salvo[k]=v},
  sleep:async ms=>{agora+=ms;oculto=false;aoEsperar();}, log:x=>logs.push(x),
  abaDespacho:()=>({}), abaAtiva:()=>true, botaoFiltros:()=>filtros,
  todasFolhas:()=>filtros.aberto?[cab,opcao]:[],marcado:()=>!!filtroAtual,clicavelPai:x=>x,
  totalNaTela:()=>marca.length,pagControles:()=>[],percorrer:async fn=>fn(),
  campoBuscaH:()=>null,limparBusca(){},deslogadoHubii:()=>false,aguardarLoginHubii:()=>true,
  linhasBrutas:()=>aberto?[]:marca.filter(id=>!filtroAtual||status[id]===filtroAtual).map(id=>({
    id,status:ctx.normalizar(id+' '+status[id]+' Pacote'),el:{click(){
      aberto=id;aberturas.push(id);
      if (mudarNaReabertura && aberturas.length===1) status[id]=exp;
    }}
  })),
  pedirLista(p){
    chamadas++;
    if (!api) throw Error('sem resposta');
    assert.equal(p.delivery_status_str,null);
    const data=leitura.map(order_id=>({order_id,delivery_status_str:status[order_id]}));
    return {data,total:data.length,total_pages:1};
  },
  rodando:false,parar:false,TODOS:false,caixaProgresso(){},prog(){},reg(){},regPed(){},
  lerItensTela:()=>[],fimCaixa:m=>logs.push(m),durTxt:()=>'',etqDireto:()=>linux,lerSis(){},
  esperarPdf:async()=>({peds:[aberto]}),imprimirPdfDireto:async()=>({ok:true}),espelhar(){}
};
vm.runInNewContext(
  trecho('const K_FILA =','/* ---------- utilitários')+
  trecho('const esperar =','// As memórias')+
  trecho('const gravar =','const espelhoPronto =')+
  trecho('const hora =','// o Hubii deslogou')+
  trecho('const idAtual =','// memória pedido ->')+
  trecho('const lerLista =','const pagInfo =')+
  trecho('const prepararTela =','const primeiroDaLista')+
  trecho('let ignoradasStatus =','let paginaDaVez')+
  trecho('async function lerApi(','async function acharPedido(')+
  trecho('async function acharPedido(','const limparBusca =')+
  trecho('const abrirPedido =','/* ---------- interface')+
  trecho('async function lerPedidosParaEtiquetas()', '/* ---------- Ler códigos BR')+
  trecho('async function continuarRodada(', 'async function oferecerRetomada(')+
  'let MODO=IMPRESSAO_ETIQUETAS; globalThis.normalizar=nt;globalThis.preparar=prepararTela;globalThis.ler=lerLista;',ctx);
function reset(){
  aberto=null;oculto=false;linux=false;popup=true;impresso.length=0;aberturas.length=0;
  salvo.hubii_etiquetas_historico='[]';bloqueio=()=>false;aoEsperar=()=>{};mudarNaReabertura=false;
}
(async()=>{
  salvo.hubii_fila_etiquetas=JSON.stringify([C,A,C,D,B].map(id=>({id,t:agora})));
  salvo.hubii_etiquetas_historico=JSON.stringify([{id:Number(B),t:agora}]);
  assert.deepEqual(Array.from(ctx.ler(),p=>p.id),[B]);
  assert.ok(await ctx.preparar(true));assert.equal(filtroAtual,'');assert.ok(!filtros.aberto);
  for(api of [true,false]){
    const r=await ctx.levantarEtiquetas();
    assert.equal(r.totalTela,3);assert.equal(r.tela,3);
    assert.deepEqual(Array.from(r.itens,x=>x.id),[C,A,B]);
    assert.deepEqual(Array.from(r.itens,x=>x.marcado),[true,true,false]);
    assert.equal(r.itens[2].desabilitado,true);
    assert.deepEqual([...r.naoApareceu],[D]);
  }
  assert.equal(chamadas,2);
  api=true;salvo.hubii_fila_etiquetas=JSON.stringify([{id:A,t:agora},{id:C,t:agora-73*3600000}]);
  const fora=await ctx.levantarEtiquetas();
  assert.equal(fora.itens.find(x=>x.id===C).marcado,false);
  assert.ok(fora.itens.find(x=>x.id===B).desabilitado);
  // Sem nenhum pedido em Expedição, em ambas as fontes.
  status[B]=disp;
  for(api of [true,false]) assert.equal((await ctx.levantarEtiquetas()).tela,3);
  status[B]=exp;
  // Liberação após alguns segundos, registro anterior, mesmo pedido duas vezes e troca de status.
  const t0=agora;bloqueio=()=>agora<t0+5000;
  await ctx.executarEtiquetas([A,B,A,C]);assert.deepEqual(impresso,[A,C]);assert.deepEqual(aberturas,[A,C]);
  assert.equal(rodada(),null);status[A]=exp;
  await ctx.executarEtiquetas([A]);assert.deepEqual(impresso,[A,C]);
  reset();status[A]=disp;mudarNaReabertura=true;bloqueio=()=>aberturas.length<2;
  await ctx.executarEtiquetas([A,B]);assert.deepEqual(aberturas,[A,A,B]);assert.deepEqual(impresso,[A,B]);
  // Pedido bloqueado: não imprimir o seguinte, guardar a ordem e retomar sem repetir o primeiro.
  reset();status[A]=disp;bloqueio=()=>aberto===A;
  await ctx.executarEtiquetas([B,A,C]);assert.deepEqual(impresso,[B]);assert.deepEqual(historico(),[B]);
  assert.equal(rodada().meio,null);assert.deepEqual(rodada().feitos,[B]);assert.match(logs.at(-1),/Continuar de onde parou/);
  bloqueio=()=>false;status[A]=exp;
  await ctx.continuarRodada(rodada(),false);assert.deepEqual(impresso,[B,A,C]);assert.equal(rodada(),null);
  reset();linux=true;await ctx.executarEtiquetas([C,B]);assert.deepEqual(impresso,[C,B]);assert.deepEqual(historico(),[C,B]);
  reset();popup=false;await ctx.executarEtiquetas([A,B]);assert.deepEqual(impresso,[A]);assert.deepEqual(historico(),[]);
  assert.equal(rodada().meio,A);
  reset();aberto=C;
  for(const prop of ['closest','matches','getClientRects']){
    const old=imprimir[prop];imprimir[prop]=()=>prop==='getClientRects'?[]:true;
    assert.ok(!ctx.botaoEtiquetaLiberado(C));imprimir[prop]=old;
  }
  assert.ok(!ctx.botaoEtiquetaLiberado(A));assert.ok(ctx.botaoEtiquetaLiberado(C));
  reset();bloqueio=()=>true;aoEsperar=()=>{if(aberto)ctx.parar=true;};
  await ctx.executarEtiquetas([C]);assert.deepEqual(impresso,[]);
  reset();let mudou=false;aoEsperar=()=>{if(aberto===A&&!mudou){mudou=true;salvo.hubii_etiquetas_historico=JSON.stringify([{id:A,t:agora}]);}};
  await ctx.executarEtiquetas([A,C]);assert.deepEqual(impresso,[C]);
  console.log('OK: dois status, filtro antigo, memória, API e tela, atraso, reabertura, bloqueio, retomada, parada, duplicatas e abertura incerta.');
})().catch(e=>{console.error(e,logs.slice(-5));process.exitCode=1;});

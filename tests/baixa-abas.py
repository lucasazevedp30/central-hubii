"""python tests/baixa-abas.py (Playwright + Chromium).
Páginas locais fictícias. Nenhum pedido de rede é encaminhado ao OnePet.
Executa baixa.js e o controlador de background.js com APIs Chrome simuladas.
"""
import asyncio
import shutil
from pathlib import Path
from playwright.async_api import async_playwright

EXT = Path(__file__).resolve().parents[1] / 'hubii-pacote/extensao-central-hubii'
BG = (EXT/'background.js').read_text().split('// Fecha a aba da etiqueta')[0]
BAIXA = (EXT/'baixa.js').read_text()
ORIGEM = 'https://prod.onepet.com.br'
PEND = ORIGEM + '/home.php?p=caixa&s=pendencias'
PDV = ORIGEM + '/pdv'
TABELA = """<input type="search"><table><thead><tr><th>Código<th>Cliente<th>Total<th>Data</tr></thead>
<tbody><tr><td>100000001<td>Simulado<td>10,00<td>01/01/2026<td><a href="/pdv" title="Hubii">Abrir</a></tr></tbody></table>"""
CAIXA = """<h1>PDV Premium</h1><div>TOTAL R$ 10,00 PAGO R$ 0,00 RESTANTE R$ 10,00</div>
<button>Finalizar venda</button>"""
MOCK = """
window.local = {}; window.sessao = {}; window.abas = [];
const area = dados => ({
  get: async k => structuredClone({[k]:dados[k]}),
  set: async o => Object.assign(dados, structuredClone(o)),
  remove: async k => {delete dados[k]}
});
const chrome = {
 storage: {local:area(local), session:area(sessao)},
 runtime:{onMessage:{addListener:f=>window.mensagem=f}},
 tabs:{query:async()=>abas.map(id=>({id})),onRemoved:{addListener:f=>window.fechou=f}}
};
window.enviar = ([id,url,doc,m]) => new Promise(resolve=>mensagem(m,
 {tab:{id},url,documentId:doc,frameId:0,documentLifecycle:'active'},resolve));
"""
async def main():
    async with async_playwright() as pw:
        browser = await pw.chromium.launch(executable_path=shutil.which('chromium'))
        ctx = await browser.new_context(service_workers='block')
        ctx.set_default_timeout(6000)
        async def local(route):
            u = route.request.url
            html = CAIXA if u == PDV else TABELA
            await route.fulfill(content_type='text/html; charset=UTF-8',body=html)
        await ctx.route('**/*',local)
        bg = await ctx.new_page()
        await bg.goto('https://simulacao.invalid')
        await bg.evaluate('()=>{'+MOCK+BG+'}')
        erros, tabs = [], {}
        async def enviar(source,doc,msg):
            p = source['page']
            return await bg.evaluate('enviar',[tabs[p],p.url,doc,msg])
        async def abrir(id_,url=PEND):
            p = await ctx.new_page()
            tabs[p] = id_
            await bg.evaluate('id=>abas.push(id)',id_)
            p.on('pageerror',lambda e:erros.append(str(e)))
            await p.expose_binding('enviar',enviar)
            await p.add_init_script("""const doc=crypto.randomUUID();
                window.chrome.runtime={sendMessage:m=>enviar(doc,m)};
                window.addEventListener('DOMContentLoaded',()=>{"""+BAIXA+"});")
            await p.goto(url)
            return p
        async def fechar(p):
            await p.close()
            await bg.evaluate('id=>{abas=abas.filter(a=>a!==id);fechou(id)}',tabs[p])
        async def estado():
            return await bg.evaluate('local.baixaHubii')
        def botao(p,t):
            return p.locator('#baixa-hubii').get_by_role('button',name=t,exact=True)
        a,b = await abrir(1),await abrir(2)
        for p in [a,b]:
            await p.locator('#baixa-hubii textarea').fill('Simulado\t10,00\t100000001')
        await asyncio.gather(*(botao(p,'Iniciar').click() for p in [a,b]))
        await bg.wait_for_function('local.baixaHubii?.rodando')
        if (await bg.evaluate('sessao.central_aba_baixa.aba')) == 2:
            a,b = b,a
        await botao(b,'Verificar novamente').wait_for()
        await botao(a,'Parar').click()
        await botao(a,'Continuar de onde parou').wait_for()
        s = await estado()
        assert not s['rodando'] and s['i']==0
        for acao in ['salvar','retomar','limpar','recuperar']:
            r = await bg.evaluate('enviar',[tabs[b],PEND,'outro',dict(central='baixa',acao=acao,
                execucao=s['execucao'],confirmado=True,estado={**s,'i':99,'rodando':True})])
            assert r.get('bloqueada') and await estado()==s
        print('OK corrida, parada e rejeição de alterações por outra aba')
        await a.reload()
        await botao(a,'Continuar de onde parou').click()
        await bg.wait_for_function('local.baixaHubii.rodando')
        await a.reload()
        prods = [await abrir(3,ORIGEM+'/produtos'),await abrir(4,ORIGEM+'/estoque')]
        for p in prods:
            await p.locator('input[type=search]').fill('Produto de teste')
        await a.wait_for_url(PDV,timeout=12500)
        assert await a.locator('#baixa-hubii').count()==0
        await a.reload()
        await a.wait_for_url(PEND,timeout=9000)
        await bg.wait_for_function("local.baixaHubii.fase==='fim'")
        s=await estado()
        assert s['i']==1 and [r['res'] for r in s['resultados']]==['teste 1 ok']
        for p in prods:
            assert await p.locator('#baixa-hubii').count()==0
            assert await p.locator('input[type=search]').input_value()=='Produto de teste'
        print('OK retomada, recarga em Pendências e PDV, retorno, produtos e estoque')
        await fechar(a)
        # Fila 2.28.1 sem aba, simulando migração ou reinício de navegador.
        legado=dict(fila=[dict(nome='Simulado',total=10,codigo='100000001')]*531,
            resultados=[dict(res='baixado')]*120,i=120,fase='busca',urlPend=PEND,nivel=1,rodando=True)
        await bg.evaluate('s=>{local.baixaHubii=s;delete sessao.central_aba_baixa}',legado)
        await b.reload()
        rec='Recuperar nesta aba'
        b.once('dialog',lambda d:d.dismiss())
        await botao(b,rec).click()
        assert await estado()==legado
        b.once('dialog',lambda d:d.accept())
        await botao(b,rec).click()
        await botao(b,'Continuar de onde parou').wait_for()
        assert not (await estado())['rodando']
        await botao(b,'Continuar de onde parou').click()
        await b.wait_for_url(PDV,timeout=10000)
        await fechar(b)
        c,d=await abrir(5),await abrir(6)
        for p in [c,d]:
            await botao(p,rec).wait_for()
            p.once('dialog',lambda x:x.accept())
        await asyncio.gather(*(botao(p,rec).click() for p in [c,d]))
        await bg.wait_for_function('sessao.central_aba_baixa?.aba>=5')
        if await bg.evaluate('sessao.central_aba_baixa.aba===6'):
            c,d=d,c
        await botao(d,'Verificar novamente').wait_for()
        s=await estado()
        assert s['i']==120 and not s['rodando'] and s['fase']=='pdv'
        assert s['resultados']==legado['resultados'] and s['fila']==legado['fila']
        c.once('dialog',lambda x:x.dismiss())
        await botao(c,'Continuar de onde parou').click()
        assert await estado()==s
        await botao(c,'Já finalizei à mão: conferir').click()
        await bg.wait_for_function("local.baixaHubii.fase==='parado'")
        s=await estado()
        assert s['faseParou']=='verifica' and s['i']==120 and not s['rodando']
        assert c.url==PEND
        assert not erros, erros
        print('OK 531 registros, 120 resultados preservados, fechamento no PDV, disputa pela recuperação e verificação sem repetir a venda')
        # Em um PDV fictício os botões só incrementam contadores locais.
        async def pdv_simulado(id_,valor='10,00',pago=False):
            venda=dict(fila=legado['fila'][:1],resultados=[],i=0,fase='pdv',
                       urlPend=PEND,nivel=3,rodando=True,execucao='isolado',
                       atual=dict(codigo='100000001',total=10))
            await bg.evaluate("""([id,s])=>{
              local.baixaHubii=s;
              sessao.central_aba_baixa={aba:id,origem:'https://prod.onepet.com.br',execucao:s.execucao,doc:'antes'};
            }""",[id_,venda])
            p=await abrir(id_,PDV)
            await p.evaluate("""([valor,pago])=>{
              window.pagamentos=window.finais=0;
              const totais=document.querySelector('div');
              const pagar=()=>{totais.textContent='TOTAL R$ 10,00 PAGO R$ 10,00 RESTANTE R$ 0,00'};
              if (pago) pagar();
              document.body.insertAdjacentHTML('beforeend',
                '<div>Subtotal<div>Forma de pagamento</div><button>Hubii</button></div>'+
                '<section><h2>Pagamento em Hubii</h2><label>Valor</label><input><button id="ok">Confirmar</button></section>');
              document.querySelector('input').value=valor;
              document.querySelector('#ok').onclick=()=>{pagamentos++;pagar()};
              document.querySelector('button').onclick=()=>{
                document.body.insertAdjacentHTML('beforeend',
                  '<div role="dialog"><h2>Canal de Vendas</h2><button>Hubii</button><button id="fim">Confirmar e Finalizar</button></div>');
                document.querySelector('#fim').onclick=()=>{finais++;document.querySelector('[role="dialog"]').remove()};
              };
            }""",[valor,pago])
            return p
        await fechar(c)
        p=await pdv_simulado(7)
        await p.wait_for_function("window.pagamentos===1",timeout=8500)
        await p.reload()
        await bg.wait_for_function("local.baixaHubii.fase==='parado'")
        assert (await estado())['faseParou']=='pdv'
        await fechar(p)
        print('OK recarga durante pagamento interrompe sem reexecutar')
        p=await pdv_simulado(8,pago=True)
        await bg.wait_for_function("local.baixaHubii.fase==='parado'")
        assert 'já tem pagamento' in (await estado())['motivo']
        assert await p.evaluate('[pagamentos,finais]')==[0,0]
        await fechar(p)
        p=await pdv_simulado(9,valor='9,00')
        await bg.wait_for_function("local.baixaHubii.fase==='parado'",timeout=25000)
        assert 'RESTANTE' in (await estado())['motivo']
        assert await p.evaluate('[pagamentos,finais]')==[0,0]
        await fechar(p)
        print('OK pagamento prévio e valor divergente continuam bloqueados')
        p=await pdv_simulado(10)
        await p.wait_for_function('window.finais===1',timeout=11000)
        assert await p.evaluate('[pagamentos,finais]')==[1,1]
        assert (await estado())['fase']=='verifica'
        await fechar(p)
        await d.reload()
        d.once('dialog',lambda x:x.accept())
        await botao(d,rec).click()
        await botao(d,'Continuar de onde parou').click()
        await bg.wait_for_function("local.baixaHubii.fase==='parado'")
        assert (await estado())['faseParou']=='verifica' and d.url==PEND
        print('OK fechamento após finalizar retoma somente a conferência')
        await fechar(d)
        p=await pdv_simulado(11)
        await bg.wait_for_function("sessao.central_aba_baixa.doc!=='antes'")
        await p.keyboard.press('Alt+Shift+p')
        await bg.wait_for_function("!local.baixaHubii.rodando")
        assert await p.evaluate('[pagamentos,finais]')==[0,0]
        await fechar(p)
        assert not erros, erros
        print('OK comando de parada pelo teclado no PDV')
        await browser.close()
if __name__=='__main__':
    asyncio.run(main())

# Central Hubii — instruções para o Codex

Automação de impressão e pendências da Pet Fun (unidade PF19 Américas) para pedidos da Shopee
vendidos pelo Hubii. O código fica em `hubii-pacote/` (é exatamente o que vai dentro do zip).

## Fluxo de trabalho no Codex
- Antes de editar, verificar branch, estado do Git, versão atual e arquivos relevantes. Preservar mudanças existentes do usuário.
- Fazer alterações pequenas e focadas, com testes de regressão quando possível. Não inventar resultados de testes.
- Publicação autorizada permanentemente pelo usuário em 17/12/2026: após implementar e testar uma melhoria/correção, preparar e publicar a nova versão na `main` sem pedir nova autorização de publicação. A instalação é manual: o usuário escolhe quando clicar em Instalar após terminar a tarefa em andamento. Isso não autoriza ações irreversíveis nos sistemas da loja. Usar branch de trabalho e informar versão, testes e limitações.
- Se o ambiente não permitir gerar ZIP, executar testes ou fazer push, informar o bloqueio; não declarar publicação concluída.
- Alterações apenas de documentação não exigem incremento da versão nem novo pacote.
- Manter `CLAUDE.md` como referência histórica e atualizar as instruções relevantes em ambos os arquivos quando as regras mudarem.
- Ponto de partida da migração (14/12/2026): versão 2.28.1 publicada; validação real da leitura de pedidos e da planilha pendente. Não presumir acesso aos sistemas da loja.

## Como falar com o usuário
- Responder sempre em **português**, com passos curtos. O usuário **não programa**: prefere botões e
  passo a passo simples.
- **Perguntar antes** quando houver dúvida; não executar no escuro.
- Dizer sempre **o que foi testado só em simulação** (aqui não há Windows, Hubii, OnePet nem impressoras).
- Ações que não se desfazem (Faturar, Finalizar venda, cancelar) começam por teste pequeno e
  sempre mostram a lista para conferir antes de confirmar.
- Toda rotina deve poder parar e retomar sem repetir o que já foi feito.
- Relatórios de suporte sem dados pessoais. **Este repositório é público**: nunca colocar nomes de
  clientes, CPF, endereços, valores de pedidos, e-mails ou tokens em arquivos ou commits.

## Peças (ler antes de mexer)
| Peça | Arquivos |
|---|---|
| Painel local (http://localhost:8765, PowerShell HttpListener, abre no Edge `--app`) | `painel-servidor.ps1`, `painel.html`, `Painel.bat`, `Central-Hubii.bat` |
| Extensão do Chrome (Manifest V3, menu roxo no Hubii/OneHub/OnePet) | `extensao-central-hubii/` — `background.js` (conversa com o painel), `content.js`, `registro.js` (histórico por pedido), `planilha.js` (gera .xlsx; o painel reutiliza), `conferir.js` (bipe), `pend.js`/`coletar.js`/`onehub.js` (pendências), `baixa.js` |
| .bat | trocam a impressora padrão e abrem o navegador certo |
| Ajudantes .ps1 | `ajudante-etiquetas.ps1` (Ctrl+P/Ctrl+W, cada etiqueta só uma vez), `chrome-central.ps1`, `navegador-normal.ps1`, `limpar-impressora-chrome.ps1`, `liberar-popups-central.ps1` |
| Janela antiga (reserva) | `central-hubii.ps1` |
| Linux (2.28.0) | `instalar-linux.sh` (copia para ~/CentralHubii, baixa pwsh portátil, cria atalho), `central-hubii.sh` (liga o painel com pwsh), `INSTALAR-LINUX.txt` |

Dados ficam fora da pasta: `%LOCALAPPDATA%\CentralHubii` (historico.ndjson, pendencias, backups,
versoes, atualizacao) e no `chrome.storage.local` da extensão. Nunca mandar o usuário "Remover" a
extensão (apaga os dados); recarregar sempre da mesma pasta.

## Regras de negócio que não podem quebrar
- Nunca imprimir descritivo nem etiqueta repetidos; botão Faturar desativado = já faturado, pular.
- Etiquetas saem na mesma ordem dos descritivos.
- "Esperando NFe do Hub" nunca é autorizado para baixa. Em trânsito/entregue/extraviado = dar baixa.
  Pedido invisível (no OneHub, não no Hubii) e cancelado, ou cancelado no Hubii = cancelar.
- Códigos BR podem terminar com letra.
- A decisão de cancelar ou dar baixa é sempre do usuário.

## Detalhes técnicos
- `pend.js` (Verificar pendências) não passa páginas: busca cada cliente/número e lê a 1ª página de cada aba;
  só falharia se uma busca trouxesse mais de 100 pedidos numa aba (conferido em 17/11).
- PowerShell **5.1** no Windows: arquivos `.ps1` salvos em **UTF-8 com BOM** (acentos). `painel.html`,
  `.js` e `manifest.json` **sem BOM**. Perfil "Profile 3" tem espaço: vai entre aspas nos argumentos.
- Chrome no lugar padrão, senão Program Files (x86), `%LOCALAPPDATA%`, e por último o Brave.
- Todo POST do painel exige o cabeçalho `X-Central: 1`.
- Lista de pedidos do Hubii: a tela chama `GET https://papi.hubii.co/v2/hubs/{hub_uuid}/orders` (cookie de sessão;
  parâmetros `page`, `per_page` (100), `order_by` (`next_sla`), `order_direction`, `delivery_status_str` (JSON, ex.
  `["Esperando Expedição"]`), `expedition_type=drop_off`; resposta `{data:[{order_id, order_uuid, delivery_status_str,
  ...}], total, total_pages}`, sem dados pessoais). Com prazos iguais a paginação por `next_sla` repete e esconde
  pedidos (16/11: 173 de 201). Desde a 2.17.0 o `content.js` lê por essa API (`lerApi`, tenta ordenações estáveis e
  só aceita se bater com `total`) e abre pedidos escondidos pela busca (`acharPedido`). Um `fetch` direto do content
  script falhou no Hubii real ("Failed to fetch"): desde a 2.17.1 o pedido é repetido por `hook-lista.js` (mundo MAIN),
  que copia o pedido da própria tela (cabeçalhos/credenciais). Sem servidor, os pedidos da memória que sumiram das
  páginas são procurados um a um pela busca. Confirmado no Hubii real em 17/11: "Lista lida direto do servidor do Hubii
  (todos os 137 pedidos)" — o caminho por `hook-lista.js` funciona.

## Como entregar uma versão nova
1. Aumentar a versão em `hubii-pacote/extensao-central-hubii/manifest.json` e no rótulo
   `'versão x.y.z'` de `hubii-pacote/central-hubii.ps1`.
2. Testar o que der: `pwsh` para conferir sintaxe dos `.ps1` e rodar o servidor; Playwright para o
   `painel.html`. (No Linux o servidor procura `extensao-central-hubii\manifest.json` com barra
   invertida no nome: criar uma cópia com esse nome numa pasta de teste.)
3. Commit e `./publicar.sh notas.md` (notas = "O que mudou", em português, curto). Ele cria
   `versoes/hubii-central-x.y.z.zip` (com `hubii-pacote/` no topo), atualiza `versao.json` (versão,
   arquivo, SHA-256, novidades), faz commit e envia. A Central na loja lê
   `raw.githubusercontent.com/<repo>/main/versao.json`, avisa na aba Hoje e o usuário clica em
   "Instalar a versão nova". (O projeto usa a pasta `versoes/`, não GitHub Releases. Não apagar `versao.json` nem o zip da última versão.)
4. `hubii-pacote/atualizacao-online.txt` precisa continuar com `lucasazevedp30/central-hubii`, senão a
   atualização pela internet se desliga nas lojas.
5. Também dá para mandar o zip para o usuário instalar por "Instalar de um arquivo .zip".

## Em aberto
- "Retomar de onde parou": feito na 2.18.0 para Descritivos e Etiquetas (`hubii_rodada`, com cópia na extensão;
  janela "continuar de onde parou" ao voltar ao Hubii; pedido do meio só refeito se o usuário marcar). Funcionou na loja em 17/11 (descritivos pararam no
  pedido 88 por Hubii lento ao abrir; 2.18.2 espera mais 20 s antes de tentar de novo). A Baixa no OnePet
  já tem o seu próprio (confirmado pelo usuário em 17/11). Ler BR e Reimprimir: opcionais, baixa prioridade.
- Alertas de compra: alerta de SAÍDA feito na 2.17.4 (limite e marcas sem alerta; padrão Royal Canin e Premier,
  que têm estoque alto). Estoque do OnePet não é confiável (físico x virtual): não usar.
- Materiais de separação (2.19.0, sub-aba da Compra contínua, `painel.html` `sacolaDe`): peso tirado do nome do
  produto. Pequenos (até 1 kg): até 4 un. e < 1 kg = 30x20; 5+ un. ou >= 1 kg = 35x45. 1 ração média (>1 e <7 kg) =
  35x45; 2+ = 45x50. Sacaria (>= 7 kg): 2+ = 50x60; 1 sozinha = sem sacola (outros itens seguem a regra). Etiqueta
  Argox = 1 por pedido, rolo de 200. Estoque: o usuário digita a contagem; a Central desconta o que saiu desde ela.
  Regras combinadas com o usuário em 17/11; ajustar aqui e no código se ele pedir.
- Resumo da semana (2.20.0, sub-aba da Compra contínua): seg a sex (opção de sábado), produtos que mais saíram,
  sacolas/etiquetas, pedidos por dia, recusas coladas e botão "Copiar resumo" (texto para WhatsApp/e-mail).
- Recusas no Resumo da semana (2.21.0): seção própria com cartões, o que mais foi recusado (por valor), por ação, e o que
  saiu e foi recusado por ruptura. O relatório do Hubii não traz datas: o usuário informa o período ao colar (campos
  de/até, padrão seg-sex da semana atual); sem período, assume a semana da colagem. Avisa se o período difere da
  semana mostrada. Só um relatório fica guardado (`central_recusas`: t, txt, de, ate).
- Produto novo / voltou (2.22.0, `painel.html` `mapaNovos`): a partir do histórico de pedidos com produtos. Novo = primeira
  venda na história da Central dentro da janela (14 dias, editável) E com pelo menos 14 dias de histórico antes dela;
  voltou = primeira venda dentro da janela depois de 30 dias parado (editável). A Central só anota produtos desde
  14/11/2026, então "novo" só vale a partir de 28/11 e "voltou" a partir de 14/12 (a tela explica). Marcas nas tabelas
  Produtos e Resumo (bloco "Entrou no portfólio"), filtro "Só novos e que voltaram" e aviso na aba Hoje (some depois de visto).
  Memórias: descritivos 72 h; etiquetas impressas e códigos BR 14 dias; histórico de pedidos 60 dias na extensão e
  400 dias no arquivo do painel.
- Caixa fechada dos sachês (2.20.1, editável na aba Produtos, `painel.html` `caixaDe`): Pedigree High Protein 20,
  Pedigree 18, Whiskas 20, Friskies 15, Royal Canin 12, Premier 20, Dog Chow 15. Sachê = "sachê" no nome ou ração
  úmida <= 100 g que não seja lata (o Friskies vem sem "sachê" no nome). A compra desses sachês é por caixa.
- Planilha na nuvem (2.23.0, Ajuda e backup > Planilha na nuvem): o painel envia o histórico de pedidos (id, produtos,
  quantidades, horas, código BR; NUNCA nome/CPF/endereço/valor) para uma planilha Google por um Apps Script
  (`hubii-pacote/nuvem/central-planilha.gs`, servido por `/api/nuvem-script` com a chave embutida). Config em
  `%LOCALAPPDATA%\CentralHubii\nuvem.json` (url, chave, loja) e `nuvem-estado.json` (ultimoU = maior `u` já enviado).
  Envio automático no laço do servidor (`NuvemTique`, no máx. a cada 5 min, 20 s se faltar); "Restaurar da planilha"
  traz o histórico para outro computador (código de conexão = `url#chave`, a chave é uma só por planilha). A planilha
  tem as abas Pedidos (1 linha por pedido, coluna JSON é a fonte) e Resumo do dia (pedidos, unidades, etiquetas,
  conferidos, sacolas). ATENÇÃO: `pesoKg`/`sacolaDe` existem em `painel.html` e no `.gs` (copiados); mudou a regra
  das sacolas, mude nos dois. Testado só em simulação (servidor em pwsh + Google de mentira + script em Node); o
  primeiro teste real é na loja. A integração Google Sheets usada anteriormente no Claude não implica acesso no Codex; validar a conexão separadamente com o usuário. Ideias futuras: aba de produtos por semana, modo acompanhamento (só leitura) para supervisor.
- Aba Novidades (2.23.0): lê `hubii-pacote/novidades.json`; `publicar.sh` acrescenta cada versão sozinho a partir
  do arquivo de notas (linhas que começam com "- ").
- Baixa no OnePet (2.28.3): o controlador em `background.js` serializa os pedidos por perfil do Chrome.
  A fila continua em `chrome.storage.local.baixaHubii`. A permissão de executar fica em `chrome.storage.session`
  e depende da aba, documento, origem e identificador da execução. Só a aba responsável pode gravar ou parar.
  O painel aparece em Pendências (`p=caixa&s=pendencias`). Durante o PDV, Alt + Shift + P para na aba responsável.
  Se a aba fechar ou a sessão não tiver responsável (inclusive fila de versões anteriores), abrir Pendências,
  usar “Verificar novamente” se preciso e confirmar “Recuperar nesta aba”. A fila permanece parada até revisão.
  Conferir a última venda no OnePet antes de retomar. Na fase de verificação nunca repetir o pagamento.
  Teste local com Chromium, OnePet fictício e APIs do Chrome simuladas: `python tests/baixa-abas.py` (Playwright).
- Baixa, janela de pagamento (2.23.1, `baixa.js` `esperarCampoValor`): espera até 15 s o campo "Valor" aparecer com o valor
  IGUAL ao RESTANTE (antes: 0,6 s e uma leitura só, e parava com "não achei o campo"). Valor diferente continua parando.
  A mensagem de parada traz detalhes (campos visíveis, rótulo, botão Confirmar). O valor estar "selecionado" não influencia
  a leitura (`.value`). Um chat antigo citou uma "2.15.4" com essa correção: ela nunca existiu nesta base (que parte da
  2.15.3 enviada pelo usuário e segue em 2.16.0+). Nunca relaxar a checagem valor == restante: Finalizar venda não se desfaz.
- Prazo de despacho de hoje (2.24.0, cartão na aba Hoje): `content.js` `calcularPrazo` lê todos os status da aba Despacho
  (`lerApi(null)`, que agora devolve `info[id] = {sla: next_sla, late: is_late}`) a cada 5 min, conta "a faturar" (Esperando
  NFe), "a etiquetar" (Esperando Expedição / Etiqueta Hub não baixou sem etiqueta impressa pela Central), atrasados e o
  próximo prazo de hoje; `window.__centralPrazo` -> `painel-ponte.js` (`d.prazo`) -> `paginas[]` -> `desenhar()` no painel.
  O formato real de `next_sla` ainda NÃO foi visto (aceita ISO ou epoch); sem prazo legível o cartão mostra só as
  contagens ("o Hubii não informou o prazo"). Confirmar na loja.
- Aviso de material acabando (2.24.0, aba Hoje): `coberturaMateriais` usa a contagem de Materiais de separação; avisa
  quando "dá para" < N dias (`aviso` em `central_materiais`, padrão 3) ou quando o estoque estimado zerou.
- Desempenho (2.25.0, aba Desempenho do painel + abas na planilha): os eventos `ev_*` (cronometragem das rotinas) vão da
  extensão ao painel (`background.js` `resumoDia`: eventos com t > `painel_ev_ack` + premissas `central_base`; resposta
  `evOk`) e ficam em `%LOCALAPPDATA%\CentralHubii\eventos.ndjson` (duplicados são descartados por `_k` na leitura) e
  `desempenho-base.json`. O painel carrega `/ext/registro.js` e usa `calcular`/`corpoHtml`/`textoPlano`: é o MESMO
  relatório da extensão. Na planilha: `acao: 'eventos'` (+ `base`) cria as abas Eventos, Desempenho por dia e Desempenho
  por mês; `linhaEvento` no `.gs` copia a regra de `calcular` do `registro.js` (mudou lá, mude lá também). `ultimoEv` em
  `nuvem-estado.json`; "Restaurar da planilha" traz pedidos e eventos. `VERSAO_SCRIPT = 2` no `.gs`: a Central avisa
  quando o script do usuário é antigo (ele precisa colar o código novo e fazer "Nova versão" na implantação).
- Produtos por semana (2.26.0, planilha na nuvem): ao colar o relatório de recusas (com período de/até) o painel envia
  um instantâneo a `POST /api/recusas` (linha `{"t":..,"de":..,"ate":..,"itens":[{e,n,m,mo,q,v,a}]}`, sem dados pessoais)
  guardado em `%LOCALAPPDATA%\CentralHubii\recusas.ndjson`; `NuvemEnviar` manda um por vez (ponteiro `ultimoRec` em
  `nuvem-estado.json`) e "Restaurar da planilha" traz de volta. No `.gs` (`VERSAO_SCRIPT = 3`): abas Recusas (1 linha por
  produto/relatório; colar de novo o mesmo período troca) e Produtos por semana (por segunda-feira: unidades, pedidos,
  recusado q/v e ação, a partir da aba Pedidos). Quem já tem o script antigo precisa colar o código novo e fazer "Nova versão".
  Testado só em simulação (Node + Apps Script de mentira + servidor em pwsh + Playwright).
- Semanas de recusa (2.26.1, `painel.html` `carregarRecSemanas`): na tabela "Recusas e o que fazer" cada produto mostra "Este produto
  teve recusas na semana de dd/mm a dd/mm" (período do relatório colado) e "Também recusado nas semanas de ..." lido de
  `/api/recusas` (relatórios guardados desde a 2.26.0). O Hubii não informa o dia exato da recusa.
- Sons da conferência (2.26.2, `conferir.js` `bip`/`ligarSom`): acerto = "plim" (2 notas subindo), repetido = 2 toques,
  erro = um bipe grave e limpo de 0,5 s (2.26.4; a buzina 2x não agradou). Escolha Alto/Médio/Baixo/Sem som no topo da janela (`hubii_conf_volume`, padrão Alto). O
  usuário nunca tinha ouvido os bipes antigos (volume 8% e contexto de áudio talvez pausado): agora `ctx.resume()` a cada
  uso e no 1º clique/tecla. Sem som ao bipar = o bipe não chegou na Central (tela minimizada/sem foco).
- Imprimir sem reiniciar o Chrome (2.27.0, `painel-servidor.ps1` `ImprimirDireto`): com o Chrome da Central aberto, os botões
  Imprimir descritivos/etiquetas do painel trocam a impressora padrão (`MudarPadrao`), ligam o ajudante (etiquetas) e mandam a
  ordem `iniciar` (com `para` = fonte) só para a extensão marcada como Chrome da Central (`central_chrome` gravado pelo
  `content.js` ao abrir com `?central=`; `background.js` manda `souCentral`). A extensão (`abrirRotina`) recarrega a aba do
  Hubii já aberta (a ativa) com `?central=<modo>`; sem marca, abre uma aba nova. Descritivos recusa com o ajudante ligado.
  Link "Reiniciar o Chrome e imprimir" = jeito antigo (.bat). Funcionou na loja em 03/12 com poucas etiquetas.
- Linux (2.28.0): o MESMO pacote roda no Linux com PowerShell 7 (`$SO_LINUX = [bool]$IsLinux` no `painel-servidor.ps1`; no
  Windows 5.1 `$IsLinux` não existe = falso). Dados em `~/.local/share/CentralHubii`, Chrome da Central em
  `~/.local/share/CentralHubiiChrome`, painel numa janela `--app` com perfil próprio (`CentralHubiiPainel`). Processos por
  `ps` (`Processos`, `ChromeCentralAberto` exige `--user-data-dir=...CentralHubiiChrome`), impressoras pelo CUPS
  (`ImpLista` com `LC_ALL=C lpstat`, `MudarPadrao` = `lpoptions -d`). Impressoras escolhidas no painel (Ajuda e backup >
  Impressoras, `impressoras.json`: desc, etq, opcEtq). Descritivo: Chrome da Central com `--kiosk-printing` na padrão do
  CUPS (sempre a de descritivo). Etiqueta: SEM ajudante: com `dataset.centralEtqPdf=1` o `hook-etiqueta.js` manda o PDF
  (`etiqueta-pdf`), `content.js` confere o pedido no PDF e pede `imprimir-pdf` ao `background.js`, que chama
  `POST /api/imprimir` (`lp -d <etq> <opcEtq>`) e só fecha a aba da etiqueta (filha da aba do Hubii) se o CUPS aceitou.
  A extensão sabe o sistema pela resposta do `/api/ext` (`central_sistema`, `central_imps`). Testado só em simulação
  (Linux daqui com CUPS e Chrome de mentira, pwsh portátil baixado pelo instalador, Playwright no painel e no hook);
  1º teste real: PC Linux da Central de Vendas (MP-4200_HS). Se o descritivo não imprimir pelo Chrome no Linux (na Central
  de Vendas o diálogo do Chrome travou), plano B: gerar o PDF do descritivo e mandar pelo mesmo `/api/imprimir` (tipo desc).
- Lista com pedidos repetidos (2.28.1, `content.js` `lerApi`): em 14/12 o Hubii mostrava 402 e só 318 pedidos diferentes eram lidos
  (todos em Esperando NFe). Agora `lerApi` conta linhas, repetidos, outro status, outro tipo e número fora do padrão; aceita
  quando o servidor entregou todas as `total` linhas e a única diferença são pedidos repetidos (`total` devolvido = pedidos
  diferentes, `linhasServidor`/`repetidos` à parte). Se não bater, a mensagem diz o motivo. Causa dos 84 repetidos NÃO
  confirmada (suspeita: mesmo pedido em mais de uma linha); testado só em simulação de sintaxe. Confirmar na loja.
- Versão 2.28.2: na leitura automática, exigir pedidos distintos até
  atingir o total, repetir com outras ordenações sem misturar tentativas e recorrer à tela em caso de falha.
  Com total conhecido, a busca de pedidos da memória pode recuperar mais de 80 faltantes. Conferência automática
  exige total confirmado. Na colagem da tabela, usar apenas os links de pedido do Hubii. Teste local de paginação
  em `node tests/paginacao.cjs`. Validar na loja.
- Despacho com status misturados (teste `node tests/status.cjs`): a primeira página não determina o filtro.
  Descritivos usam Esperando NFe do Hub. A conferência automática e a leitura de BR usam só Esperando Expedição.
- Imprimir etiquetas (2.28.7, teste em simulação com `node tests/etiquetas-status.cjs`): a leitura de Despacho
  inclui Esperando Expedição e Etiqueta Disponível Hub não baixou (também com Hub antes de Disponível).
  Não incluir Aguardando Adensamento ou Aguardando Etiqueta da Transportadora. Usar a mesma fila dos descritivos
  e o histórico de etiquetas. Só clicar no botão visível e habilitado do pedido certo. Se ainda bloqueado, reabrir
  uma vez após 15 s antes do clique. Se não liberar em 2 min, guardar a fila para retomar na ordem. Se o clique
  ficar sem confirmação, revisar antes de repetir. Validar na loja.
- OneHub (2.28.4): nova consulta completa substitui a anterior, mesmo no mesmo dia; lista interrompida pode retomar sem reconsultar os já feitos da mesma lista. O CSV concluído é gravado imediatamente e a planilha acompanha mudanças no armazenamento e relê antes de gerar. Não mistura rodadas. Teste `node tests/onehub-consulta.cjs` em simulação; validar na loja.
- Reembolso da Shopee: esperando retorno do responsável. Vídeo: esperando áudios do ElevenLabs.
- Por último (quando o resto estiver 100%): outras lojas — configuração por loja, instalador, fixar ID da extensão.

- Conferência de despacho (2.28.5): `Desfazer o último` passou a desfazer sucessivamente do mais recente ao mais antigo, inclusive após retomar a conferência. Usa hora e sequência para desempatar novas marcações; em registros antigos com a mesma hora, mantém o desempate disponível. Teste: `node tests/conferencia-desfazer.cjs` (simulação).

- Conferência (2.28.6): os três bipes e volumes não mudaram. `conferir.js` envia o tipo/volume ao `background.js`, que usa `conferencia-audio.html`/`.js` em documento offscreen (AUDIO_PLAYBACK) da extensão, independente do áudio do Hubii. Sem som não envia; se falhar, mostra “Som indisponível”. Teste `node tests/conferencia-audio.cjs` (simulação); validar no Chrome da loja com o site silenciado.

# Central Hubii - painel local (versao 1)
# Liga uma pagina que so abre NESTE computador (http://localhost:8765) e abre a janela do painel.
# Os botoes do painel rodam os mesmos .bat da Central; a extensao do Chrome manda os numeros do dia.
# So usa a internet para buscar atualizacao (GitHub), e so quando o painel pede. Para desligar: botao "Desligar painel" ou feche esta janela.
param([int]$Porta = 8765, [switch]$SemJanela, [switch]$Reinicio)

$dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$chrome = 'C:\Program Files\Google\Chrome\Application\chrome.exe'
# Se o Chrome nao estiver no lugar padrao, procura em outros lugares e, por ultimo, usa o Brave (para testes em casa).
if (-not (Test-Path $chrome)) {
    $outro = @("${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe", "$env:ProgramFiles\BraveSoftware\Brave-Browser\Application\brave.exe", "${env:ProgramFiles(x86)}\BraveSoftware\Brave-Browser\Application\brave.exe", "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\Application\brave.exe") | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    if ($outro) { $chrome = $outro }
}
# ---------- Linux (2.28.0): o mesmo painel roda no Linux com o PowerShell 7 (pwsh). $IsLinux nao existe no Windows PowerShell 5.1.
$SO_LINUX = [bool]$IsLinux
if ($SO_LINUX) { try { $PSStyle.OutputRendering = 'PlainText' } catch { } }  # registro sem cores
$dadosBase = ''
if ($SO_LINUX) {
    $chrome = '/nao-encontrado/chrome'
    foreach ($c in @('google-chrome-stable', 'google-chrome', 'chromium', 'chromium-browser', 'brave-browser', 'brave')) {
        $cmd = Get-Command $c -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($cmd) { $chrome = $cmd.Source; break }
    }
    if ($chrome -like '/nao-encontrado*') { foreach ($c in @('/opt/google/chrome/chrome', '/snap/bin/chromium', '/usr/bin/chromium')) { if (Test-Path $c) { $chrome = $c; break } } }
    $dadosBase = if ($env:XDG_DATA_HOME) { $env:XDG_DATA_HOME } else { Join-Path $HOME '.local/share' }
}
$perfil = 'Profile 3'
if ($SO_LINUX) { $perfil = '' }
$urlPendencias = 'https://prod.onepet.com.br/home.php?p=caixa&s=pendencias'
$base = "http://localhost:$Porta/"
$NOME_PC = if ($env:COMPUTERNAME) { $env:COMPUTERNAME } else { [Environment]::MachineName }
$ProgressPreference = 'SilentlyContinue'   # downloads ficam muito mais rapidos sem a barra de progresso
try { $Host.UI.RawUI.WindowTitle = 'Central Hubii - painel (pode minimizar, nao feche)' } catch { }

function AbrirJanelaPainel {
    if ($SO_LINUX) {
        # Linux: janela "aplicativo" do Chrome com um perfil so do painel (rotinas que fecham o Chrome da Central nao fecham o painel)
        $pp = Join-Path $dadosBase 'CentralHubiiPainel'
        try {
            if (Test-Path $chrome) { Start-Process -FilePath $chrome -ArgumentList @("--app=$base", '--window-size=1200,880', "--user-data-dir=`"$pp`"", '--no-first-run', '--no-default-browser-check', '--class=CentralHubii') }
            else { Start-Process -FilePath 'xdg-open' -ArgumentList @($base) }
        } catch { }
        return
    }
    # Abre no Edge em modo "aplicativo" (janela propria, sem barra de endereco).
    # Usa o Edge de proposito: algumas rotinas fecham o Chrome, e o painel nao pode fechar junto.
    $edges = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe")
    $edge = $edges | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
    try {
        if ($edge) { Start-Process -FilePath $edge -ArgumentList @("--app=$base", '--window-size=1200,880', '--no-first-run') }
        elseif (Test-Path $chrome) { Start-Process -FilePath $chrome -ArgumentList @("--app=$base", '--window-size=1200,880') }
        else { Start-Process $base }
    } catch { Start-Process $base }
}

# ---------- ligar o servidor (ou, se ja estiver ligado, so abrir a janela)
$srv = New-Object System.Net.HttpListener
$srv.Prefixes.Add($base)
if ($Reinicio) {
    # depois de uma atualizacao: o painel antigo ainda pode estar fechando; tenta por ate 20 s
    for ($i = 0; $i -lt 40 -and -not $srv.IsListening; $i++) {
        try { $srv.Start() } catch { Start-Sleep -Milliseconds 500; $srv = New-Object System.Net.HttpListener; $srv.Prefixes.Add($base) }
    }
}
try { if (-not $srv.IsListening) { $srv.Start() } }
catch {
    $jaLigado = $false
    try { $r = Invoke-WebRequest -UseBasicParsing -Uri ($base + 'api/ping') -TimeoutSec 3; $jaLigado = ($r.Content -match 'central-hubii') } catch { }
    if ($jaLigado) { if (-not $SemJanela) { AbrirJanelaPainel }; exit 0 }
    Write-Host ''
    Write-Host 'NAO FOI POSSIVEL ligar o painel.' -ForegroundColor Red
    Write-Host ('Motivo: ' + $_.Exception.Message)
    Write-Host "Outro programa pode estar usando a porta $Porta. Me envie um print desta janela."
    if (-not $SO_LINUX) { Read-Host 'Aperte Enter para fechar' }
    exit 1
}

Write-Host "Painel da Central Hubii ligado em $base" -ForegroundColor Green
Write-Host 'Pode minimizar esta janela. Para desligar o painel, feche-a (ou use "Desligar painel").'
if (-not $SemJanela) { AbrirJanelaPainel }

# ---------- historico por pedido: um arquivo neste computador (fora da pasta da Central, para nao se perder ao atualizar)
if ($SO_LINUX) { $histDir = Join-Path $dadosBase 'CentralHubii' }
elseif (-not $env:LOCALAPPDATA) { $histDir = Join-Path $dir 'dados' }
else { $histDir = Join-Path $env:LOCALAPPDATA 'CentralHubii' }
$histArq = Join-Path $histDir 'historico.ndjson'
$evArq = Join-Path $histDir 'eventos.ndjson'          # eventos de desempenho (cronometragem das rotinas), um por linha
$recArq = Join-Path $histDir 'recusas.ndjson'           # um relatorio de recusas do Hubii por colagem (para comparar as semanas)
$baseArq = Join-Path $histDir 'desempenho-base.json'   # premissas de tempo a mao (vem da extensao)
$baseTxt = ''
$utf8 = New-Object System.Text.UTF8Encoding($false)
try { if (-not (Test-Path $histDir)) { New-Item -ItemType Directory -Path $histDir -Force | Out-Null } } catch { }
function CompactarHistorico {
    # cada linha e o registro completo de um pedido vindo de um Chrome; guarda so a ultima de cada (Chrome, pedido)
    # e descarta pedidos sem movimento ha mais de 400 dias
    try {
        if (-not (Test-Path $histArq)) { return }
        if ((Get-Item $histArq).Length -lt 2MB) { return }
        $ult = [ordered]@{}
        $limite = [DateTimeOffset]::Now.AddDays(-400).ToUnixTimeMilliseconds()
        foreach ($l in [System.IO.File]::ReadAllLines($histArq, $utf8)) {
            if (-not $l.StartsWith('{')) { continue }
            $f = ''; if ($l -match '"fonte":"([a-z0-9]+)"') { $f = $Matches[1] }
            if (-not ($l -match '"id":"(\d+)"')) { continue }
            $k = $f + '|' + $Matches[1]
            if ($l -match '"u":(\d+)') { if ([int64]$Matches[1] -lt $limite) { continue } }
            if ($ult.Contains($k)) { $ult.Remove($k) }
            $ult[$k] = $l
        }
        $tmp = $histArq + '.novo'
        [System.IO.File]::WriteAllLines($tmp, [string[]]@($ult.Values), $utf8)
        Copy-Item $histArq ($histArq + '.anterior') -Force
        Move-Item $tmp $histArq -Force
    } catch { }
}
CompactarHistorico
$bkDir = Join-Path $histDir 'backups'
$pendDir = Join-Path $histDir 'pendencias'
foreach ($d in @($bkDir, $pendDir)) { try { if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null } } catch { } }
# apaga partes de backup e restauracoes com mais de 30 dias
try { Get-ChildItem $bkDir -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } | Remove-Item -Force -ErrorAction SilentlyContinue } catch { }
$restResult = @{}
$verDir = Join-Path $histDir 'versoes'
$atuDir = Join-Path $histDir 'atualizacao'
foreach ($d in @($verDir, $atuDir)) { try { if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null } } catch { } }
$reiniciar = $false
$impArq = Join-Path $histDir 'impressoras.json'
$impDir = Join-Path $histDir 'impressao'
try { if (-not (Test-Path $impDir)) { New-Item -ItemType Directory -Path $impDir -Force | Out-Null } } catch { }
function LerVersao($pasta) { try { return [version](((Get-Content -Raw -Encoding UTF8 (Join-Path $pasta 'extensao-central-hubii/manifest.json')) | ConvertFrom-Json).version) } catch { return $null } }
# ---------- processos e impressoras: Windows (CIM) ou Linux (ps / CUPS)
function Processos {
    if ($SO_LINUX) {
        $l = @()
        foreach ($ln in @(& ps -eo 'pid=,args=' 2>$null)) {
            if ($ln -match '^\s*(\d+)\s+(.*)$') { $cl = $Matches[2]; $l += [pscustomobject]@{ ProcessId = [int]$Matches[1]; Name = [System.IO.Path]::GetFileName((($cl -split ' ')[0])); CommandLine = $cl } }
        }
        return $l
    }
    return @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe' OR Name='chrome.exe' OR Name='brave.exe'" -ErrorAction Stop)
}
function ChromeCentralAberto {
    try { return [bool](@(Processos | Where-Object { $_.CommandLine -like '*--user-data-dir=*CentralHubiiChrome*' -and $_.Name -notmatch '^(pwsh|powershell)' }).Count) } catch { return $false }
}
function Cups([string[]]$a) { $o = @(& env LC_ALL=C LANG=C @a 2>&1); return @($o | ForEach-Object { [string]$_ }) }
function ImpLista {
    # lista de impressoras: Name, Default, Offline
    if ($SO_LINUX) {
        $pad = ''
        try { $d = (Cups @('lpstat', '-d')) -join ' '; if ($d -match 'destination:\s*(\S+)') { $pad = $Matches[1] } } catch { }
        $l = @()
        try { foreach ($ln in (Cups @('lpstat', '-p'))) { if ($ln -match '^printer\s+(\S+)\s+(.*)$') { $l += [pscustomobject]@{ Name = $Matches[1]; Default = ($Matches[1] -eq $pad); Offline = [bool]($Matches[2] -match 'disabled') } } } } catch { }
        return $l
    }
    return @(Get-CimInstance Win32_Printer -ErrorAction Stop | ForEach-Object { [pscustomobject]@{ Name = [string]$_.Name; Default = [bool]$_.Default; Offline = [bool]($_.WorkOffline -or $_.PrinterStatus -eq 7) } })
}
# Impressoras escolhidas (Ajuda e backup > Impressoras). No Windows os .bat continuam mandando (MP-4200 TH e Argox).
function ImpCfg {
    $c = [ordered]@{ desc = ''; etq = ''; opcEtq = '-o fit-to-page' }
    try { if (Test-Path $impArq) { $j = [System.IO.File]::ReadAllText($impArq, $utf8) | ConvertFrom-Json; foreach ($k in @('desc', 'etq', 'opcEtq')) { if ($null -ne $j.$k) { $c[$k] = [string]$j.$k } } } } catch { }
    if (-not $SO_LINUX) { if (-not $c.desc) { $c.desc = 'MP-4200 TH' }; if (-not $c.etq) { $c.etq = 'Argox OS-214 plus series PPLA' }; return $c }
    if (-not $c.desc -or -not $c.etq) {
        # primeira vez no Linux: tenta adivinhar (termica de nota = MP-4200/Bematech/Elgin i9/Epson TM; etiqueta = Argox/Zebra/Elgin L42/TSC...)
        $nomes = @(); try { $nomes = @(ImpLista | ForEach-Object { $_.Name }) } catch { }
        if (-not $c.desc) { $c.desc = [string]($nomes | Where-Object { $_ -match '(?i)mp.?4200|bematech|i9|tm.?t20|tm.?t88|termic|nfc|cupom' } | Select-Object -First 1) }
        if (-not $c.etq) { $c.etq = [string]($nomes | Where-Object { $_ -match '(?i)argox|zebra|l42|tsc|etiq|label|gk420|zd2|zd4|os.?2' } | Select-Object -First 1) }
    }
    return $c
}
function ImpSalvar($d) {
    $c = ImpCfg
    foreach ($k in @('desc', 'etq', 'opcEtq')) { if ($null -ne $d.$k) { $c[$k] = ([string]$d.$k).Trim() } }
    if ($c.opcEtq -and $c.opcEtq -notmatch '^(\s*-o\s+[A-Za-z0-9._=-]+)*\s*$') { return @{ ok = $false; msg = 'Opções de impressão inválidas. Use só itens como: -o fit-to-page -o media=Custom.100x150mm' } }
    [System.IO.File]::WriteAllText($impArq, ($c | ConvertTo-Json -Compress), $utf8)
    $cache.t = [datetime]::MinValue
    return @{ ok = $true; msg = 'Impressoras salvas: descritivo = ' + $(if ($c.desc) { $c.desc } else { '(nenhuma)' }) + '; etiqueta = ' + $(if ($c.etq) { $c.etq } else { '(nenhuma)' }) + '.' }
}
function ImpTeste([string]$qual) {
    if (-not $SO_LINUX) { return @{ ok = $false; msg = 'O teste de impressão daqui é só para o Linux.' } }
    $c = ImpCfg; $nome = if ($qual -eq 'etq') { $c.etq } else { $c.desc }
    if (-not $nome) { return @{ ok = $false; msg = 'Escolha a impressora primeiro.' } }
    $arq = Join-Path $impDir ('teste-' + [DateTime]::Now.Ticks + '.txt')
    [System.IO.File]::WriteAllText($arq, "Central Hubii - teste de impressao`n$nome`n" + (Get-Date).ToString('dd/MM/yyyy HH:mm') + "`n`n", $utf8)
    $o = Cups @('lp', '-d', $nome, '-t', 'Central Hubii teste', $arq)
    if ($LASTEXITCODE -ne 0) { return @{ ok = $false; msg = "A impressora $nome recusou o teste: " + ($o -join ' ') } }
    return @{ ok = $true; msg = "Teste enviado para $nome." }
}
function ImprimirPdf([string]$tipo, [string]$pedido, [string]$b64) {
    # impressao direta (Linux): a extensao manda o PDF da etiqueta e o painel imprime com o CUPS, sem janela e sem teclas
    if (-not $SO_LINUX) { return @{ ok = $false; msg = 'Impressão direta só no Linux.' } }
    if ($pedido -notmatch '^\d{5,9}$') { return @{ ok = $false; msg = 'Número de pedido inválido.' } }
    $c = ImpCfg; $nome = if ($tipo -eq 'etq') { $c.etq } else { $c.desc }
    if (-not $nome) { return @{ ok = $false; msg = 'Nenhuma impressora de ' + $(if ($tipo -eq 'etq') { 'etiqueta' } else { 'descritivo' }) + ' escolhida. Escolha em Ajuda e backup > Impressoras.' } }
    $bytes = $null; try { $bytes = [Convert]::FromBase64String($b64) } catch { }
    if (-not $bytes -or $bytes.Length -lt 100 -or [System.Text.Encoding]::ASCII.GetString($bytes, 0, 5) -ne '%PDF-') { return @{ ok = $false; msg = 'O arquivo recebido não é um PDF.' } }
    try { Get-ChildItem $impDir -File -ErrorAction SilentlyContinue | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-1) } | Remove-Item -Force -ErrorAction SilentlyContinue } catch { }
    $arq = Join-Path $impDir ("$tipo-$pedido-" + [DateTime]::Now.Ticks + '.pdf')
    [System.IO.File]::WriteAllBytes($arq, $bytes)
    $a = @('lp', '-d', $nome, '-t', "Central $tipo $pedido")
    if ($tipo -eq 'etq' -and $c.opcEtq) { $a += @($c.opcEtq.Trim() -split '\s+' | Where-Object { $_ }) }
    $o = Cups ($a + @($arq))
    if ($LASTEXITCODE -ne 0) { return @{ ok = $false; msg = "A impressora $nome recusou: " + ($o -join ' ') } }
    $job = ''; if (($o -join ' ') -match 'request id is (\S+)') { $job = $Matches[1] }
    return @{ ok = $true; msg = "Enviado para $nome" + $(if ($job) { " ($job)" } else { '' }) + '.' }
}
function RotinaRodando {
    foreach ($k in @($fontes.Keys)) { $f = $fontes[$k]; if (((Get-Date) - $f.t).TotalSeconds -lt 30 -and $f.json -match '"rodando":true') { return $true } }
    if (AjudanteLigado) { return $true }
    return $false
}
function GuardarVersaoAtual {
    # copia a pasta atual (menos a pasta de testes) para %LOCALAPPDATA%\CentralHubii\versoes, e mantem so as 3 ultimas
    $v = LerVersao $dir; if (-not $v) { $v = '0.0.0' }
    $dest = Join-Path $verDir ("$v-" + (Get-Date).ToString('yyyyMMdd-HHmmss'))
    New-Item -ItemType Directory -Path $dest -Force | Out-Null
    Get-ChildItem $dir -Force | Where-Object { $_.Name -ne 'teste-fake' } | ForEach-Object { Copy-Item $_.FullName -Destination $dest -Recurse -Force }
    Get-ChildItem $verDir -Directory | Sort-Object LastWriteTime -Descending | Select-Object -Skip 3 | ForEach-Object { Remove-Item $_.FullName -Recurse -Force -ErrorAction SilentlyContinue }
    return $dest
}
function CopiarPacote($origem) {
    Get-ChildItem $origem -Force | ForEach-Object { Copy-Item $_.FullName -Destination $dir -Recurse -Force }
    if ($SO_LINUX) { Get-ChildItem $dir -Filter '*.sh' -File -ErrorAction SilentlyContinue | ForEach-Object { try { & chmod +x $_.FullName } catch { } } }
}
function PedirRecarregar {
    # o painel reinicia logo depois: deixa anotado para o painel novo mandar as extensoes se recarregarem
    try { [System.IO.File]::WriteAllText((Join-Path $atuDir 'recarregar.txt'), [guid]::NewGuid().ToString('N'), $utf8) } catch { }
    $script:reiniciar = $true
}
function InstalarZip($bytes, [bool]$confirmado) {
    if (RotinaRodando) { return @{ ok = $false; msg = 'Tem uma rotina rodando (descritivos, etiquetas, baixa ou o ajudante de etiquetas). Espere terminar, feche o ajudante e tente de novo.' } }
    $zip = Join-Path $atuDir 'novo.zip'; $tmp = Join-Path $atuDir 'extraido'
    [System.IO.File]::WriteAllBytes($zip, $bytes)
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    try { Add-Type -AssemblyName System.IO.Compression.FileSystem -ErrorAction SilentlyContinue; [System.IO.Compression.ZipFile]::ExtractToDirectory($zip, $tmp) }
    catch { return @{ ok = $false; msg = 'Esse arquivo não é um zip válido.' } }
    $man = Get-ChildItem $tmp -Recurse -Filter manifest.json -File | Where-Object { $_.Directory.Name -eq 'extensao-central-hubii' } | Select-Object -First 1
    if (-not $man) { return @{ ok = $false; msg = 'Esse zip não é um pacote da Central Hubii (não achei a extensão dentro dele).' } }
    $raiz = $man.Directory.Parent.FullName
    if (-not (Test-Path (Join-Path $raiz 'painel-servidor.ps1'))) { return @{ ok = $false; msg = 'Esse zip tem só a extensão. Use o pacote completo (hubii-central-x.x.x.zip).' } }
    $nova = LerVersao $raiz; $atual = LerVersao $dir
    if (-not $nova) { return @{ ok = $false; msg = 'Não consegui ler a versão do pacote.' } }
    if ($atual -and $nova -lt $atual) { return @{ ok = $false; msg = "Esse pacote é a versão $nova, mais antiga que a instalada ($atual). Para voltar uma versao, use 'Voltar à versão anterior'." } }
    if ($atual -and $nova -eq $atual -and -not $confirmado) { return @{ ok = $false; confirmar = "A versão $nova já está instalada. Instalar de novo mesmo assim?" } }
    $copia = GuardarVersaoAtual
    try { CopiarPacote $raiz } catch { try { CopiarPacote $copia } catch { }; return @{ ok = $false; msg = 'Não consegui trocar os arquivos (algum arquivo em uso?). Nada mudou. Detalhe: ' + $_.Exception.Message } }
    try { Remove-Item $tmp -Recurse -Force; Remove-Item $zip -Force } catch { }
    PedirRecarregar
    return @{ ok = $true; versao = "$nova"; anterior = "$atual"; msg = "Versão $nova instalada. O painel vai reiniciar e as extensões vão se recarregar sozinhas." }
}
function VoltarVersao([bool]$confirmado) {
    if (RotinaRodando) { return @{ ok = $false; msg = 'Tem uma rotina rodando. Espere terminar e tente de novo.' } }
    $atual = LerVersao $dir
    $ult = Get-ChildItem $verDir -Directory -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Where-Object { (LerVersao $_.FullName) -ne $atual } | Select-Object -First 1
    if (-not $ult) { return @{ ok = $false; msg = 'Não há versão anterior guardada.' } }
    $v = LerVersao $ult.FullName
    if (-not $confirmado) { return @{ ok = $false; confirmar = "Voltar da versão $atual para a $v (guardada em " + $ult.LastWriteTime.ToString('dd/MM HH:mm') + ')? Seus dados não são mexidos.' } }
    [void](GuardarVersaoAtual)
    try { CopiarPacote $ult.FullName } catch { return @{ ok = $false; msg = 'Não consegui trocar os arquivos: ' + $_.Exception.Message } }
    PedirRecarregar
    return @{ ok = $true; versao = "$v"; msg = "Voltou para a versão $v. O painel vai reiniciar e as extensões vão se recarregar sozinhas." }
}
# ---------- atualizacao pela internet (versoes publicadas no GitHub)
# O endereco fica em atualizacao-online.txt (dono/repositorio). Vazio = desligado.
# No repositorio, versao.json diz qual e a ultima versao e onde esta o zip (pasta versoes/).
# So baixa; quem instala e o mesmo InstalarZip do botao "Instalar de um arquivo .zip" (mesmas conferencias).
$repoOnline = ''
try { $repoOnline = ([System.IO.File]::ReadAllText((Join-Path $dir 'atualizacao-online.txt'), $utf8)).Trim() } catch { }
if ($repoOnline -notmatch '^[A-Za-z0-9-]{1,39}/[A-Za-z0-9._-]{1,100}$') { $repoOnline = '' }
$rawBase = "https://raw.githubusercontent.com/$repoOnline/main/"
$online = @{ t = [datetime]::MinValue; r = $null }
function Web($url, $arquivo) {
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
    $p = @{ Uri = $url; UseBasicParsing = $true; TimeoutSec = 20; Headers = @{ 'User-Agent' = 'central-hubii'; 'Cache-Control' = 'no-cache' } }
    if ($arquivo) { $p.TimeoutSec = 180; $p.OutFile = $arquivo; Invoke-WebRequest @p | Out-Null; return }
    # le como texto UTF-8 (o Invoke-RestMethod do PowerShell 5.1 pode estragar os acentos)
    $r = Invoke-WebRequest @p
    $b = $r.RawContentStream.ToArray()
    return ([System.Text.Encoding]::UTF8.GetString($b).TrimStart([char]0xFEFF) | ConvertFrom-Json)
}
function BuscarOnline([bool]$forcar) {
    if (-not $repoOnline) { return @{ ok = $false; desligado = $true; msg = 'A atualização pela internet ainda não está ligada nesta versão.' } }
    if (-not $forcar -and $online.r -and ((Get-Date) - $online.t).TotalMinutes -lt 30) { return $online.r }
    $atual = LerVersao $dir
    try { $inf = Web ($rawBase + 'versao.json?t=' + [DateTimeOffset]::Now.ToUnixTimeSeconds()) $null }
    catch {
        $cod = 0; try { $cod = [int]$_.Exception.Response.StatusCode } catch { }
        if ($cod -eq 404) { $r = @{ ok = $false; msg = 'Ainda não há nenhuma versão publicada na internet.' } }
        else { $r = @{ ok = $false; msg = 'Não consegui falar com o GitHub (sem internet ou bloqueado nesta rede). Detalhe: ' + $_.Exception.Message } }
        $online.t = Get-Date; $online.r = $r; return $r
    }
    $nova = $null; try { $nova = [version]([string]$inf.versao) } catch { }
    $arq = [string]$inf.arquivo; $sha = ([string]$inf.sha256).ToLower()
    if (-not $nova -or $arq -notmatch '^versoes/hubii-central-[\d.]+\.zip$' -or $sha -notmatch '^[a-f0-9]{64}$') { $r = @{ ok = $false; msg = 'A versão publicada na internet está incompleta. Avise o Claude.' } }
    else {
        $txt = [string]$inf.novidades; if ($txt.Length -gt 3000) { $txt = $txt.Substring(0, 3000) + '...' }
        $data = ''; try { $data = ([datetime]$inf.data).ToLocalTime().ToString('dd/MM/yyyy HH:mm') } catch { }
        $r = @{ ok = $true; atual = "$atual"; nova = "$nova"; temNova = [bool]($atual -and $nova -gt $atual); novidades = $txt; data = $data; tamanho = [int64]$inf.tamanho; url = ($rawBase + $arq); sha = $sha }
    }
    $online.t = Get-Date; $online.r = $r; return $r
}
function InstalarOnline([bool]$confirmado) {
    if (RotinaRodando) { return @{ ok = $false; msg = 'Tem uma rotina rodando (descritivos, etiquetas, baixa ou o ajudante de etiquetas). Espere terminar, feche o ajudante e tente de novo.' } }
    $info = BuscarOnline $true
    if (-not $info.ok) { return $info }
    if (-not $info.temNova -and -not $confirmado) { return @{ ok = $false; confirmar = "A versão da internet ($($info.nova)) é a mesma que já está instalada. Instalar de novo mesmo assim?" } }
    if (-not $info.url.StartsWith($rawBase)) { return @{ ok = $false; msg = 'Endereço do pacote estranho; não baixei nada.' } }
    $arq = Join-Path $atuDir 'baixado.zip'
    try { [void](Web $info.url $arq) } catch { return @{ ok = $false; msg = 'Não consegui baixar o pacote. Nada mudou. Detalhe: ' + $_.Exception.Message } }
    $bytes = [System.IO.File]::ReadAllBytes($arq); Remove-Item $arq -Force -ErrorAction SilentlyContinue
    # confere a "impressao digital" (SHA-256) do pacote: se o arquivo chegou corrompido ou trocado, nao instala
    $esperado = $info.sha
    if (-not $esperado) { return @{ ok = $false; msg = 'O pacote da internet veio sem a conferência (SHA-256). Por segurança não instalei. Nada mudou.' } }
    $h = [System.Security.Cryptography.SHA256]::Create()
    $calc = ([System.BitConverter]::ToString($h.ComputeHash($bytes)) -replace '-', '').ToLower()
    if ($calc -ne $esperado) { return @{ ok = $false; msg = 'O pacote baixado não confere (pode ter chegado corrompido). Não instalei; nada mudou. Tente de novo mais tarde.' } }
    return (InstalarZip $bytes $true)
}
# ---------- planilha na nuvem (Google): envia o historico de pedidos para uma planilha e restaura dela
# Fica desligada ate a pessoa configurar (Ajuda e backup > Planilha na nuvem). Envia so numero do pedido, produtos,
# quantidades, horas e codigo BR (nada de nome, CPF, endereco ou valor). Config e estado ficam em %LOCALAPPDATA%\CentralHubii.
$nuvemArq = Join-Path $histDir 'nuvem.json'
$nuvemEstArq = Join-Path $histDir 'nuvem-estado.json'
$nuvemRx = '^https://script\.google\.com/(macros/s/[A-Za-z0-9_-]+|a/macros/[A-Za-z0-9.-]+/s/[A-Za-z0-9_-]+)/exec$'
$nuvem = @{ suja = $true; ultimaTentativa = (Get-Date); espera = 30; ok = $null; erro = ''; faltam = 0; ligada = $false }
function NuvemLerArq { try { if (Test-Path $nuvemArq) { return ([System.IO.File]::ReadAllText($nuvemArq, $utf8) | ConvertFrom-Json) } } catch { }; return $null }
function NuvemGravarCfg($c) { [System.IO.File]::WriteAllText($nuvemArq, ($c | ConvertTo-Json -Compress), $utf8) }
function NuvemChave {
    # a chave e criada uma vez; o script do Google leva a mesma (so quem tem a chave grava ou le)
    $c = NuvemLerArq
    if ($c -and ([string]$c.chave) -match '^[a-f0-9]{32}$') { return $c }
    $n = [pscustomobject]@{ url = ''; chave = [guid]::NewGuid().ToString('N'); loja = 'PF19 Américas' }
    NuvemGravarCfg $n; return $n
}
function NuvemCfg { $c = NuvemLerArq; if ($c -and ([string]$c.url) -match $nuvemRx -and ([string]$c.chave) -match '^[a-f0-9]{32}$') { return $c }; return $null }
function NuvemEstadoLer { try { if (Test-Path $nuvemEstArq) { return ([System.IO.File]::ReadAllText($nuvemEstArq, $utf8) | ConvertFrom-Json) } } catch { }; return [pscustomobject]@{ ultimoU = 0 } }
function NuvemEstadoGravar([int64]$u, [int64]$ev, [int64]$rec) { try { [System.IO.File]::WriteAllText($nuvemEstArq, (@{ ultimoU = $u; ultimoEv = $ev; ultimoRec = $rec } | ConvertTo-Json -Compress), $utf8) } catch { } }
function NuvemHttp($metodo, $url, [string]$corpo) {
    try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
    $p = @{ Uri = $url; UseBasicParsing = $true; TimeoutSec = 60; Method = $metodo; Headers = @{ 'User-Agent' = 'central-hubii' } }
    if ($metodo -eq 'Post') { $p.Body = [System.Text.Encoding]::UTF8.GetBytes($corpo); $p.ContentType = 'application/json; charset=utf-8' }
    $r = Invoke-WebRequest @p
    $txt = [System.Text.Encoding]::UTF8.GetString($r.RawContentStream.ToArray())
    try { return ($txt.TrimStart([char]0xFEFF) | ConvertFrom-Json) }
    catch { throw 'O Google não devolveu dados do script. Confira, na implantação do Apps Script, se "Quem pode acessar" está como "Qualquer pessoa".' }
}
function NuvemMsgErro($e) {
    $m = [string]$e
    if ($m -eq 'chave') { return 'A chave não bate. Copie o código do script de novo (o botão "Copiar código do script" já leva a chave certa), cole na planilha, salve e implante uma nova versão.' }
    if ($m -eq 'acao desconhecida') { return 'O script da planilha está desatualizado (falta a parte nova). Em Ajuda e backup > Planilha na nuvem, clique em "Copiar código do script", cole no Apps Script (apagando o que estiver lá), salve e faça Implementar > Gerir implementações > lápis > Versão: Nova versão > Implementar. O endereço continua o mesmo.' }
    return 'Não consegui falar com a planilha: ' + $m
}
function NuvemEnviar {
    $cfg = NuvemCfg
    if (-not $cfg) { return @{ ok = $false; msg = 'A planilha na nuvem ainda não foi configurada.' } }
    try {
        $est = NuvemEstadoLer; $ultU = [int64]$est.ultimoU; $ultEv = [int64]$est.ultimoEv; $ultRec = [int64]$est.ultimoRec
        $lista = New-Object System.Collections.ArrayList
        if (Test-Path $histArq) {
            foreach ($l in [System.IO.File]::ReadAllLines($histArq, $utf8)) {
                if (-not $l.StartsWith('{') -or -not $l.EndsWith('}')) { continue }
                if ($l -match '"u":(\d+)') { $u = [int64]$Matches[1] } else { continue }
                if ($u -gt $ultU) { [void]$lista.Add([pscustomobject]@{ u = $u; l = $l }) }
            }
        }
        $ord = @($lista | Sort-Object u)
        $enviados = 0; $i = 0; $lotes = 0
        while ($i -lt $ord.Count -and $lotes -lt 5) {
            $j = [Math]::Min($i + 99, $ord.Count - 1)
            while ($j + 1 -lt $ord.Count -and $ord[$j + 1].u -eq $ord[$j].u) { $j++ }   # nao corta no meio de registros com o mesmo horario
            $cab = (@{ acao = 'historico'; chave = [string]$cfg.chave; loja = [string]$cfg.loja; pc = [string]$NOME_PC } | ConvertTo-Json -Compress)
            $corpo = $cab.Substring(0, $cab.Length - 1) + ',"registros":[' + ((@($ord[$i..$j]) | ForEach-Object { $_.l }) -join ',') + ']}'
            $r = NuvemHttp 'Post' ([string]$cfg.url) $corpo
            if (-not $r.ok) { throw ([string]$r.erro) }
            $ultU = [int64]$ord[$j].u; NuvemEstadoGravar $ultU $ultEv $ultRec
            $enviados += ($j - $i + 1); $i = $j + 1; $lotes++
        }
        # eventos de desempenho (tempo poupado): mesmo esquema, com o ponteiro "ultimoEv"
        $levs = New-Object System.Collections.ArrayList
        if (Test-Path $evArq) {
            foreach ($l in [System.IO.File]::ReadAllLines($evArq, $utf8)) {
                if (-not $l.StartsWith('{') -or -not $l.EndsWith('}')) { continue }
                if ($l -match '"t":(\d+)') { $t = [int64]$Matches[1] } else { continue }
                if ($t -gt $ultEv) { [void]$levs.Add([pscustomobject]@{ t = $t; l = $l }) }
            }
        }
        $oe = @($levs | Sort-Object t)
        $baseJson = ''; try { if (Test-Path $baseArq) { $baseJson = ([System.IO.File]::ReadAllText($baseArq, $utf8)).Trim() } } catch { }
        $ie = 0; $enviadosEv = 0
        while ($ie -lt $oe.Count -and $lotes -lt 5) {
            $je = [Math]::Min($ie + 199, $oe.Count - 1)
            while ($je + 1 -lt $oe.Count -and $oe[$je + 1].t -eq $oe[$je].t) { $je++ }
            $cab = (@{ acao = 'eventos'; chave = [string]$cfg.chave; loja = [string]$cfg.loja; pc = [string]$NOME_PC } | ConvertTo-Json -Compress)
            $corpo = $cab.Substring(0, $cab.Length - 1) + $(if ($baseJson.StartsWith('{')) { ',"base":' + $baseJson } else { '' }) + ',"eventos":[' + ((@($oe[$ie..$je]) | ForEach-Object { $_.l }) -join ',') + ']}'
            $r = NuvemHttp 'Post' ([string]$cfg.url) $corpo
            if (-not $r.ok) { throw ([string]$r.erro) }
            $ultEv = [int64]$oe[$je].t; NuvemEstadoGravar $ultU $ultEv $ultRec
            $enviadosEv += ($je - $ie + 1); $ie = $je + 1; $lotes++
        }
        # relatorios de recusas do Hubii (um por colagem; a planilha troca o do mesmo periodo)
        $lrec = New-Object System.Collections.ArrayList
        if (Test-Path $recArq) {
            foreach ($l in [System.IO.File]::ReadAllLines($recArq, $utf8)) {
                if (-not $l.StartsWith('{') -or -not $l.EndsWith('}')) { continue }
                if ($l -match '^\{"t":(\d+),') { $t = [int64]$Matches[1] } else { continue }
                if ($t -gt $ultRec) { [void]$lrec.Add([pscustomobject]@{ t = $t; l = $l }) }
            }
        }
        $orec = @($lrec | Sort-Object t); $ir = 0
        while ($ir -lt $orec.Count -and $lotes -lt 5) {
            $cab = (@{ acao = 'recusas'; chave = [string]$cfg.chave; loja = [string]$cfg.loja; pc = [string]$NOME_PC } | ConvertTo-Json -Compress)
            $r = NuvemHttp 'Post' ([string]$cfg.url) ($cab.Substring(0, $cab.Length - 1) + ',"snap":' + $orec[$ir].l + '}')
            if (-not $r.ok) { throw ([string]$r.erro) }
            $ultRec = [int64]$orec[$ir].t; NuvemEstadoGravar $ultU $ultEv $ultRec
            $enviadosEv++; $ir++; $lotes++
        }
        $faltam = ($ord.Count - $i) + ($oe.Count - $ie) + ($orec.Count - $ir)
        $nuvem.ok = Get-Date; $nuvem.erro = ''; $nuvem.faltam = $faltam
        $tot = $enviados + $enviadosEv
        return @{ ok = $true; enviados = $tot; faltam = $faltam; msg = $(if ($tot) { "Enviado: $enviados pedido(s) e $enviadosEv registro(s) de desempenho" + $(if ($faltam) { "; faltam $faltam" } else { '.' }) } else { 'Tudo já estava na planilha.' }) }
    } catch {
        $m = NuvemMsgErro $_.Exception.Message; $nuvem.erro = $m
        return @{ ok = $false; msg = $m }
    }
}
function NuvemTique {
    # chamado a cada volta do servidor: envia o que for novo, no maximo a cada 5 minutos (20 s enquanto ainda faltar)
    if (-not $nuvem.suja -or -not $nuvem.ligada) { return }
    if (((Get-Date) - $nuvem.ultimaTentativa).TotalSeconds -lt $nuvem.espera) { return }
    $nuvem.ultimaTentativa = Get-Date
    $r = NuvemEnviar
    if ($r.ok) { if ($r.faltam -gt 0) { $nuvem.espera = 20 } else { $nuvem.suja = $false; $nuvem.espera = 300 } } else { $nuvem.espera = 600 }
}
function NuvemTestar {
    $cfg = NuvemCfg
    if (-not $cfg) { return @{ ok = $false; msg = 'Cole o endereço do script do Google (termina em /exec).' } }
    try {
        $r = NuvemHttp 'Get' (([string]$cfg.url) + '?chave=' + $cfg.chave + '&acao=testar') $null
        if (-not $r.ok) { throw ([string]$r.erro) }
        if ([int]$r.versao -lt 3) { return @{ ok = $true; aviso = $true; msg = 'Conectado à planilha "' + [string]$r.planilha + '", mas o script dela está desatualizado (falta a parte nova: desempenho, recusas e produtos por semana). Clique em "Copiar código do script", cole no Apps Script (apagando o que estiver lá), salve e faça Implementar > Gerir implementações > lápis > Versão: Nova versão > Implementar. O endereço continua o mesmo.' } }
        return @{ ok = $true; msg = 'Conectado à planilha "' + [string]$r.planilha + '".' }
    } catch { return @{ ok = $false; msg = (NuvemMsgErro $_.Exception.Message) } }
}
function NuvemSalvar([string]$entrada, [string]$loja) {
    # aceita o endereco do script ou o "codigo de conexao" (endereco#chave) copiado de outro computador
    $entrada = $entrada.Trim(); $chaveNova = ''
    if ($entrada.Contains('#')) { $pt = $entrada.Split('#'); $entrada = $pt[0].Trim(); $chaveNova = $pt[1].Trim().ToLower() }
    if ($entrada -notmatch $nuvemRx) { return @{ ok = $false; msg = 'Esse endereço não parece ser de um script do Google. Ele começa com https://script.google.com/ e termina com /exec.' } }
    if ($chaveNova -and $chaveNova -notmatch '^[a-f0-9]{32}$') { return @{ ok = $false; msg = 'A chave depois do # não parece certa (são 32 letras e números).' } }
    $c = NuvemChave; $c.url = $entrada
    if ($chaveNova) { $c.chave = $chaveNova }
    if ($loja.Trim()) { $c.loja = $loja.Trim().Substring(0, [Math]::Min(60, $loja.Trim().Length)) }
    NuvemGravarCfg $c; $nuvem.ligada = $true; $nuvem.suja = $true; $nuvem.espera = 0; $nuvem.erro = ''
    return (NuvemTestar)
}
function NuvemDesligar { $c = NuvemChave; $c.url = ''; NuvemGravarCfg $c; $nuvem.ligada = $false; $nuvem.erro = ''; return @{ ok = $true; msg = 'Planilha na nuvem desligada. Nada mais será enviado (o que já está na planilha continua lá).' } }
function NuvemRestaurar {
    $cfg = NuvemCfg
    if (-not $cfg) { return @{ ok = $false; msg = 'A planilha na nuvem ainda não foi configurada.' } }
    try {
        $loja = [uri]::EscapeDataString([string]$cfg.loja)
        $desde = 2; $pag = 0; $linhas = New-Object System.Collections.ArrayList; $maxU = [int64]0
        while ($desde -and $pag -lt 400) {
            $r = NuvemHttp 'Get' (([string]$cfg.url) + '?chave=' + $cfg.chave + '&acao=historico&desde=' + $desde + '&limite=200&loja=' + $loja) $null
            if (-not $r.ok) { throw ([string]$r.erro) }
            foreach ($x in @($r.registros)) {
                $t = [string]$x
                if (-not $t.StartsWith('{') -or -not $t.EndsWith('}') -or $t.Length -ge 20000 -or $t -match "[\r\n]" -or $t -notmatch '"id":"\d{5,9}"') { continue }
                $t = '{"fonte":"nuvem",' + $t.Substring(1)
                [void]$linhas.Add($t)
                if ($t -match '"u":(\d+)') { $maxU = [Math]::Max($maxU, [int64]$Matches[1]) }
            }
            $desde = $r.proximo; $pag++
        }
        if ($linhas.Count) { [System.IO.File]::AppendAllText($histArq, (($linhas -join "`n") + "`n"), $utf8) }
        # eventos de desempenho
        $desde = 2; $pag = 0; $evs = New-Object System.Collections.ArrayList; $maxEv = [int64]0
        while ($desde -and $pag -lt 400) {
            $r = NuvemHttp 'Get' (([string]$cfg.url) + '?chave=' + $cfg.chave + '&acao=eventos&desde=' + $desde + '&limite=300&loja=' + $loja) $null
            if (-not $r.ok) { throw ([string]$r.erro) }
            foreach ($x in @($r.registros)) {
                $t = [string]$x
                if (-not $t.StartsWith('{') -or -not $t.EndsWith('}') -or $t.Length -ge 3000 -or $t -match "[\r\n]" -or $t -notmatch '"_k":"ev_\d+_[a-z0-9]+"') { continue }
                [void]$evs.Add($t)
                if ($t -match '"t":(\d+)') { $maxEv = [Math]::Max($maxEv, [int64]$Matches[1]) }
            }
            $desde = $r.proximo; $pag++
        }
        if ($evs.Count) { [System.IO.File]::AppendAllText($evArq, (($evs -join "`n") + "`n"), $utf8) }
        # relatorios de recusas
        $desde = 0; $pag = 0; $recs = New-Object System.Collections.ArrayList; $maxRec = [int64]0
        while ($desde -ne $null -and $pag -lt 100) {
            $r = NuvemHttp 'Get' (([string]$cfg.url) + '?chave=' + $cfg.chave + '&acao=recusas&desde=' + $desde + '&limite=20&loja=' + $loja) $null
            if (-not $r.ok) { throw ([string]$r.erro) }
            foreach ($x in @($r.registros)) {
                $t = [string]$x
                if (-not $t.StartsWith('{') -or -not $t.EndsWith('}') -or $t.Length -ge 400000 -or $t -match "[\r\n]" -or $t -notmatch '^\{"t":\d+,"de":' -or $t -notmatch '"itens":\[') { continue }
                [void]$recs.Add($t)
                if ($t -match '^\{"t":(\d+),') { $maxRec = [Math]::Max($maxRec, [int64]$Matches[1]) }
            }
            $desde = $r.proximo; $pag++
        }
        if ($recs.Count) { [System.IO.File]::AppendAllText($recArq, (($recs -join "`n") + "`n"), $utf8) }
        # o que veio da planilha nao precisa voltar para ela
        $est = NuvemEstadoLer; NuvemEstadoGravar ([Math]::Max([int64]$est.ultimoU, $maxU)) ([Math]::Max([int64]$est.ultimoEv, $maxEv)) ([Math]::Max([int64]$est.ultimoRec, $maxRec))
        return @{ ok = $true; n = $linhas.Count; ev = $evs.Count; rec = $recs.Count; msg = "Restaurado da planilha: $($linhas.Count) pedido(s), $($evs.Count) registro(s) de desempenho e $($recs.Count) relatório(s) de recusas. Abra Histórico de pedidos, Compra contínua ou Desempenho para ver." }
    } catch { return @{ ok = $false; msg = (NuvemMsgErro $_.Exception.Message) } }
}
function NuvemResumo {
    $ok = ''; if ($nuvem.ok) { $ok = ([datetime]$nuvem.ok).ToString('HH:mm') }
    $c = NuvemLerArq
    return @{ ligada = [bool]$nuvem.ligada; ok = $ok; erro = [string]$nuvem.erro; faltam = [int]$nuvem.faltam; loja = $(if ($c) { [string]$c.loja } else { 'PF19 Américas' }); url = $(if ($c) { [string]$c.url } else { '' }); codigo = $(if ($c -and [string]$c.url) { [string]$c.url + '#' + [string]$c.chave } else { '' }) }
}
$nuvem.ligada = [bool](NuvemCfg)

function NovaOrdem($acao, $id, $seg) { if (-not $id) { $id = [guid]::NewGuid().ToString('N') }; [void]$ordens.Add(@{ id = $id; acao = $acao; t = Get-Date; seg = $seg; entregues = @{} }); return $id }
function JuntarArquivos($filtro, $prefixo) {
    # monta {"<fonte>": <conteudo do arquivo>, ...} sem reler o JSON (os arquivos ja sao JSON valido)
    $partes = @()
    foreach ($f in @(Get-ChildItem $filtro -File -ErrorAction SilentlyContinue)) {
        $nome = $f.BaseName; if ($prefixo) { $nome = $nome.Substring($prefixo.Length) }
        if ($nome -notmatch '^[a-z0-9]{3,20}$') { continue }
        $partes += ('"' + $nome + '":' + [System.IO.File]::ReadAllText($f.FullName, $utf8))
    }
    return ('{' + ($partes -join ',') + '}')
}

# ---------- estado guardado em memoria
$fontes = @{}          # cada Chrome com a extensao: id -> @{ t = data; json = texto }
$ordens = New-Object System.Collections.ArrayList   # pedidos de "parar" para a extensao
$pr = Join-Path $atuDir 'recarregar.txt'
if (Test-Path $pr) {
    # o painel acabou de ser atualizado: cada Chrome com a extensao se recarrega uma vez (ate 10 minutos)
    $rid = ([System.IO.File]::ReadAllText($pr, $utf8)).Trim(); Remove-Item $pr -Force -ErrorAction SilentlyContinue
    if ($rid -match '^[a-f0-9]{32}$') { [void]$ordens.Add(@{ id = $rid; acao = 'recarregar'; t = Get-Date; seg = 600; entregues = @{} }) }
}
$cache = @{ t = [datetime]::MinValue; imp = $null; proc = $null }

function VersaoPasta {
    try { return ((Get-Content -Raw -Encoding UTF8 (Join-Path $dir 'extensao-central-hubii/manifest.json')) | ConvertFrom-Json).version } catch { return '' }
}

function LerComputador {
    if (((Get-Date) - $cache.t).TotalSeconds -lt 6 -and $cache.imp) { return }
    $cfg = ImpCfg
    $imp = [ordered]@{ mp = 'desconhecido'; argox = 'desconhecido'; padrao = ''; descNome = $cfg.desc; etqNome = $cfg.etq; lista = @() }
    try {
        $l = @(ImpLista)
        $imp.lista = @($l | ForEach-Object { $_.Name })
        $d = $l | Where-Object { $_.Default } | Select-Object -First 1
        if ($d) { $imp.padrao = [string]$d.Name }
        $mp = $l | Where-Object { $_.Name -eq $cfg.desc } | Select-Object -First 1
        $imp.mp = if (-not $cfg.desc -or -not $mp) { 'ausente' } elseif ($mp.Offline) { 'offline' } else { 'ok' }
        $ax = if ($SO_LINUX) { $l | Where-Object { $_.Name -eq $cfg.etq } | Select-Object -First 1 } else { $l | Where-Object { $_.Name -like 'Argox*' } | Select-Object -First 1 }
        $imp.argox = if (-not $ax) { 'ausente' } elseif ($ax.Offline) { 'offline' } else { 'ok' }
    } catch { }
    $proc = [ordered]@{ ajudante = $false; chromeCentral = $false; chrome = $false }
    try {
        $ps = @(Processos)
        $proc.ajudante = (-not $SO_LINUX) -and [bool]($ps | Where-Object { $_.Name -match '^(pwsh|powershell)' -and $_.CommandLine -like '*ajudante-etiquetas*' })
        $proc.chromeCentral = [bool]($ps | Where-Object { $_.Name -notmatch '^(pwsh|powershell)' -and $_.CommandLine -like '*--user-data-dir=*CentralHubiiChrome*' })
        $proc.chrome = [bool]($ps | Where-Object { $_.Name -match '^(chrome|brave|chromium)' })
    } catch {
        try { $proc.chrome = [bool](Get-Process -Name chrome, brave -ErrorAction SilentlyContinue) } catch { }
    }
    $cache.imp = $imp; $cache.proc = $proc; $cache.t = Get-Date
}

function Responder($ctx, [int]$codigo, [string]$texto, [string]$tipo) {
    try {
        $b = [System.Text.Encoding]::UTF8.GetBytes($texto)
        $ctx.Response.StatusCode = $codigo
        $ctx.Response.ContentType = "$tipo; charset=utf-8"
        $ctx.Response.Headers.Add('Cache-Control', 'no-store')
        $ctx.Response.ContentLength64 = $b.Length
        $ctx.Response.OutputStream.Write($b, 0, $b.Length)
    } catch { }
    try { $ctx.Response.OutputStream.Close() } catch { }
}
function Json($o) { return ($o | ConvertTo-Json -Depth 6 -Compress) }

function Rodar($arquivo) {
    $p = Join-Path $dir $arquivo
    if (-not (Test-Path $p)) { return @{ ok = $false; msg = "Nao encontrei $arquivo na pasta da Central." } }
    Start-Process -FilePath $p -WorkingDirectory $dir
    return @{ ok = $true; msg = "Abrindo $arquivo..." }
}
# Coletar, Verificar e Baixa abrem no Chrome da Central (o mesmo das impressoes), que ja roda no "modo segundo plano".
# Assim o Chrome do pessoal nunca e fechado nem precisa ser reaberto.
$raizCentral = if ($SO_LINUX) { Join-Path $dadosBase 'CentralHubiiChrome' } else { Join-Path $env:LOCALAPPDATA 'CentralHubiiChrome' }
function ChromeCentral([string[]]$urls, [string]$oque, [bool]$aba) {
    if (-not (Test-Path $chrome)) { return @{ ok = $false; msg = 'Navegador nao encontrado (nem Chrome nem Brave).' } }
    if (-not (Test-Path (Join-Path (Join-Path $raizCentral 'Default') 'Preferences'))) { if ($SO_LINUX) { return (PrimeiraVezLinux) }; return @{ ok = $false; msg = 'O Chrome da Central ainda nao foi preparado neste computador. Clique uma vez em Imprimir descritivos (ele mostra o passo a passo da primeira vez) e depois tente de novo.' } }
    $aberto = $false
    $aberto = ChromeCentralAberto
    # as mesmas opcoes do Descritivos.bat (so valem quando o Chrome da Central e aberto agora; se ja estava aberto, ele ja tem)
    $args0 = @("--user-data-dir=`"$raizCentral`"", '--profile-directory=Default', '--kiosk-printing', '--disable-backgrounding-occluded-windows', '--disable-renderer-backgrounding', '--disable-background-timer-throttling', '--disable-features=CalculateNativeWinOcclusion', '--no-first-run', '--no-default-browser-check', '--hide-crash-restore-bubble')
    if ($aberto -and $aba) {
        # ja aberto: so uma aba nova na janela que esta em uso (sem abrir outra janela)
        foreach ($u in $urls) { Start-Process -FilePath $chrome -ArgumentList @("--user-data-dir=`"$raizCentral`"", '--profile-directory=Default', $u) }
        return @{ ok = $true; msg = "Abrindo $oque numa aba nova do Chrome da Central. Enquanto a rotina roda, fique nessa aba (a rotina pausa se a aba ficar escondida)." }
    }
    if ($SO_LINUX -and -not $aberto) { PrepararPerfilCentral }
    $n = 0
    foreach ($u in $urls) {
        if ($n -gt 0) { Start-Sleep -Seconds $(if ($aberto) { 1 } else { 3 }) }
        Start-Process -FilePath $chrome -ArgumentList ($args0 + @('--new-window', $u)); $n++
    }
    return @{ ok = $true; msg = "Abrindo $oque no Chrome da Central (o Chrome do pessoal nao e mexido). Se pedir login, entre uma vez: ele lembra." }
}

# ---------- Imprimir descritivos/etiquetas SEM reiniciar o Chrome da Central (2.27.0)
# Se o Chrome da Central ja esta aberto: troca a impressora padrao, liga o ajudante (etiquetas) e manda a extensao
# usar a aba do Hubii que ja esta aberta. So usa o .bat (que fecha e reabre o Chrome) se o Chrome nao estiver aberto
# ou se o usuario pedir "Reiniciar o Chrome".
function ImpressoraDoBat([string]$bat) {
    try { $m = [regex]::Match([System.IO.File]::ReadAllText((Join-Path $dir $bat)), 'set "IMPRESSORA=([^"]+)"'); if ($m.Success) { return $m.Groups[1].Value } } catch { }
    if ($bat -like 'Etiquetas*') { return 'Argox OS-214 plus series PPLA' } else { return 'MP-4200 TH' }
}
function MudarPadrao([string]$nome) {
    if ($SO_LINUX) {
        try { [void](Cups @('lpoptions', '-d', $nome)) } catch { }
        $cache.t = [datetime]::MinValue
        $d = ''; try { $d = [string](@(ImpLista | Where-Object { $_.Default })[0].Name) } catch { }
        return $d
    }
    try { & reg.exe add 'HKCU\Software\Microsoft\Windows NT\CurrentVersion\Windows' /v LegacyDefaultPrinterMode /t REG_DWORD /d 1 /f | Out-Null } catch { }
    $a = @('printui.dll,PrintUIEntry', '/y', '/n', "`"$nome`"")
    try { Start-Process -FilePath 'rundll32.exe' -ArgumentList $a -Wait -WindowStyle Hidden -ErrorAction Stop } catch { try { Start-Process -FilePath 'rundll32.exe' -ArgumentList $a -Wait } catch { } }
    $p = ''
    for ($i = 0; $i -lt 6; $i++) {
        Start-Sleep -Milliseconds 500
        try { $p = [string](@(Get-CimInstance Win32_Printer -ErrorAction Stop | Where-Object { $_.Default })[0].Name) } catch { }
        if ($p -eq $nome) { break }
    }
    $cache.t = [datetime]::MinValue
    return $p
}
function AjudanteLigado {
    if ($SO_LINUX) { return $false }  # no Linux nao ha ajudante: a etiqueta vai direto para o CUPS
    try { return [bool](@(Processos | Where-Object { $_.Name -match '^(pwsh|powershell)' -and $_.CommandLine -like '*ajudante-etiquetas*' }).Count) } catch { return $false }
}
function FonteCentral {
    # a extensao do Chrome da Central se identifica com "souCentral":true (marca gravada quando o Hubii abre com ?central=)
    $melhor = $null; $tm = [datetime]::MinValue
    foreach ($k in @($fontes.Keys)) { $f = $fontes[$k]; if (((Get-Date) - $f.t).TotalSeconds -lt 45 -and $f.json -match '"souCentral":true' -and $f.t -gt $tm) { $melhor = $k; $tm = $f.t } }
    return $melhor
}
# ---------- Linux: abrir/fechar o Chrome da Central e imprimir (2.28.0)
# Descritivos: o Chrome da Central imprime direto (--kiosk-printing) na impressora padrao do CUPS, que a Central deixa
# sempre como a de descritivo. Etiquetas: nao passam pelo Chrome; a extensao manda o PDF e o painel imprime com lp.
# Por isso no Linux nao tem ajudante nem troca de impressora entre descritivos e etiquetas.
$flagsCentral = @('--profile-directory=Default', '--kiosk-printing', '--disable-backgrounding-occluded-windows', '--disable-renderer-backgrounding', '--disable-background-timer-throttling', '--disable-features=CalculateNativeWinOcclusion', '--no-first-run', '--no-default-browser-check', '--hide-crash-restore-bubble', '--password-store=basic')
function PrimeiraVezLinux {
    if (-not (Test-Path $chrome)) { return @{ ok = $false; msg = 'Não encontrei o Google Chrome (nem Chromium/Brave) neste Linux. Instale o Chrome e tente de novo.' } }
    $ext = Join-Path $dir 'extensao-central-hubii'
    Start-Process -FilePath $chrome -ArgumentList @("--user-data-dir=`"$raizCentral`"", '--profile-directory=Default', '--no-first-run', '--no-default-browser-check', '--password-store=basic', '--new-window', 'https://hub.hubii.co/', 'chrome://extensions')
    return @{ ok = $true; msg = 'Primeira vez do Chrome da Central: siga os passos na janela.'; aviso = "Primeira vez do Chrome da Central neste computador. Abri um Chrome separado, só da Central. Faça nele, uma vez só:`n`n1. Na aba do Hubii, entre com o usuário e a senha.`n2. Na aba Extensões, ligue o Modo do desenvolvedor (canto de cima, à direita), clique em Carregar sem compactação e escolha a pasta:`n$ext`n3. Feche esse Chrome.`n4. Clique de novo em Imprimir descritivos." }
}
function FecharChromeCentral {
    $ps = @(Processos | Where-Object { $_.CommandLine -like '*--user-data-dir=*CentralHubiiChrome*' -and $_.Name -notmatch '^(pwsh|powershell)' })
    if (-not $ps.Count) { return $true }
    if ($SO_LINUX) {
        $pais = @($ps | Where-Object { $_.CommandLine -notmatch '--type=' }); if (-not $pais.Count) { $pais = $ps }
        foreach ($p in $pais) { try { & kill -TERM $p.ProcessId 2>$null } catch { } }
        for ($i = 0; $i -lt 16; $i++) { Start-Sleep -Milliseconds 500; if (-not (ChromeCentralAberto)) { return $true } }
        foreach ($p in @(Processos | Where-Object { $_.CommandLine -like '*--user-data-dir=*CentralHubiiChrome*' -and $_.Name -notmatch '^(pwsh|powershell)' })) { try { & kill -KILL $p.ProcessId 2>$null } catch { } }
        Start-Sleep -Seconds 1
        return (-not (ChromeCentralAberto))
    }
    return $false
}
function PrepararPerfilCentral {
    # com o Chrome da Central fechado: esquece a ultima impressora lembrada e libera os pop-ups do Hubii
    foreach ($sc in @(@('limpar-impressora-chrome.ps1', @{ Perfil = 'Default'; Raiz = $raizCentral }), @('liberar-popups-central.ps1', @{ Raiz = $raizCentral }))) {
        $f = Join-Path $dir $sc[0]; $pr = $sc[1]
        if (Test-Path $f) { try { & $f @pr | Out-Null } catch { } }
    }
}
function AbrirChromeCentralLinux([string]$url) {
    PrepararPerfilCentral
    Start-Process -FilePath $chrome -ArgumentList (@("--user-data-dir=`"$raizCentral`"") + $flagsCentral + @('--restore-last-session', '--new-window', $url))
}
function ImprimirLinux([string]$modo, $dados) {
    if (-not (Test-Path $chrome)) { return @{ ok = $false; msg = 'Não encontrei o Google Chrome (nem Chromium/Brave) neste Linux.' } }
    if (-not (Test-Path (Join-Path (Join-Path $raizCentral 'Default') 'Preferences'))) { return (PrimeiraVezLinux) }
    foreach ($k in @($fontes.Keys)) { $f = $fontes[$k]; if (((Get-Date) - $f.t).TotalSeconds -lt 30 -and $f.json -match '"rodando":true') { return @{ ok = $false; msg = 'Já tem uma rotina rodando no Hubii. Espere terminar (ou clique em Parar) e tente de novo.' } } }
    $cfg = ImpCfg; $nomes = @(); try { $nomes = @(ImpLista | ForEach-Object { $_.Name }) } catch { }
    if (-not $cfg.desc -or $nomes -notcontains $cfg.desc) { return @{ ok = $false; msg = 'Escolha a impressora de descritivo em Ajuda e backup > Impressoras (impressoras que o Linux conhece: ' + $(if ($nomes.Count) { $nomes -join ', ' } else { 'nenhuma' }) + ').' } }
    if ($modo -eq 'etiquetas' -and (-not $cfg.etq -or $nomes -notcontains $cfg.etq)) { return @{ ok = $false; msg = 'Escolha a impressora de etiqueta em Ajuda e backup > Impressoras. No Linux a etiqueta vai direto para ela (sem ajudante).' } }
    # a padrao do CUPS fica SEMPRE na de descritivo (o Chrome imprime nela); a etiqueta nao usa a padrao
    $p = MudarPadrao $cfg.desc
    if ($p -ne $cfg.desc) { return @{ ok = $false; msg = "Não consegui deixar $($cfg.desc) como impressora padrão (agora: $p). Nada foi aberto." } }
    $url = "https://hub.hubii.co/pedidos?central=$modo"
    $txt = if ($modo -eq 'etiquetas') { "Etiquetas vão direto para $($cfg.etq)." } else { "$($cfg.desc) como padrão." }
    $aberto = ChromeCentralAberto
    if ($aberto -and $dados -and $dados.reiniciar) {
        if (-not (FecharChromeCentral)) { return @{ ok = $false; msg = 'Não consegui fechar o Chrome da Central. Feche-o à mão e tente de novo.' } }
        $aberto = $false
    }
    if (-not $aberto) { AbrirChromeCentralLinux $url; return @{ ok = $true; msg = "$txt Abrindo o Hubii no Chrome da Central." } }
    $fc = FonteCentral
    if ($fc) {
        [void]$ordens.Add(@{ id = [guid]::NewGuid().ToString('N'); acao = 'iniciar'; modo = $modo; para = $fc; t = Get-Date; seg = 40; entregues = @{} })
        return @{ ok = $true; msg = "$txt Usando a aba do Hubii que já está aberta no Chrome da Central; começa em alguns segundos." }
    }
    Start-Process -FilePath $chrome -ArgumentList @("--user-data-dir=`"$raizCentral`"", '--profile-directory=Default', $url)
    return @{ ok = $true; msg = "$txt Abrindo o Hubii numa aba do Chrome da Central. Das próximas vezes ele reaproveita a aba." }
}
function ImprimirDireto([string]$modo, $dados) {
    if ($SO_LINUX) { return (ImprimirLinux $modo $dados) }
    $bat = if ($modo -eq 'etiquetas') { 'Etiquetas.bat' } else { 'Descritivos.bat' }
    if ($dados -and $dados.reiniciar) { return (Rodar $bat) }
    $aberto = $false
    $aberto = ChromeCentralAberto
    if (-not $aberto -or -not (Test-Path $chrome)) { return (Rodar $bat) }
    foreach ($k in @($fontes.Keys)) { $f = $fontes[$k]; if (((Get-Date) - $f.t).TotalSeconds -lt 30 -and $f.json -match '"rodando":true') { return @{ ok = $false; msg = 'Já tem uma rotina rodando no Hubii. Espere terminar (ou clique em Parar) e tente de novo.' } } }
    $ajud = AjudanteLigado
    if ($modo -eq 'descritivos' -and $ajud) { return @{ ok = $false; msg = 'O ajudante das etiquetas está ligado. Feche a janela dele (a MP volta a ser a padrão) e clique de novo em Imprimir descritivos.' } }
    $imp = ImpressoraDoBat $bat
    $p = MudarPadrao $imp
    if ($p -ne $imp) { return @{ ok = $false; msg = "Não consegui deixar $imp como impressora padrão (agora: $p). Nada foi aberto. Tente 'Reiniciar o Chrome' ou o botão Voltar a MP-4200." } }
    $txtAj = ''
    if ($modo -eq 'etiquetas') {
        if ($ajud) { $txtAj = ' O ajudante já estava ligado.' }
        else {
            $aj = Join-Path $dir 'ajudante-etiquetas.ps1'
            if (-not (Test-Path $aj)) { return @{ ok = $false; msg = 'Não encontrei ajudante-etiquetas.ps1 na pasta da Central.' } }
            Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$aj`"", '-ImpressoraPadrao', '"MP-4200 TH"') -WorkingDirectory $dir
            $txtAj = ' Ajudante ligado (ao fechar a janela dele, a MP volta a ser a padrão).'
        }
    }
    $url = "https://hub.hubii.co/pedidos?central=$modo"
    $fc = FonteCentral
    if ($fc) {
        [void]$ordens.Add(@{ id = [guid]::NewGuid().ToString('N'); acao = 'iniciar'; modo = $modo; para = $fc; t = Get-Date; seg = 40; entregues = @{} })
        return @{ ok = $true; msg = "$imp como padrão.$txtAj Usando a aba do Hubii que já está aberta no Chrome da Central (sem reiniciar); começa em alguns segundos." }
    }
    Start-Process -FilePath $chrome -ArgumentList @("--user-data-dir=`"$raizCentral`"", '--profile-directory=Default', $url)
    return @{ ok = $true; msg = "$imp como padrão.$txtAj Abrindo o Hubii numa aba do Chrome da Central (sem reiniciar). Das próximas vezes ele reaproveita a aba." }
}

function Acao($a, [bool]$confirmado, $dados) {
    switch ($a) {
        'impressoras'   { return (ImpSalvar $dados) }
        'impteste'      { return (ImpTeste ([string]$dados.qual)) }
        'descritivos' { return (ImprimirDireto 'descritivos' $dados) }
        'etiquetas'   { return (ImprimirDireto 'etiquetas' $dados) }
        'reimprimir'  { if ($SO_LINUX) { return (ImprimirLinux 'reimprimir' $dados) }; return (Rodar 'Reimprimir-Descritivos.bat') }
        'voltarmp'    { $cache.t = [datetime]::MinValue; if ($SO_LINUX) { $c = ImpCfg; if (-not $c.desc) { return @{ ok = $false; msg = 'Escolha a impressora de descritivo em Ajuda e backup > Impressoras.' } }; $p = MudarPadrao $c.desc; return @{ ok = ($p -eq $c.desc); msg = $(if ($p -eq $c.desc) { "$p é a impressora padrão." } else { "Não consegui trocar (padrão agora: $p)." }) } }; return (Rodar 'Voltar-MP.bat') }
        'centralantiga' { if ($SO_LINUX) { return @{ ok = $false; msg = 'A Central antiga só existe no Windows.' } }; return (Rodar 'Central-antiga.bat') }
        'verificar'   { return (ChromeCentral @('https://hub.hubii.co/pedidos', 'https://onehub.onepet.com.br/onehub') 'o Hubii e o OneHub (uma janela cada)') }
        'coletar'     { return (ChromeCentral @($urlPendencias + '&central=coletar') 'as Pendencias do OnePet' $true) }
        'baixa'       { return (ChromeCentral @($urlPendencias) 'as Pendencias do OnePet (Baixa Hubii)') }
        'extensoes'   { if ($SO_LINUX) { if (Test-Path $chrome) { Start-Process -FilePath $chrome -ArgumentList @("--user-data-dir=`"$raizCentral`"", '--profile-directory=Default', '--new-window', 'chrome://extensions') }; return @{ ok = $true; msg = 'Abrindo as extensões do Chrome da Central...' } }; if (Test-Path $chrome) { Start-Process -FilePath $chrome -ArgumentList @("--profile-directory=`"$perfil`"", '--new-window', 'chrome://extensions') }; return @{ ok = $true; msg = 'Abrindo as extensoes do Chrome...' } }
        'abrirpedido' {
            $id = [string]$dados.id
            if (-not ($id -match '^\d{5,9}$')) { return @{ ok = $false; msg = 'Numero de pedido invalido.' } }
            if (-not (Test-Path $chrome)) { return @{ ok = $false; msg = 'Chrome nao encontrado.' } }
            if ($SO_LINUX) { Start-Process -FilePath $chrome -ArgumentList @("--user-data-dir=`"$raizCentral`"", '--profile-directory=Default', "https://hub.hubii.co/pedidos?search=$id") }
            else { Start-Process -FilePath $chrome -ArgumentList @("--profile-directory=`"$perfil`"", "https://hub.hubii.co/pedidos?search=$id") }
            return @{ ok = $true; msg = "Abrindo o pedido $id no Hubii (Chrome)..." }
        }
        'voltarversao' { return (VoltarVersao $confirmado) }
        'nuvemsalvar'    { return (NuvemSalvar ([string]$dados.url) ([string]$dados.loja)) }
        'nuvemtestar'    { return (NuvemTestar) }
        'nuvemenviar'    { $nuvem.suja = $true; return (NuvemEnviar) }
        'nuvemrestaurar' { return (NuvemRestaurar) }
        'nuvemdesligar'  { return (NuvemDesligar) }
        'instalaronline' { return (InstalarOnline $confirmado) }
        'backup'      { $id = NovaOrdem 'backup' $null 90; return @{ ok = $true; id = $id; msg = 'Pedindo os dados a cada Chrome com a extensao...' } }
        'parar'       { [void]$ordens.Add(@{ id = [guid]::NewGuid().ToString('N'); acao = 'parar'; t = Get-Date; entregues = @{} }); return @{ ok = $true; msg = 'Pedido de parada enviado. A rotina termina o pedido atual e para.' } }
        default       { return @{ ok = $false; msg = 'Acao desconhecida.' } }
    }
}

# ---------- atender os pedidos da pagina e da extensao
$ligado = $true
while ($ligado -and $srv.IsListening) {
    try { NuvemTique } catch { }
    try { $ctx = $srv.GetContext() } catch { break }
    $req = $ctx.Request
    $rota = $req.Url.AbsolutePath
    try {
        if ($req.HttpMethod -eq 'GET') {
            if ($rota -eq '/' -or $rota -eq '/index.html') {
                $html = Get-Content -Raw -Encoding UTF8 (Join-Path $dir 'painel.html')
                Responder $ctx 200 $html 'text/html'
            }
            elseif ($rota -eq '/api/historico') {
                $txt = ''
                if (Test-Path $histArq) { $txt = [System.IO.File]::ReadAllText($histArq, $utf8) }
                Responder $ctx 200 $txt 'text/plain'
            }
            elseif ($rota -eq '/ext/planilha.js') {
                $js = [System.IO.File]::ReadAllText((Join-Path $dir 'extensao-central-hubii/planilha.js'), $utf8)
                Responder $ctx 200 $js 'application/javascript'
            }
            elseif ($rota -eq '/api/pend') {
                Responder $ctx 200 (JuntarArquivos (Join-Path $pendDir 'pend-*.json') 'pend-') 'application/json'
            }
            elseif ($rota -eq '/api/backup-partes') {
                $bid = [string]$req.QueryString['id']
                if ($bid -notmatch '^[a-f0-9]{32}$') { Responder $ctx 400 'id invalido' 'text/plain'; continue }
                Responder $ctx 200 (JuntarArquivos (Join-Path $bkDir "parte-$bid-*.json") "parte-$bid-") 'application/json'
            }
            elseif ($rota -eq '/api/restaurar-dados') {
                $rid = [string]$req.QueryString['id']; $p = Join-Path $bkDir "restaurar-$rid.json"
                if ($rid -notmatch '^[a-f0-9]{32}$' -or -not (Test-Path $p)) { Responder $ctx 404 'nao encontrado' 'text/plain'; continue }
                Responder $ctx 200 ([System.IO.File]::ReadAllText($p, $utf8)) 'application/json'
            }
            elseif ($rota -eq '/api/restaurar-status') {
                $rid = [string]$req.QueryString['id']; $r = @{}
                if ($restResult.ContainsKey($rid)) { $r = $restResult[$rid] }
                Responder $ctx 200 (Json @{ fontes = $r }) 'application/json'
            }
            elseif ($rota -eq '/manifest.webmanifest') {
                $m = '{"name":"Central Hubii","short_name":"Central Hubii","start_url":"/","display":"standalone","background_color":"#1B1F48","theme_color":"#1B1F48","icons":[{"src":"/logos/central-192.png","sizes":"192x192","type":"image/png"},{"src":"/logos/central-512.png","sizes":"512x512","type":"image/png"}]}'
                Responder $ctx 200 $m 'application/manifest+json'
            }
            elseif ($rota -eq '/api/online') { Responder $ctx 200 (Json (BuscarOnline ($req.QueryString['forcar'] -eq '1'))) 'application/json' }
            elseif ($rota -eq '/api/eventos') {
                $txt = ''; if (Test-Path $evArq) { $txt = [System.IO.File]::ReadAllText($evArq, $utf8) }
                Responder $ctx 200 $txt 'text/plain'
            }
            elseif ($rota -eq '/api/recusas') {
                $txt = ''; if (Test-Path $recArq) { $txt = [System.IO.File]::ReadAllText($recArq, $utf8) }
                Responder $ctx 200 $txt 'text/plain'
            }
            elseif ($rota -eq '/ext/registro.js') {
                $js = [System.IO.File]::ReadAllText((Join-Path (Join-Path $dir 'extensao-central-hubii') 'registro.js'), $utf8)
                Responder $ctx 200 $js 'application/javascript'
            }
            elseif ($rota -eq '/api/nuvem') { Responder $ctx 200 (Json (NuvemResumo)) 'application/json' }
            elseif ($rota -eq '/api/nuvem-script') {
                $pg = Join-Path (Join-Path $dir 'nuvem') 'central-planilha.gs'
                if (-not (Test-Path $pg)) { Responder $ctx 404 'script nao encontrado' 'text/plain'; continue }
                $ch = NuvemChave
                Responder $ctx 200 (([System.IO.File]::ReadAllText($pg, $utf8)).Replace('__CHAVE__', [string]$ch.chave)) 'text/plain'
            }
            elseif ($rota -eq '/api/novidades') {
                $pn = Join-Path $dir 'novidades.json'
                if (Test-Path $pn) { Responder $ctx 200 ([System.IO.File]::ReadAllText($pn, $utf8)) 'application/json' } else { Responder $ctx 200 '{"versoes":[],"anteriores":[]}' 'application/json' }
            }
            elseif ($rota -eq '/api/impressoras') {
                $c = ImpCfg; $l = @(); try { $l = @(ImpLista | ForEach-Object { @{ nome = $_.Name; padrao = $_.Default; offline = $_.Offline } }) } catch { }
                Responder $ctx 200 (Json @{ sistema = $(if ($SO_LINUX) { 'linux' } else { 'windows' }); desc = $c.desc; etq = $c.etq; opcEtq = $c.opcEtq; lista = @($l) }) 'application/json'
            }
            elseif ($rota -eq '/api/ping') { Responder $ctx 200 '{"app":"central-hubii"}' 'application/json' }
            elseif ($rota -eq '/api/estado') {
                LerComputador
                $agora = Get-Date
                $lista = @()
                foreach ($k in @($fontes.Keys)) {
                    $f = $fontes[$k]; $idade = [int]($agora - $f.t).TotalSeconds
                    if ($idade -gt 3600) { $fontes.Remove($k); continue }
                    $lista += ('{"idade":' + $idade + ',"d":' + $f.json + '}')
                }
                $o = [ordered]@{ app = 'central-hubii'; sistema = $(if ($SO_LINUX) { 'linux' } else { 'windows' }); hora = $agora.ToString('HH:mm:ss'); data = $agora.ToString('dd/MM/yyyy'); pc = $NOME_PC; versaoPasta = (VersaoPasta); impressoras = $cache.imp; processos = $cache.proc; nuvem = (NuvemResumo) }
                $j = Json $o
                $j = $j.Substring(0, $j.Length - 1) + ',"fontes":[' + ($lista -join ',') + ']}'
                Responder $ctx 200 $j 'application/json'
            }
            elseif ($rota -match '^/logos/([a-z0-9\-]+\.png)$') {
                $p = Join-Path $dir ('logos/' + $Matches[1])
                if (Test-Path $p) {
                    $b = [System.IO.File]::ReadAllBytes($p)
                    $ctx.Response.ContentType = 'image/png'; $ctx.Response.ContentLength64 = $b.Length
                    $ctx.Response.OutputStream.Write($b, 0, $b.Length); $ctx.Response.OutputStream.Close()
                } else { Responder $ctx 404 'nao encontrado' 'text/plain' }
            }
            else { Responder $ctx 404 'nao encontrado' 'text/plain' }
            continue
        }
        if ($req.HttpMethod -ne 'POST') { Responder $ctx 405 'metodo nao permitido' 'text/plain'; continue }
        # So aceita pedidos da propria pagina do painel e da extensao (cabecalho proprio: outros sites nao conseguem enviar).
        if ($req.Headers['X-Central'] -ne '1') { Responder $ctx 403 'proibido' 'text/plain'; continue }
        if ($rota -eq '/api/atualizar') {
            if ($req.ContentLength64 -gt 100MB) { Responder $ctx 413 'grande demais' 'text/plain'; continue }
            $ms = New-Object System.IO.MemoryStream; $req.InputStream.CopyTo($ms)
            $r = InstalarZip $ms.ToArray() ($req.QueryString['confirmado'] -eq '1')
            Responder $ctx 200 (Json $r) 'application/json'
            if ($reiniciar) { break }
            continue
        }
        $leitor = New-Object System.IO.StreamReader($req.InputStream, [System.Text.Encoding]::UTF8)
        $corpo = $leitor.ReadToEnd(); $leitor.Close()
        $limite = 6MB; if ($rota -match '^/api/(backup-ext|restaurar|restaurar-hist)$') { $limite = 80MB }
        if ($corpo.Length -gt $limite) { Responder $ctx 413 'grande demais' 'text/plain'; continue }

        # ---- rotas que recebem arquivos grandes: nao passam pelo leitor de JSON do PowerShell
        if ($rota -eq '/api/backup-ext') {
            $cab = $corpo.Substring(0, [Math]::Min(300, $corpo.Length))
            if (-not ($cab -match '"id":"([a-f0-9]{32})"' )) { Responder $ctx 400 'id invalido' 'text/plain'; continue }; $bid = $Matches[1]
            if (-not ($cab -match '"fonte":"([a-z0-9]{3,20})"')) { Responder $ctx 400 'fonte invalida' 'text/plain'; continue }; $bf = $Matches[1]
            [System.IO.File]::WriteAllText((Join-Path $bkDir "parte-$bid-$bf.json"), $corpo, $utf8)
            Responder $ctx 200 '{"ok":true}' 'application/json'; continue
        }
        if ($rota -eq '/api/recusas') {
            $c = $corpo.Trim()
            if (-not $c.StartsWith('{') -or -not $c.EndsWith('}') -or $c.Length -gt 400000 -or $c -match "[\r\n]" -or $c -notmatch '^\{"t":\d+,"de":' -or $c -notmatch '"itens":\[') { Responder $ctx 400 'recusas invalidas' 'text/plain'; continue }
            [System.IO.File]::AppendAllText($recArq, $c + "`n", $utf8); $nuvem.suja = $true
            Responder $ctx 200 '{"ok":true}' 'application/json'; continue
        }
        if ($rota -eq '/api/restaurar') {
            if (-not $corpo.TrimStart().StartsWith('{')) { Responder $ctx 400 'arquivo invalido' 'text/plain'; continue }
            $rid = [guid]::NewGuid().ToString('N')
            [System.IO.File]::WriteAllText((Join-Path $bkDir "restaurar-$rid.json"), $corpo, $utf8)
            $restResult[$rid] = @{}
            [void](NovaOrdem 'restaurar' $rid 120)
            Responder $ctx 200 (Json @{ ok = $true; id = $rid }) 'application/json'; continue
        }
        if ($rota -eq '/api/restaurar-hist') {
            $boas = @($corpo -split "`n" | Where-Object { $_.StartsWith('{') -and $_.TrimEnd().EndsWith('}') -and $_.Length -lt 20000 -and $_ -match '"id":"\d{5,9}"' } | ForEach-Object { $_.TrimEnd() })
            if ($boas.Count) { [System.IO.File]::AppendAllText($histArq, (($boas -join "`n") + "`n"), $utf8) }
            Responder $ctx 200 (Json @{ ok = $true; n = $boas.Count }) 'application/json'; continue
        }

        $dados = $null; try { $dados = $corpo | ConvertFrom-Json } catch { }

        if ($rota -eq '/api/ext') {
            $id = [string]$dados.fonte
            if (-not ($id -match '^[a-z0-9]{3,20}$')) { Responder $ctx 400 'fonte invalida' 'text/plain'; continue }
            $histOk = $false; $pendOk = $false; $enxugar = $false
            if ($dados.hist -and @($dados.hist).Count) {
                $boas = @(@($dados.hist) | Where-Object { $_ -is [string] -and $_.StartsWith('{') -and $_.EndsWith('}') -and $_.Length -lt 20000 -and $_ -notmatch "[\r\n]" -and $_ -match '"id":"\d{5,9}"' })
                try { if ($boas.Count) { [System.IO.File]::AppendAllText($histArq, (($boas -join "`n") + "`n"), $utf8); $nuvem.suja = $true }; $histOk = $true } catch { $histOk = $false }
                $dados.hist = @(); $enxugar = $true
            }
            $evOk = $false
            if ($dados.eventos -and @($dados.eventos).Count) {
                $boasEv = @(@($dados.eventos) | Where-Object { $_ -is [string] -and $_.StartsWith('{') -and $_.EndsWith('}') -and $_.Length -lt 3000 -and $_ -notmatch "[\r\n]" -and $_ -match '"_k":"ev_\d+_[a-z0-9]+"' })
                try { if ($boasEv.Count) { [System.IO.File]::AppendAllText($evArq, (($boasEv -join "`n") + "`n"), $utf8); $nuvem.suja = $true }; $evOk = $true } catch { $evOk = $false }
                $dados.eventos = @(); $enxugar = $true
            }
            if ($dados.base) { try { $bj = ($dados.base | ConvertTo-Json -Compress); if ($bj -ne $script:baseTxt) { [System.IO.File]::WriteAllText($baseArq, $bj, $utf8); $script:baseTxt = $bj } } catch { } }
            if ($dados.pendDados) {
                try { [System.IO.File]::WriteAllText((Join-Path $pendDir "pend-$id.json"), ($dados.pendDados | ConvertTo-Json -Depth 6 -Compress), $utf8); $pendOk = $true } catch { }
                $dados.pendDados = $null; $enxugar = $true
            }
            # o painel nao precisa guardar listas grandes na memoria: tira do corpo antes de guardar o estado do Chrome
            if ($enxugar) { $corpo = ($dados | ConvertTo-Json -Depth 8 -Compress) }
            $fontes[$id] = @{ t = Get-Date; json = $corpo }
            $agora = Get-Date; $entregar = @()
            foreach ($o in @($ordens)) {
                $ttl = 40; if ($o.seg) { $ttl = $o.seg }
                if (($agora - $o.t).TotalSeconds -gt $ttl) { $ordens.Remove($o); continue }
                if ($o.para -and $o.para -ne $id) { continue }
                if (-not $o.entregues.ContainsKey($id)) { $o.entregues[$id] = $true; $entregar += @{ id = $o.id; acao = $o.acao; modo = $o.modo } }
            }
            $ic = ImpCfg
            Responder $ctx 200 (Json @{ ok = $true; histOk = $histOk; pendOk = $pendOk; evOk = $evOk; ordens = @($entregar); sistema = $(if ($SO_LINUX) { 'linux' } else { 'windows' }); imps = @{ desc = $ic.desc; etq = $ic.etq } }) 'application/json'
        }
        elseif ($rota -eq '/api/imprimir') {
            Responder $ctx 200 (Json (ImprimirPdf ([string]$dados.tipo) ([string]$dados.pedido) ([string]$dados.pdf))) 'application/json'
        }
        elseif ($rota -eq '/api/restaurar-ok') {
            $rid = [string]$dados.id
            if ($restResult.ContainsKey($rid)) { $restResult[$rid][[string]$dados.fonte] = [int]$dados.n }
            Responder $ctx 200 '{"ok":true}' 'application/json'
        }
        elseif ($rota -eq '/api/acao') {
            $a = [string]$dados.acao
            if ($a -eq 'desligar') { Responder $ctx 200 (Json @{ ok = $true; msg = 'Painel desligado.' }) 'application/json'; $ligado = $false; continue }
            $r = Acao $a ([bool]$dados.confirmado) $dados
            Responder $ctx 200 (Json $r) 'application/json'
            if ($reiniciar) { break }
        }
        else { Responder $ctx 404 'nao encontrado' 'text/plain' }
    } catch {
        Responder $ctx 500 (Json @{ ok = $false; msg = ('Erro no painel: ' + $_.Exception.Message) }) 'application/json'
    }
}
try { $srv.Stop(); $srv.Close() } catch { }
if ($reiniciar) {
    # liga o painel novo (com os arquivos novos) e fecha este
    $exe = (Get-Process -Id $PID).Path
    $argsNovo = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + (Join-Path $dir 'painel-servidor.ps1') + '"'), '-SemJanela', '-Reinicio')
    try { Start-Process -FilePath $exe -WindowStyle Minimized -ArgumentList $argsNovo -ErrorAction Stop } catch { Start-Process -FilePath $exe -ArgumentList $argsNovo }
}

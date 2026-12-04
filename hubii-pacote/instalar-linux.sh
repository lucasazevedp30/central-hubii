#!/bin/bash
# Instala a Central Hubii neste Linux (uma vez so; nao precisa de senha de administrador).
#  1. copia a Central para ~/CentralHubii (pasta fixa: a extensao do Chrome sempre carrega dela)
#  2. baixa um PowerShell portatil (so se o Linux nao tiver o pwsh), em ~/.local/share/CentralHubii/pwsh
#  3. cria o atalho "Central Hubii" no menu de aplicativos e na area de trabalho
#  4. mostra o que encontrou (Linux, Chrome, impressoras)
# Como rodar: abra o Terminal nesta pasta e digite:  bash instalar-linux.sh
set -u
ORIGEM="$(cd "$(dirname "$0")" && pwd)"
DESTINO="$HOME/CentralHubii"
DADOS="${XDG_DATA_HOME:-$HOME/.local/share}/CentralHubii"
PWSH_VER="7.4.6"

echo
echo "=== CENTRAL HUBII: INSTALAR NO LINUX ==="
echo

# ---------- 1. pasta fixa
if [ ! -f "$ORIGEM/painel-servidor.ps1" ] || [ ! -d "$ORIGEM/extensao-central-hubii" ]; then
  echo "Rode este arquivo de dentro da pasta hubii-pacote (a que tem painel-servidor.ps1)."
  exit 1
fi
if [ "$ORIGEM" != "$DESTINO" ]; then
  echo "[1/4] Copiando a Central para $DESTINO ..."
  mkdir -p "$DESTINO"
  cp -a "$ORIGEM/." "$DESTINO/"
else
  echo "[1/4] A Central ja esta em $DESTINO."
fi
chmod +x "$DESTINO"/*.sh 2>/dev/null
mkdir -p "$DADOS"

# ---------- 2. PowerShell
PWSH="$(command -v pwsh 2>/dev/null || true)"
if [ -n "$PWSH" ]; then
  echo "[2/4] PowerShell ja instalado: $PWSH"
elif [ -x "$DADOS/pwsh/pwsh" ]; then
  echo "[2/4] PowerShell portatil ja baixado."
else
  case "$(uname -m)" in
    x86_64|amd64) ARQ=x64 ;;
    aarch64|arm64) ARQ=arm64 ;;
    armv7l) ARQ=arm32 ;;
    *) echo "Processador nao suportado: $(uname -m)"; exit 1 ;;
  esac
  URL="https://github.com/PowerShell/PowerShell/releases/download/v$PWSH_VER/powershell-$PWSH_VER-linux-$ARQ.tar.gz"
  echo "[2/4] Baixando o PowerShell portatil ($PWSH_VER, ~70 MB). Pode levar alguns minutos..."
  TMP="$DADOS/pwsh.tar.gz"
  if command -v curl >/dev/null 2>&1; then curl -fL --retry 3 -# -o "$TMP" "$URL"
  elif command -v wget >/dev/null 2>&1; then wget -O "$TMP" "$URL"
  else echo "Nao achei curl nem wget para baixar. Peca para instalar o curl."; exit 1; fi
  if [ ! -s "$TMP" ]; then echo "O download falhou. Confira a internet e rode de novo."; exit 1; fi
  rm -rf "$DADOS/pwsh"; mkdir -p "$DADOS/pwsh"
  tar -xzf "$TMP" -C "$DADOS/pwsh" && rm -f "$TMP"
  chmod +x "$DADOS/pwsh/pwsh"
  if ! DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1 "$DADOS/pwsh/pwsh" -NoProfile -Command 'exit 0'; then
    echo "O PowerShell baixado nao abriu neste Linux. Me envie um print desta janela."; exit 1
  fi
  echo "    PowerShell pronto."
fi

# ---------- 3. atalhos
echo "[3/4] Criando o atalho Central Hubii..."
APPS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
mkdir -p "$APPS"
cat > "$APPS/central-hubii.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Central Hubii
Comment=Painel da Central Hubii (Pet Fun)
Exec="$DESTINO/central-hubii.sh"
Icon=$DESTINO/logos/central-512.png
Terminal=false
Categories=Office;
StartupWMClass=CentralHubii
EOF
chmod +x "$APPS/central-hubii.desktop"
MESA="$(xdg-user-dir DESKTOP 2>/dev/null || true)"
[ -z "$MESA" ] && MESA="$HOME/Desktop"
if [ -d "$MESA" ]; then
  cp -f "$APPS/central-hubii.desktop" "$MESA/central-hubii.desktop"
  chmod +x "$MESA/central-hubii.desktop"
  command -v gio >/dev/null 2>&1 && gio set "$MESA/central-hubii.desktop" metadata::trusted true 2>/dev/null
  echo "    Atalho no menu de aplicativos e na area de trabalho."
else
  echo "    Atalho no menu de aplicativos (procure por Central Hubii)."
fi
command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database "$APPS" 2>/dev/null

printf "    Abrir o painel sozinho quando o computador ligar? [s/N] "
read -r R || R=""
AUTO="$HOME/.config/autostart"
if [ "$R" = "s" ] || [ "$R" = "S" ]; then
  mkdir -p "$AUTO"; cp -f "$APPS/central-hubii.desktop" "$AUTO/central-hubii.desktop"; echo "    Vai abrir sozinho."
else
  rm -f "$AUTO/central-hubii.desktop" 2>/dev/null
fi

# ---------- 4. o que este computador tem
echo "[4/4] Este computador:"
if [ -f /etc/os-release ]; then . /etc/os-release; echo "    Linux: ${PRETTY_NAME:-desconhecido}"; fi
NAV=""
for c in google-chrome-stable google-chrome chromium chromium-browser brave-browser; do
  if command -v "$c" >/dev/null 2>&1; then NAV="$(command -v "$c")"; break; fi
done
if [ -n "$NAV" ]; then echo "    Navegador: $NAV"; else echo "    ATENCAO: nao achei o Google Chrome. Instale o Chrome antes de usar."; fi
if command -v lpstat >/dev/null 2>&1; then
  echo "    Impressoras (CUPS):"
  LC_ALL=C lpstat -p 2>/dev/null | sed -n 's/^printer \([^ ]*\).*/      - \1/p'
  LC_ALL=C lpstat -d 2>/dev/null | sed 's/^/    /'
else
  echo "    ATENCAO: o CUPS (lpstat/lp) nao esta instalado; a Central nao vai conseguir imprimir."
fi

echo
echo "Pronto. Abra a Central pelo atalho Central Hubii (ou rode: $DESTINO/central-hubii.sh)."
echo "No painel, va em Ajuda e backup > Impressoras e escolha a de descritivo e a de etiqueta."
echo "Depois clique em Imprimir descritivos: na primeira vez ele mostra como colocar a extensao no Chrome da Central."
echo
"$DESTINO/central-hubii.sh"

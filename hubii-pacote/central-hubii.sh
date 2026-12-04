#!/bin/sh
# Central Hubii no Linux: liga o painel (http://localhost:8765) e abre a janela dele.
# Se o painel ja estiver ligado, so abre a janela. O registro fica em ~/.local/share/CentralHubii/painel.log
DIR="$(cd "$(dirname "$0")" && pwd)"
DADOS="${XDG_DATA_HOME:-$HOME/.local/share}/CentralHubii"
mkdir -p "$DADOS"

PWSH="$(command -v pwsh 2>/dev/null || true)"
if [ -z "$PWSH" ] && [ -x "$DADOS/pwsh/pwsh" ]; then PWSH="$DADOS/pwsh/pwsh"; fi
if [ -z "$PWSH" ]; then
  MSG="Falta o PowerShell da Central. Rode uma vez o instalar-linux.sh (pasta $DIR)."
  command -v notify-send >/dev/null 2>&1 && notify-send "Central Hubii" "$MSG"
  echo "$MSG"
  exit 1
fi

# sem depender da biblioteca de idiomas do Linux (libicu): a Central usa formatos fixos (dd/MM/yyyy etc.)
export DOTNET_SYSTEM_GLOBALIZATION_INVARIANT=1
export DOTNET_CLI_TELEMETRY_OPTOUT=1
export POWERSHELL_TELEMETRY_OPTOUT=1

LOG="$DADOS/painel.log"
if [ -f "$LOG" ] && [ "$(wc -c < "$LOG")" -gt 1048576 ]; then mv -f "$LOG" "$LOG.anterior"; fi
echo "---- $(date '+%d/%m/%Y %H:%M:%S') ligando o painel" >> "$LOG"
cd "$DIR" || exit 1
nohup "$PWSH" -NoProfile -File "$DIR/painel-servidor.ps1" "$@" >> "$LOG" 2>&1 &
exit 0

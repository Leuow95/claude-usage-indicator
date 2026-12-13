#!/bin/bash
# Desfaz o que o install.sh fez: fecha o indicador, remove o início automático e desliga a statusline.
# Só mexe no ~/.claude/settings.json se a statusLine apontar para este projeto.
# Uso: ./uninstall.sh [--purge]   (--purge também apaga o cache em ~/.cache/claude-usage)
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
SETTINGS="$HOME/.claude/settings.json"

pkill -f "$HERE/indicator.py" 2>/dev/null && echo "indicador fechado" || echo "indicador não estava rodando"

rm -f "$HOME/.config/autostart/claude-usage-indicator.desktop" && echo "início automático removido"

if [ -f "$SETTINGS" ] && [ "$(jq -r '.statusLine.command // ""' "$SETTINGS")" = "$HERE/statusline.sh" ]; then
  # remove só o campo statusLine, preservando o resto (inclusive mudanças feitas depois da instalação)
  jq 'del(.statusLine)' "$SETTINGS" > "$SETTINGS.tmp" && mv "$SETTINGS.tmp" "$SETTINGS"
  echo "statusLine removida de $SETTINGS"
else
  echo "statusLine em $SETTINGS não aponta para este projeto; não alterei"
fi

if [ "$1" = "--purge" ]; then
  rm -rf "${XDG_CACHE_HOME:-$HOME/.cache}/claude-usage" && echo "cache apagado"
fi
echo "Pronto. Sessões do Claude Code já abertas só param de chamar a statusline quando forem reabertas."
echo "O backup $SETTINGS.bak-usage-indicator, se existir, pode ser apagado à mão."

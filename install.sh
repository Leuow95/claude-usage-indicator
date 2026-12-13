#!/bin/bash
# Liga a statusline no ~/.claude/settings.json (se não houver outra) e cria o início automático no login.
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
SETTINGS="$HOME/.claude/settings.json"

chmod +x "$HERE/statusline.sh" "$HERE/indicator.py"

if jq -e '.statusLine' "$SETTINGS" >/dev/null 2>&1; then
  echo "AVISO: já existe statusLine em $SETTINGS; não alterei. Faça seu script gravar o state.json (veja statusline.sh)."
else
  cp "$SETTINGS" "$SETTINGS.bak-usage-indicator"
  jq --arg cmd "$HERE/statusline.sh" '.statusLine = {type:"command", command:$cmd}' "$SETTINGS.bak-usage-indicator" > "$SETTINGS"
  echo "statusLine ligada (backup em $SETTINGS.bak-usage-indicator). Vale para sessões novas do Claude Code."
fi

mkdir -p "$HOME/.config/autostart"
cat > "$HOME/.config/autostart/claude-usage-indicator.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Claude Usage
Exec=python3 $HERE/indicator.py
X-GNOME-Autostart-enabled=true
EOF
echo "Início automático criado. Para abrir agora: python3 $HERE/indicator.py &"

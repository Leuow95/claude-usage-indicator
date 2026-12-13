#!/bin/bash
# Testes do statusline.sh, sem Claude Code e sem rede. Usa um cache temporário.
# Uso: tests/test_statusline.sh   (precisa de jq)
HERE="$(cd "$(dirname "$0")/.." && pwd)"
export XDG_CACHE_HOME="$(mktemp -d)"
trap 'rm -rf "$XDG_CACHE_HOME"' EXIT
STATE="$XDG_CACHE_HOME/claude-usage/state.json"
FAIL=0

# feed SESSAO% RESET_SESSAO SEMANA% RESET_SEMANA  -> manda um JSON de statusline
feed() {
  echo '{"model":{"display_name":"M"},"rate_limits":{"five_hour":{"used_percentage":'"$1"',"resets_at":'"$2"'},"seven_day":{"used_percentage":'"$3"',"resets_at":'"$4"'}}}' \
    | "$HERE/statusline.sh"
}
check() { # descrição, esperado, obtido
  if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (esperado $2, obtido $3)"; FAIL=1; fi
}
get() { jq -r "$1" "$STATE"; }

# 1. primeira gravação
out=$(feed 28 1000 40 5000)
check "grava a sessão" 28 "$(get .five_hour.used_percentage)"
check "grava a semana" 40 "$(get .seven_day.used_percentage)"
check "imprime a barra" "M | sessão 28% | semana 40%" "$out"

# 2. valor menor na mesma janela é dado velho de outra sessão: ignora
feed 27 1000 39 5000 >/dev/null
check "ignora sessão menor na mesma janela" 28 "$(get .five_hour.used_percentage)"
check "ignora semana menor na mesma janela" 40 "$(get .seven_day.used_percentage)"

# 3. valor maior sobe
feed 29 1000 41 5000 >/dev/null
check "aceita sessão maior" 29 "$(get .five_hour.used_percentage)"

# 4. janela nova (outro resets_at) aceita valor menor: é o reset
feed 3 2000 41 5000 >/dev/null
check "aceita valor menor após o reset da sessão" 3 "$(get .five_hour.used_percentage)"
check "semana segue intacta" 41 "$(get .seven_day.used_percentage)"

# 5. JSON sem rate_limits não apaga o último valor bom
echo '{"model":{"display_name":"M"}}' | "$HERE/statusline.sh" >/dev/null
check "sem rate_limits mantém o último valor" 3 "$(get .five_hour.used_percentage)"

# 6. sem rate_limits e sem arquivo: não cria estado e mostra traço
rm -f "$STATE"
out=$(echo '{"model":{"display_name":"M"}}' | "$HERE/statusline.sh")
check "sem dados mostra traço" "M | sessão – | semana –" "$out"
[ ! -f "$STATE" ] && echo "ok   não cria arquivo sem dados" || { echo "FAIL criou arquivo sem dados"; FAIL=1; }

exit $FAIL

#!/bin/bash
# Statusline do Claude Code: salva o rate_limits num arquivo e mostra o uso na própria sessão.
# Não faz rede. O Claude Code chama este script a cada atualização e passa o JSON em stdin.
IN=$(cat)
DIR="${XDG_CACHE_HOME:-$HOME/.cache}/claude-usage"
mkdir -p "$DIR"

# só grava se o JSON trouxe rate_limits (senão mantém o último valor bom)
if echo "$IN" | jq -e '.rate_limits' >/dev/null 2>&1; then
  OLD=$(cat "$DIR/state.json" 2>/dev/null || echo '{}')
  # Várias sessões gravam no mesmo arquivo. Dentro da mesma janela (mesmo resets_at) o uso só
  # cresce, então um valor menor que o gravado é dado velho de outra sessão e é ignorado.
  echo "$IN" | jq -c --argjson ts "$(date +%s)" --argjson old "$OLD" '
    def keep(n; o): if n != null and o != null and n.resets_at == o.resets_at
                        and (o.used_percentage // 0) > (n.used_percentage // 0) then o else n end;
    {ts:$ts,
     five_hour: keep(.rate_limits.five_hour // null; $old.five_hour),
     seven_day: keep(.rate_limits.seven_day // null; $old.seven_day)}' \
    > "$DIR/state.json.tmp" && mv "$DIR/state.json.tmp" "$DIR/state.json"
fi

echo "$IN" | jq -r '
  def p(x): if x == null then "–" else "\(x.used_percentage | floor)%" end;
  "\(.model.display_name // "Claude") | sessão \(p(.rate_limits.five_hour)) | semana \(p(.rate_limits.seven_day))"'

# claude-usage-indicator

[English](README.md) · **Português**

Um ícone na barra do GNOME que mostra quanto você já gastou do limite do Claude: a **sessão de 5 horas** e a **semana**. Atualiza na hora em que o Claude Code responde, **sem polling, sem token e sem rede**.

```
  ◔ 24% · 40%      ← ícone com anel + sessão · semana
 ┌──────────────────────────────────────────┐
 │ Sessão (5h): 24% — reseta em 2h13 (18:30) │
 │ Semana: 40% — reseta em 2d 20h (16/12 12:00) │
 │ Atualizado há 2 min                       │
 │ ───────────────────────────────────────── │
 │ Sair                                      │
 └──────────────────────────────────────────┘
```

![Na barra do GNOME](docs/screenshot.png)

![Menu com o tempo até cada reset](docs/screenshot-menu.png)

> Projeto independente da comunidade. Não é afiliado nem endossado pela Anthropic.

## Por que isso existe

No Mac existem apps de barra de menu que mostram o uso do Claude. No Linux, os que encontrei fazem uma destas coisas:

- **Consultam um endpoint não documentado** da Anthropic (`/api/oauth/usage`) a cada alguns minutos, com o seu token OAuth lido de `~/.claude/.credentials.json`.
- Por causa do intervalo, em **tarefas longas o número fica defasado** e você não sabe o que está acontecendo com o consumo.
- O token expira e o app não o renova; quando o endpoint muda, o app quebra.

Este projeto usa outro caminho, oficial: a **statusline do Claude Code**. A cada atualização, o Claude Code roda um comando seu e passa um JSON na entrada padrão. Para assinantes Pro/Max esse JSON traz o campo `rate_limits`, com `five_hour` e `seven_day` (porcentagem usada e horário de reset). Então:

| | Apps que consultam a API | claude-usage-indicator |
|---|---|---|
| Fonte do dado | endpoint não documentado | JSON que o próprio Claude Code entrega |
| Token | lê `.credentials.json` | **não toca em credenciais** |
| Rede | 1 requisição a cada N min | **nenhuma** |
| Atualização | a cada N minutos | **a cada resposta do Claude Code** |

## Como funciona

```
Claude Code ──(JSON a cada atualização)──► statusline.sh ──► ~/.cache/claude-usage/state.json
                                                                      │ (arquivo vigiado)
                                                                      ▼
                                                              indicator.py ──► ícone + notificações
```

- `statusline.sh` grava o `rate_limits` em `state.json` e também imprime a barra da própria sessão (`Sonnet 5.5 | sessão 24% | semana 40%`).
- `indicator.py` vigia a pasta com o `Gio.FileMonitor` e redesenha quando o arquivo muda. Um timer local de 30 s só reavalia vencimento de janela e a idade do dado.
- **Várias sessões** do Claude Code gravam no mesmo arquivo. Dentro da mesma janela (mesmo `resets_at`) o uso só cresce, então um valor menor é dado velho de outra sessão e é ignorado. Num reset (`resets_at` novo) o valor menor é aceito.
- Uma janela cujo horário de reset já passou aparece como `–`, não como o número velho.
- Notificações do GNOME ao cruzar **50%, 75% e 90%** de cada janela, uma vez por janela. Ao abrir o app, o que já estava cruzado não notifica de novo.

## Requisitos

- Ubuntu (ou outro GNOME) com ícones de bandeja. No Ubuntu a extensão `ubuntu-appindicators` já vem ativa; em outros GNOME instale a extensão *AppIndicator Support*.
- Python 3 com `python3-gi`, `gir1.2-ayatanaappindicator3-0.1` e `gir1.2-notify-0.7` (já vêm no Ubuntu Desktop).
- `jq`.
- Claude Code com plano **Pro ou Max** (o campo `rate_limits` só vem para assinantes). Testado na v2.1.346.

## Instalação

```bash
git clone https://github.com/Leuow95/claude-usage-indicator.git
cd claude-usage-indicator
./install.sh
python3 indicator.py &     # abrir agora; no próximo login abre sozinho
```

O `install.sh`:
1. grava `statusLine` no `~/.claude/settings.json`, **com backup** em `settings.json.bak-usage-indicator`. Se você já tem uma `statusLine`, ele **não altera nada** e avisa;
2. cria `~/.config/autostart/claude-usage-indicator.desktop`.

O ícone mostra "Sem dados" até uma sessão **nova** do Claude Code responder. Sessões abertas antes da instalação não chamam a statusline.

Se você já tem uma statusline própria, basta o seu script gravar o `rate_limits` em `~/.cache/claude-usage/state.json` no formato `{"ts": <epoch>, "five_hour": {...}, "seven_day": {...}}`. Veja o `statusline.sh`.

## Desinstalação

```bash
./uninstall.sh            # fecha o indicador, remove o autostart e a statusLine
./uninstall.sh --purge    # e apaga também ~/.cache/claude-usage
```

Ele só remove a `statusLine` do `settings.json` se ela apontar para este projeto, e preserva o resto do arquivo.

## Limites (leia antes de confiar cegamente)

- **Defasagem de uma resposta.** O valor é o da última resposta que a sessão recebeu. Durante uma resposta longa o ícone pode ficar alguns pontos atrás do `/usage`, que consulta o servidor na hora, e se corrige quando a resposta termina. Essa é uma explicação por observação; não está documentada.
- **Só vê o que o Claude Code grava.** Uso feito apenas no claude.ai (navegador) só aparece depois da próxima resposta de uma sessão do Claude Code.
- **Porcentagem inteira, sem tokens.** O Claude Code entrega só `used_percentage` e `resets_at`. A Anthropic não publica quanto uma porcentagem vale em tokens, e esse valor varia com modelo e carga.
- **Depende do campo `rate_limits`**, que na época desta escrita a documentação da statusline ainda não descreve por completo. Há [relato de que ele sumiu em uma versão](https://github.com/anthropics/claude-code/issues/45133). Se sumir, o ícone mostra "Sem dados".
- Testado em **uma máquina** (Ubuntu, GNOME, Wayland, Python 3.14). Outros ambientes podem precisar de ajustes.

## Solução de problemas

| Sintoma | Causa provável |
|---|---|
| Ícone não aparece | extensão de ícones de bandeja do GNOME desativada |
| "Sem dados ainda" | nenhuma sessão **nova** do Claude Code respondeu desde a instalação, ou o plano não é Pro/Max |
| "⚠ dado antigo" | passaram mais de 30 min sem o Claude Code atualizar o arquivo |
| Número diferente do `/usage` | defasagem de uma resposta (veja Limites) |

Para conferir o que a statusline recebe: `cat ~/.cache/claude-usage/state.json`.

## Desenvolvimento

```bash
tests/test_statusline.sh    # testa o guarda de valores velhos, o reset e a ausência de dados
```

Os testes usam um cache temporário, não precisam do Claude Code nem de rede.

## Licença

MIT. Veja [LICENSE](LICENSE).

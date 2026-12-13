# claude-usage-indicator

**English** · [Português](README.pt-BR.md)

A GNOME top-bar icon that shows how much of your Claude limit you have used: the **5-hour session** and the **week**. It updates the moment Claude Code responds, with **no polling, no token and no network**.

```
  ◔ 24% · 40%      ← ring icon + session · week
 ┌──────────────────────────────────────────────┐
 │ Session (5h): 24% — resets in 2h13 (18:30)   │
 │ Week: 40% — resets in 2d 20h (16/12 12:00)   │
 │ Updated 2 min ago                            │
 │ ──────────────────────────────────────────── │
 │ Quit                                         │
 └──────────────────────────────────────────────┘
```

![In the GNOME top bar](docs/screenshot.png)

![Menu with the time until each reset](docs/screenshot-menu.png)

> Independent community project. Not affiliated with or endorsed by Anthropic.
> (The menu text in the app is in Portuguese for now.)

## Why this exists

macOS has menu-bar apps that show your Claude usage. The Linux ones I found do one of these:

- **Poll an undocumented Anthropic endpoint** (`/api/oauth/usage`) every few minutes, using your OAuth token read from `~/.claude/.credentials.json`.
- Because of the interval, **during long tasks the number lags** and you cannot tell what is happening to your consumption.
- The token expires and the app does not refresh it; when the endpoint changes, the app breaks.

This project takes a different, supported route: the **Claude Code statusline**. On every update, Claude Code runs a command of yours and passes JSON on stdin. For Pro/Max subscribers that JSON includes a `rate_limits` field with `five_hour` and `seven_day` (percentage used and reset time). So:

| | Apps that poll the API | claude-usage-indicator |
|---|---|---|
| Data source | undocumented endpoint | JSON Claude Code itself provides |
| Token | reads `.credentials.json` | **never touches credentials** |
| Network | 1 request every N min | **none** |
| Refresh | every N minutes | **on every Claude Code response** |

## How it works

```
Claude Code ──(JSON on each update)──► statusline.sh ──► ~/.cache/claude-usage/state.json
                                                                  │ (watched file)
                                                                  ▼
                                                          indicator.py ──► icon + notifications
```

- `statusline.sh` writes `rate_limits` to `state.json` and also prints the session's own status bar (`Sonnet 5.5 | sessão 24% | semana 40%`).
- `indicator.py` watches the folder with `Gio.FileMonitor` and redraws when the file changes. A local 30 s timer only re-checks window expiry and data age.
- **Several Claude Code sessions** write to the same file. Within one window (same `resets_at`) usage only grows, so a lower value is stale data from another session and is ignored. After a reset (new `resets_at`) the lower value is accepted.
- A window whose reset time has passed shows `–`, not the old number.
- GNOME notifications when each window crosses **50%, 75% and 90%**, once per window. Starting the app does not re-notify thresholds already crossed.

## Requirements

- Ubuntu (or another GNOME) with tray icons. On Ubuntu the `ubuntu-appindicators` extension is already on; on other GNOME setups install *AppIndicator Support*.
- Python 3 with `python3-gi`, `gir1.2-ayatanaappindicator3-0.1` and `gir1.2-notify-0.7` (all ship with Ubuntu Desktop).
- `jq`.
- Claude Code on a **Pro or Max** plan (`rate_limits` is only provided to subscribers). Tested on v2.1.346.

## Install

```bash
git clone https://github.com/Leuow95/claude-usage-indicator.git
cd claude-usage-indicator
./install.sh
python3 indicator.py &     # open now; it starts by itself at next login
```

`install.sh`:
1. writes `statusLine` into `~/.claude/settings.json`, **with a backup** at `settings.json.bak-usage-indicator`. If you already have a `statusLine`, it **changes nothing** and warns you;
2. creates `~/.config/autostart/claude-usage-indicator.desktop`.

The icon shows "no data" until a **new** Claude Code session responds. Sessions opened before installing do not call the statusline.

If you already have your own statusline, have your script write `rate_limits` to `~/.cache/claude-usage/state.json` as `{"ts": <epoch>, "five_hour": {...}, "seven_day": {...}}`. See `statusline.sh`.

## Uninstall

```bash
./uninstall.sh            # closes the indicator, removes autostart and the statusLine
./uninstall.sh --purge    # also deletes ~/.cache/claude-usage
```

It only removes `statusLine` from `settings.json` if it points to this project, and keeps the rest of the file.

## Limits (read before trusting blindly)

- **One-response lag.** The value is from the last response the session received. During a long response the icon can sit a few points behind `/usage`, which asks the server on the spot, and it corrects itself when the response ends. This is an explanation from observation, not documented behaviour.
- **It only sees what Claude Code writes.** Usage made only on claude.ai (browser) shows up after the next Claude Code response.
- **Integer percentage, no tokens.** Claude Code gives only `used_percentage` and `resets_at`. Anthropic does not publish what a percentage is worth in tokens, and it varies with model and load.
- **Depends on the `rate_limits` field**, which the statusline docs did not fully describe when this was written. There is [a report that it disappeared in one version](https://github.com/anthropics/claude-code/issues/45133). If it goes missing, the icon shows "no data".
- Tested on **one machine** (Ubuntu, GNOME, Wayland, Python 3.14). Other setups may need tweaks.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| Icon does not show | GNOME tray-icon extension disabled |
| "No data yet" | no **new** Claude Code session has responded since install, or the plan is not Pro/Max |
| "⚠ dado antigo" (stale data) | over 30 min without Claude Code updating the file |
| Number differs from `/usage` | one-response lag (see Limits) |

To see what the statusline receives: `cat ~/.cache/claude-usage/state.json`.

## Development

```bash
tests/test_statusline.sh    # tests the stale-value guard, the reset and the no-data case
```

The tests use a temporary cache and need neither Claude Code nor network.

## License

MIT. See [LICENSE](LICENSE).

#!/usr/bin/env python3
"""Ícone na barra do GNOME com o uso do Claude (sessão de 5h e semana).

Lê ~/.cache/claude-usage/state.json, que a statusline do Claude Code atualiza a cada
resposta. Sem rede, sem token e sem polling: o arquivo é vigiado e a tela muda na hora.
"""
import json
import os
import signal
import time
from pathlib import Path

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("AyatanaAppIndicator3", "0.1")
gi.require_version("Notify", "0.7")
from gi.repository import AyatanaAppIndicator3 as AppIndicator
from gi.repository import Gio, GLib, Gtk, Notify

CACHE = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "claude-usage"
STATE = CACHE / "state.json"
ICONS = CACHE / "icons"
THRESHOLDS = (50, 75, 90)
STALE_AFTER = 30 * 60  # segundos sem atualização até avisar que o dado está velho


def color(pct):
    if pct is None:
        return "#8a8a8a"
    return "#3fb950" if pct < 50 else "#d29922" if pct < 75 else "#f85149"


def make_icon(pct):
    """SVG de um anel que enche conforme o uso da sessão. Retorna o nome do ícone."""
    ICONS.mkdir(parents=True, exist_ok=True)
    n = -1 if pct is None else min(100, max(0, int(pct)))
    name = f"claude-usage-{n}"
    path = ICONS / f"{name}.svg"
    if not path.exists():
        r, c = 9, 56.55  # circunferência de r=9
        fill = 0 if n < 0 else c * n / 100
        path.write_text(
            '<svg xmlns="http://www.w3.org/2000/svg" width="22" height="22" viewBox="0 0 22 22">'
            f'<circle cx="11" cy="11" r="{r}" fill="none" stroke="#808080" stroke-opacity=".45" stroke-width="3"/>'
            f'<circle cx="11" cy="11" r="{r}" fill="none" stroke="{color(None if n < 0 else n)}" stroke-width="3"'
            f' stroke-dasharray="{fill:.2f} {c:.2f}" transform="rotate(-90 11 11)"/></svg>'
        )
    return name


def window_pct(win, now):
    """Porcentagem de uma janela, ou None se ausente ou já vencida (o reset zerou)."""
    if not win or win.get("used_percentage") is None:
        return None
    if win.get("resets_at") and win["resets_at"] <= now:
        return None
    return win["used_percentage"]


def fmt_reset(win, now):
    if not win or not win.get("resets_at"):
        return "reset desconhecido"
    left = int(win["resets_at"] - now)
    if left <= 0:
        return "já resetou"
    h, m = divmod(left // 60, 60)
    d, h = divmod(h, 24)
    when = time.strftime("%H:%M", time.localtime(win["resets_at"]))
    if d:
        return f"reseta em {d}d {h}h ({time.strftime('%d/%m %H:%M', time.localtime(win['resets_at']))})"
    return f"reseta em {h}h{m:02d} ({when})"


class Indicator:
    def __init__(self):
        Notify.init("Claude Usage")
        CACHE.mkdir(parents=True, exist_ok=True)
        self.state = None
        self.notified = {}  # (janela, resets_at) -> maior limiar já avisado

        self.ind = AppIndicator.Indicator.new(
            "claude-usage", make_icon(None), AppIndicator.IndicatorCategory.APPLICATION_STATUS
        )
        self.ind.set_icon_theme_path(str(ICONS))
        self.ind.set_status(AppIndicator.IndicatorStatus.ACTIVE)

        self.m_session = Gtk.MenuItem(label="")
        self.m_week = Gtk.MenuItem(label="")
        self.m_age = Gtk.MenuItem(label="")
        for item in (self.m_session, self.m_week, self.m_age):
            item.set_sensitive(False)
        quit_item = Gtk.MenuItem(label="Sair")
        quit_item.connect("activate", lambda *_: Gtk.main_quit())
        menu = Gtk.Menu()
        for item in (self.m_session, self.m_week, self.m_age, Gtk.SeparatorMenuItem(), quit_item):
            menu.append(item)
        menu.show_all()
        self.ind.set_menu(menu)

        # vigia a pasta (o statusline troca o arquivo com mv, então o evento é na pasta)
        self.monitor = Gio.File.new_for_path(str(CACHE)).monitor_directory(Gio.FileMonitorFlags.NONE, None)
        self.monitor.connect("changed", self.on_file_changed)
        GLib.timeout_add_seconds(30, self.tick)  # só reavalia vencimento e idade, tudo local

        self.load(first=True)

    def on_file_changed(self, _mon, file, _other, _event):
        if file.get_basename() == "state.json":
            self.load()

    def tick(self):
        self.render()
        return True

    def load(self, first=False):
        try:
            self.state = json.loads(STATE.read_text())
        except (OSError, ValueError):
            self.state = None
        self.render()
        if self.state:
            self.check_notify(silent=first)

    def render(self):
        now = time.time()
        s = self.state or {}
        sess = window_pct(s.get("five_hour"), now)
        week = window_pct(s.get("seven_day"), now)
        fmt = lambda p: "–" if p is None else f"{int(p)}%"
        self.ind.set_icon_full(make_icon(sess), "uso do Claude")
        self.ind.set_label(f"{fmt(sess)} · {fmt(week)}", "100% · 100%")

        self.m_session.set_label(f"Sessão (5h): {fmt(sess)} — {fmt_reset(s.get('five_hour'), now)}")
        self.m_week.set_label(f"Semana: {fmt(week)} — {fmt_reset(s.get('seven_day'), now)}")
        if not s:
            self.m_age.set_label("Sem dados ainda: abra uma sessão do Claude Code")
        else:
            age = int(now - s["ts"])
            txt = "agora" if age < 60 else f"há {age // 60} min" if age < 3600 else f"há {age // 3600} h"
            warn = "  ⚠ dado antigo" if age > STALE_AFTER else ""
            self.m_age.set_label(f"Atualizado {txt}{warn}")

    def check_notify(self, silent):
        now = time.time()
        for name, label in (("five_hour", "sessão de 5h"), ("seven_day", "semana")):
            win = (self.state or {}).get(name)
            pct = window_pct(win, now)
            if pct is None:
                continue
            key = (name, win["resets_at"])
            crossed = max([t for t in THRESHOLDS if pct >= t], default=0)
            if crossed > self.notified.get(key, 0):
                self.notified[key] = crossed
                if not silent:  # ao abrir o app, não avisa o que já estava cruzado
                    n = Notify.Notification.new(
                        f"Claude: {label} em {int(pct)}%", fmt_reset(win, now), "dialog-warning"
                    )
                    n.show()


def main():
    signal.signal(signal.SIGINT, signal.SIG_DFL)
    Indicator()
    Gtk.main()


if __name__ == "__main__":
    main()

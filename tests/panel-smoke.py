#!/usr/bin/env python3
from html.parser import HTMLParser
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
html = (root / "www/index.html").read_text(encoding="utf-8")
js = (root / "www/app.js").read_text(encoding="utf-8")
css = (root / "www/style.css").read_text(encoding="utf-8")
updater = (root / "update-panel.sh").read_text(encoding="utf-8")

class PanelParser(HTMLParser):
    def __init__(self):
        super().__init__()
        self.ids = []
        self.targets = set()
        self.panels = set()
    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if "id" in attrs:
            self.ids.append(attrs["id"])
        if "data-view-target" in attrs:
            self.targets.add(attrs["data-view-target"])
        if "data-view-panel" in attrs:
            self.panels.add(attrs["data-view-panel"])

parser = PanelParser()
parser.feed(html)
duplicates = sorted({item for item in parser.ids if parser.ids.count(item) > 1})
assert not duplicates, f"Duplicate HTML ids: {duplicates}"
missing = sorted(set(re.findall(r"\$\('([^']+)'\)", js)) - set(parser.ids))
assert not missing, f"app.js references missing HTML ids: {missing}"
assert parser.targets == parser.panels, f"Navigation targets do not match views: {parser.targets ^ parser.panels}"
assert not re.search(r"@import\s+url\(", css, re.I), "Panel CSS must not depend on remote imports"
assert "Runtime: /tmp" in html, "Panel footer must identify the temporary runtime"
assert "panel-settings" in js, "Panel must restore last applied runtime settings"
assert '.connection-pill{margin-inline-start:19px}' in css, "Move Core status 5 mm right"
assert ".topbar-actions{display:flex;align-items:center;gap:19px" in css, "Keep logout and language controls 5 mm apart"
assert 'install_file "www/cgi-bin/$file"' in updater and "start stop" in updater, "Low-memory updater must refresh the start handler one file at a time"
assert updater.index("Удаляю старые файлы панели") < updater.index('install_file "auth-lib.sh"'), "Old panel must be deleted before downloading replacement files"
assert 'STAGE="$APP/.panel-update' not in updater and 'mkdir -p "$STAGE' not in updater, "Updater must not stage a second copy of the complete panel"
assert "sleep 20" in updater and "start script still has the old 20-second wait" in updater, "Updater must reject the obsolete 20-second wait"
print("Panel structure, navigation, DOM references and offline asset checks passed.")

assert 'option value="local" selected' in html, "RU Direct DNS must default to the router system resolver"
assert "if(direct==='1.1.1.1')direct='local'" in js, "Migrate the former public DNS default to local resolver"


assert 'id="updateSulfat"' in html and 'id="removeSulfat"' in html, "System management actions must be present"
assert 'id="updateReload"' in html, "Update recovery must offer a manual page reload"
assert "AbortController" in js and "controller.abort()" in js, "Update status polling must have a bounded request timeout"
assert "failures>=3" in js, "Update recovery must offer a manual reload after panel disconnect"
assert 'id="routerModeToggle"' in html and 'data-view-panel="overview"' in html, "Transparent mode control must be available on the dashboard"
assert "Временный режим" not in html, "Remove the obsolete temporary-mode sidebar label"
assert "system-update" in js and "remove-sulfat" in js, "System management actions must be wired"
assert "AbortController" in js and "controller.abort()" in js, "Update polling must abort stalled panel requests"
assert "Обновить страницу" in js, "Update recovery must clearly request a manual page reload"
assert "Выбрать основной" not in js, "Primary subscription selection must not appear in the UI"
assert "Источник общего пула" in js, "Subscriptions must be presented as shared-pool sources"
assert "Серверы, которые есть в других подписках, останутся в общем пуле" in js, "Deletion confirmation must explain shared-node preservation"

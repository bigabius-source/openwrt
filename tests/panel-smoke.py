#!/usr/bin/env python3
from pathlib import Path
import re

root = Path(__file__).resolve().parents[1]
html = (root / "www/index.html").read_text(encoding="utf-8")
js = (root / "www/app.js").read_text(encoding="utf-8")
css = (root / "www/style.css").read_text(encoding="utf-8")
updater = (root / "update-panel.sh").read_text(encoding="utf-8")

ids = re.findall(r'\bid="([^"]+)"', html)
duplicates = sorted({item for item in ids if ids.count(item) > 1})
assert not duplicates, f"Duplicate HTML ids: {duplicates}"
refs = set(re.findall(r"\$\('([^']+)'\)", js))
missing = sorted(refs - set(ids))
assert not missing, f"app.js references missing HTML ids: {missing}"
targets = set(re.findall(r'data-view-target="([^"]+)"', html))
panels = set(re.findall(r'data-view-panel="([^"]+)"', html))
assert targets == panels, f"Navigation targets do not match views: {targets ^ panels}"
assert not re.search(r"@import\s+url\(", css, re.I), "Panel CSS must not depend on remote imports"
assert "Runtime: /tmp" in html, "Panel footer must identify the temporary runtime"
assert "panel-settings" in js, "Panel must restore last applied runtime settings"
assert '.connection-pill{margin-inline-start:19px}' in css, "Move Core status 5 mm right"
assert ".topbar-actions{display:flex;align-items:center;gap:19px" in css, "Keep logout and language controls 5 mm apart"
assert 'download_repo_file "www/cgi-bin/start"' in updater, "Safe updater must refresh the subscription start handler through the API-first downloader"
assert 'grep -q "sleep 20"' in updater, "Safe updater must preserve the 20-second subscription wait"
print("Panel structure, navigation, DOM references and offline asset checks passed.")

assert 'option value="local" selected' in html, "RU Direct DNS must default to the router system resolver"
assert "if(direct==='1.1.1.1')direct='local'" not in js, "Explicit direct DNS selection must not be rewritten to local"
assert "const direct=selectedDns('directDns','directDnsCustom')" in js, "Direct DNS selection must be preserved when saving"
assert "setDns('directDns','directDnsCustom',settings['direct-dns-address'])" in js, "Saved direct DNS selection must be restored unchanged"
assert 'id="updateSulfat"' in html and 'id="removeSulfat"' in html, "System management actions must be present"
assert 'id="updateReload"' in html, "Update recovery must offer a manual page reload"
assert "AbortController" in js and "controller.abort()" in js, "Update status polling must have a bounded request timeout"
assert "failures>=3" in js, "Update recovery must offer a manual reload after panel disconnect"
assert 'id="routerModeToggle"' in html and 'data-view-panel="overview"' in html, "Transparent mode control must be available on the dashboard"
assert "Временный режим" not in html, "Remove the obsolete temporary-mode sidebar label"
assert "system-update" in js and "remove-sulfat" in js, "System management actions must be wired"
assert "Обновить страницу" in html, "Update recovery must clearly request a manual page reload"
assert "Выбрать основной" not in js, "Primary subscription selection must not appear in the UI"
assert "Источник общего пула" in js, "Subscriptions must be presented as shared-pool sources"
assert "Серверы, которые есть в других подписках, останутся в общем пуле" in js, "Deletion confirmation must explain shared-node preservation"
assert "connectionFailoverStatus" in html and "failover_active" in js, "Manual failover state must be visible in the panel"
assert "fallback-active" in js and ".server-option.fallback-active" in css, "Active fallback server must be visually distinct"
assert 'id="psiphonMode"' in html and 'option value="off" selected' in html, "Psiphon must be disabled by default"
assert 'option value="auto"' in html and 'id="psiphonRegion"' in html and 'id="savePsiphonSettings"' in html, "Automatic Psiphon fallback, region and save controls must be present"
assert "settings['chain-status']='unblocker'" in js and "settings.unblocker={mode:'psiphon',psiphon:{region,'protocol-mode':'auto'}}" in js, "Psiphon settings must use Core 6.2.1 nested chain schema"
assert "settings['chain-status']==='unblocker'&&unblocker.mode==='psiphon'" in js, "Psiphon mode must restore from saved settings"
assert "Psiphon включён, но Core не создал Psiphon outbound" in (root / "www/cgi-bin/start").read_text(encoding="utf-8"), "Start must validate Psiphon outbound before replacing a live Core"
assert 'option value="standalone"' in html and "settings['sulfat-psiphon-mode']=psiphonMode" in js and "psiphonMode==='auto'" in js, "Standalone and automatic Psiphon modes must be available"
assert "router-mode?action=enable" in js, "Standalone Psiphon must activate the shared transparent router handler"
assert "d.psiphon_failover==='standalone'" in js, "Panel must expose automatic Psiphon fallback state"
assert not (root / "www/cgi-bin/start-psiphon").exists(), "Obsolete local-only Psiphon CGI must not ship in production"
print("Panel management, DNS, subscription, failover and Psiphon UI smoke checks passed.")

assert 'PSIPHON_STANDALONE=0' in (root / "www/cgi-bin/router-mode").read_text(encoding="utf-8") and 'FAILOVER_MODE' in (root / "www/cgi-bin/router-mode").read_text(encoding="utf-8"), "Router mode must detect standalone Psiphon without requiring a subscription"
assert 'CONFIG_ARG="$APP/psiphon-standalone-input.json"' in (root / "www/cgi-bin/router-mode").read_text(encoding="utf-8"), "Standalone Psiphon must run through the transparent TUN config path"
assert 'router-mode?action=enable' in js and 'start-psiphon' not in js, "Standalone Psiphon must use the shared router routing path, not an isolated local proxy"
assert "RU — напрямую, остальной трафик — через Psiphon" in js, "Standalone Psiphon success state must describe the routing policy"
print("Standalone Psiphon shared transparent routing checks passed.")

# CGI authentication and CSRF boundary checks.
auth_login = (root / "www/cgi-bin/auth-login").read_text(encoding="utf-8")
auth_logout = (root / "www/cgi-bin/auth-logout").read_text(encoding="utf-8")
auth_guard = (root / "auth-guard.sh").read_text(encoding="utf-8")
language = (root / "www/cgi-bin/language").read_text(encoding="utf-8")
api_cgi = (root / "www/cgi-bin/api").read_text(encoding="utf-8")
assert 'HTTP_ORIGIN' in auth_login and 'REQUEST_METHOD' in auth_login, "Login must reject cross-origin and non-POST requests"
assert 'HTTP_ORIGIN' in auth_logout and 'REQUEST_METHOD' in auth_logout, "Logout must reject cross-origin and non-POST requests"
assert 'auth-guard.sh' in language and 'HTTP_ORIGIN' in language, "Language endpoint must require an authenticated same-origin request"
assert 'CONTENT_LENGTH' in language and '-le 4096' in language, "Language endpoint must bound request bodies"
assert 'REQUEST_METHOD' in api_cgi and 'HTTP_ORIGIN' in api_cgi, "Core API proxy must enforce HTTP method and same-origin POST"
assert '[ "$request_method" = "$method" ]' in api_cgi, "Core API proxy must not execute POST actions through GET"
assert 'SameSite=Strict' in auth_login, "Session cookie must retain strict same-site policy"
assert '.values.username == "root"' in auth_guard, "Session guard must continue to require the root account"
print("CGI authentication and CSRF boundary checks passed.")

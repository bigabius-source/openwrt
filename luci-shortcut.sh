#!/bin/sh
# Install the Sulfat shortcut under LuCI -> Services without changing network settings.
set -eu
MENU_DIR=/usr/share/luci/menu.d
VIEW_DIR=/www/luci-static/resources/view/sulfat
mkdir -p "$MENU_DIR" "$VIEW_DIR"
cat > "$MENU_DIR/luci-app-sulfat.json" <<'JSON'
{
  "admin/services/sulfat": {
    "title": "Sulfat",
    "order": 35,
    "action": {
      "type": "view",
      "path": "sulfat/redirect"
    }
  }
}
JSON
cat > "$VIEW_DIR/redirect.js" <<'JS'
'use strict';
'require view';

return view.extend({
  render: function() {
    var url = 'https://' + window.location.hostname + ':8088/';
    window.location.href = url;
    return E('div', { 'class': 'alert-message' }, [
      _('Opening Sulfat panel… '),
      E('a', { 'href': url }, _('Open Sulfat'))
    ]);
  }
});
JS
chmod 0644 "$MENU_DIR/luci-app-sulfat.json" "$VIEW_DIR/redirect.js"
echo "LuCI shortcut installed: Services → Sulfat"

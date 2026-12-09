#!/usr/bin/env bash
# Install the Claude Usage Meter: background fetcher (systemd user timer) + Plasma widget.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
mkdir -p "$UNIT_DIR"

sed "s|@SCRIPT@|$HERE/backend/fetch_usage.py|" "$HERE/backend/claude-usage-meter.service" > "$UNIT_DIR/claude-usage-meter.service"
cp "$HERE/backend/claude-usage-meter.timer" "$UNIT_DIR/"
sed "s|@SCRIPT@|$HERE/backend/keepalive.py|" "$HERE/backend/claude-usage-keepalive.service" > "$UNIT_DIR/claude-usage-keepalive.service"
cp "$HERE/backend/claude-usage-keepalive.timer" "$UNIT_DIR/"
systemctl --user daemon-reload
systemctl --user enable --now claude-usage-meter.timer
# Keep-alive pings only touch accounts with "keepalive": true in backend/config.json.
systemctl --user enable --now claude-usage-keepalive.timer
echo "Fetching usage once..."
systemctl --user start claude-usage-meter.service || true
python3 -c "import json,os;d=json.load(open(os.path.expanduser('~/.cache/claude-usage-meter/usage.json')));[print(' ',a['name'],a['status']) for a in d['accounts']]" || true

if kpackagetool6 -t Plasma/Applet -l 2>/dev/null | grep -q '^org.pstu.claudeusagemeter$'; then
    kpackagetool6 -t Plasma/Applet -u "$HERE/plasmoid"
else
    kpackagetool6 -t Plasma/Applet -i "$HERE/plasmoid"
fi
echo
echo "Done. Right-click the desktop > 'Add or Manage Widgets...' > drag 'Claude Usage Meter' onto the desktop."
echo "(If an updated widget does not show: systemctl --user restart plasma-plasmashell)"

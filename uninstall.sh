#!/usr/bin/env bash
set -uo pipefail
UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
systemctl --user disable --now claude-usage-meter.timer claude-usage-keepalive.timer
rm -f "$UNIT_DIR/claude-usage-meter.service" "$UNIT_DIR/claude-usage-meter.timer" \
      "$UNIT_DIR/claude-usage-keepalive.service" "$UNIT_DIR/claude-usage-keepalive.timer"
systemctl --user daemon-reload
kpackagetool6 -t Plasma/Applet -r org.pstu.claudeusagemeter
rm -rf "${XDG_CACHE_HOME:-$HOME/.cache}/claude-usage-meter"
echo "Removed."

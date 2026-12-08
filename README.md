<div align="center">

# Claude Usage Meter

**A KDE Plasma 6 desktop widget that shows the 5-hour and weekly usage limits of several Claude Code accounts as LED-style digital meters.**

![Plasma 6](https://img.shields.io/badge/KDE%20Plasma-6-1d99f3?logo=kde&logoColor=white)
![Python](https://img.shields.io/badge/Python-3.9%2B-3776ab?logo=python&logoColor=white)
![QML](https://img.shields.io/badge/UI-QML-41cd52?logo=qt&logoColor=white)
![No dependencies](https://img.shields.io/badge/dependencies-none-brightgreen)
![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)

[Bangla guide (বাংলা)](README.bn.md)

<img src="docs/screenshot.png" alt="Claude Usage Meter widget on the desktop showing three accounts" width="900">

</div>

---

## Features

- **One meter per account.** Watch any number of Claude Code accounts side by side, each with its own `CLAUDE_CONFIG_DIR`.
- **Two rings per meter.**
  - Outer ring: **5-hour** window usage (green → amber → red)
  - Inner ring: **weekly** usage (blue → amber → red)
- **Pace marker.** A white tick on each ring shows how much of that time window has passed. When the lit segments run ahead of the tick, you are using the limit faster than an even pace.
- **Seven-segment readouts** with ghosted unlit segments, like a hardware meter.
- **Live reset countdowns** for both windows (`4h 22m · 01:49`, `2d 11h · Fri 08:59`), updated every second.
- **Status per account:** `LIVE`, `STALE`, `OFFLINE · LAST DATA` or `LOGIN EXPIRED`. If a fetch fails, the meter keeps the last good values.
- **Uses no tokens.** The meter only reads usage data and refreshes logins. It never calls a model, so it does not use up your limits.
- **Refreshes expired logins.** It saves the new token back to `.credentials.json` the same way Claude Code does, so the `claude` CLI keeps working.
- **Panel mode.** In a panel the widget shrinks to compact colored percentages, with full details in the tooltip.
- **No dependencies.** The backend uses only the Python standard library, and the UI is plain QML.

## How it works

```
systemd --user timer (every 10 min)
        │
        ▼
backend/fetch_usage.py ──► GET api.anthropic.com/api/oauth/usage   (per account)
        │                  POST platform.claude.com/v1/oauth/token (only when a token expired)
        ▼
~/.cache/claude-usage-meter/usage.json
        ▲
        │ read every 30 s, countdowns tick every 1 s
Plasma widget (QML)  ── ↻ button ──► systemctl --user start claude-usage-meter.service
```

| Component | Path |
|---|---|
| Fetcher (Python, stdlib only) | `backend/fetch_usage.py` |
| Account list | `backend/config.json` |
| systemd user service + timer | `backend/claude-usage-meter.{service,timer}` |
| Plasma 6 widget | `plasmoid/` (`org.pstu.claudeusagemeter`) |

## Requirements

- KDE Plasma 6 (tested on 6.8, Wayland)
- Python 3.9+
- One or more Claude Code accounts, each signed in with Claude.ai OAuth (`claude` → `/login`) under its own config directory

## Installation

```bash
git clone https://github.com/epsilonnotpstu/claude-usage-meter.git
cd claude-usage-meter
# edit backend/config.json to list your accounts (see below)
./install.sh
```

Then right-click the desktop → **Add or Manage Widgets…** → drag **Claude Usage Meter** onto the desktop. To resize it, hover over the widget and drag its edge.

`install.sh` installs and starts the systemd user timer, runs one fetch right away and installs (or upgrades) the plasmoid with `kpackagetool6`.

## Configuration

### Accounts

`backend/config.json`:

```json
{
  "accounts": [
    { "name": "PSTU",   "dir": "~/.claude-pstu" },
    { "name": "PSTU-1", "dir": "~/.claude-pstu1" },
    { "name": "PSTU-2", "dir": "~/.claude-pstu2" }
  ]
}
```

`dir` is the account's `CLAUDE_CONFIG_DIR`, the folder that holds its `.credentials.json`. The widget adds a meter for each entry in the list.

### Update interval

Edit `OnUnitActiveSec=10min` in `backend/claude-usage-meter.timer`, then run `./install.sh` again. You can also fetch new data at any time with the ↻ button.

## Troubleshooting

```bash
python3 backend/fetch_usage.py                      # run a fetch by hand and print a summary
systemctl --user list-timers | grep claude-usage    # is the timer active?
journalctl --user -u claude-usage-meter.service -n 20
systemctl --user restart plasma-plasmashell         # reload the widget after editing its QML
plasmawindowed org.pstu.claudeusagemeter            # open the widget in its own window for testing
```

- **`LOGIN EXPIRED`**: the saved login can no longer be refreshed. Run `claude` once with that account's `CLAUDE_CONFIG_DIR` and sign in again.
- **`STALE`**: the widget has had no new data for more than 25 minutes. Check the timer and your network connection.

## Uninstall

```bash
./uninstall.sh
```

This removes the timer, the widget and the cached data. It does not touch your Claude credentials.

## Privacy & security

- Tokens are read from and written to each account's own `.credentials.json` (mode `0600`). They are never logged, printed or sent anywhere other than Anthropic's own endpoints.
- The cache file `~/.cache/claude-usage-meter/usage.json` holds only percentages and reset times.

## Disclaimer

This is an unofficial community project and is not affiliated with Anthropic. It uses the same usage endpoint as Claude Code's `/usage` command. That endpoint is undocumented and may change without notice.

## License

[MIT](LICENSE)

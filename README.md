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
- **Live reset countdowns** for both windows (`4h 22m · 01:49`, `2d 11h · Fri 08:59`), updated every 30 seconds.
- **Status per account:** `LIVE`, `STALE`, `OFFLINE · LAST DATA` or `LOGIN EXPIRED`. If a fetch fails, the meter keeps the last good values.
- **The meter uses no tokens.** It only reads usage data and refreshes logins. It never calls a model, so it does not use up your limits.
- **Optional keep-alive ping.** For accounts you opt in, a tiny ping (about 9 tokens) opens a new 5-hour window as soon as the last one ends, so windows run back to back, 24/7. The card shows an `AUTO` badge and when the last ping went out.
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

systemd --user timer (every 1 min)
        │
        ▼
backend/keepalive.py  reads usage.json; for "keepalive" accounts whose 5h window ended:
        ├─ fresh usage check (skip if a window is already open)
        ├─ POST api.anthropic.com/v1/messages   (Haiku, max_tokens 1, "hi")
        ├─ confirm resets_at appeared; if not, fall back to `claude --print hi`
        └─ ~/.cache/claude-usage-meter/keepalive.json → merged into usage.json
```

| Component | Path |
|---|---|
| Fetcher (Python, stdlib only) | `backend/fetch_usage.py` |
| Account list | `backend/config.json` |
| systemd user service + timer | `backend/claude-usage-meter.{service,timer}` |
| Keep-alive pinger + its timer | `backend/keepalive.py`, `backend/claude-usage-keepalive.{service,timer}` |
| Plasma 6 widget | `plasmoid/` (`org.pstu.claudeusagemeter`) |

## Project structure

```
claude-usage-meter/
├── backend/
│   ├── fetch_usage.py                     # usage fetcher + token refresh (stdlib only)
│   ├── keepalive.py                       # optional keep-alive pinger
│   ├── config.json                        # account list
│   ├── claude-usage-meter.{service,timer}
│   └── claude-usage-keepalive.{service,timer}
├── plasmoid/
│   ├── metadata.json                      # KPackage metadata (org.pstu.claudeusagemeter)
│   └── contents/ui/                       # main.qml, AccountCard.qml, Gauge.qml, SevenSeg.qml
├── docs/screenshot.png
├── install.sh
└── uninstall.sh
```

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
    { "name": "PSTU-1", "dir": "~/.claude-pstu1", "keepalive": true },
    { "name": "PSTU-2", "dir": "~/.claude-pstu2", "keepalive": true }
  ]
}
```

`dir` is the account's `CLAUDE_CONFIG_DIR`, the folder that holds its `.credentials.json`. The widget adds a meter for each entry in the list.

### Keep-alive ping

A 5-hour window only starts with your first message. With `"keepalive": true`, `backend/keepalive.py` checks every minute and, once that account's window has ended (or none is running), sends the smallest request it can: Haiku, prompt `hi`, `max_tokens: 1`. That is 8 input tokens and 1 output token. A new window opens right away. Before pinging it re-checks usage, so a window you have already started yourself is left alone. If the API ping does not open a window, it falls back to `claude --print hi`, which is reliable but costs more because the CLI sends its own system prompt. It never pings the same account more than once every 3 minutes.

To turn it off for an account, remove `"keepalive": true` (or set it to `false`). The change applies on the next run, so you do not need to reinstall.

```bash
python3 backend/keepalive.py --dry-run              # show which accounts would be pinged, send nothing
journalctl --user -u claude-usage-keepalive -n 20   # ping log
```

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

This removes both systemd user timers (fetcher and keep-alive), the widget and the cached data. It does not touch your Claude credentials.

## Privacy & security

- Tokens are read from and written to each account's own `.credentials.json` (mode `0600`). They are never logged, printed or sent anywhere other than Anthropic's own endpoints.
- The cache files `~/.cache/claude-usage-meter/usage.json` and `keepalive.json` hold only percentages, reset times and ping results.

## Disclaimer

This is an unofficial community project and is not affiliated with Anthropic. It uses the same usage endpoint as Claude Code's `/usage` command. That endpoint is undocumented and may change without notice.

## Contributing

Issues and pull requests are welcome. For larger changes, please open an issue first to discuss what you would like to change. When editing the QML, `plasmawindowed org.pstu.claudeusagemeter` is the quickest way to test the widget in isolation.

## License

Released under the [MIT License](LICENSE).

## Author

**Md. Afridi Alom Pranto** — Patuakhali Science and Technology University (PSTU), Bangladesh
GitHub: [@epsilonnotpstu](https://github.com/epsilonnotpstu)

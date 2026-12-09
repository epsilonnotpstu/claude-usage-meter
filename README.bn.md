# Claude Usage Meter — Bangla guide

[English README](README.md)

Desktop e 3 ta digital meter: `PSTU`, `PSTU-1`, `PSTU-2` account er **5-hour** ar **weekly** limit.

## Ki ki dekhay
- **Outer ring (green → amber → red)** = 5-hour usage %
- **Inner ring (blue → amber → red)** = weekly usage %
- **Sada (white) dag** = oi window er koto ta somoy par hoyeche. Jodi jolonto LED gulo dag er cheye samne chole jay, tahole apni shomoy er cheye taratari limit khoroch korchen.
- Majhkhane boro 7-segment number = 5h %, chhoto number = weekly %
- Niche: reset hote koto baki (live countdown) ar reset er time
- Status: `LIVE` (shobuj), `STALE` / `OFFLINE` (holud), `LOGIN EXPIRED` (lal)
- ↻ button e click korle sathe sathe notun data ane

## Kivabe kaj kore
- `backend/fetch_usage.py` proti **10 minute** por por (systemd user timer) Anthropic er usage endpoint theke data ane, ar `~/.cache/claude-usage-meter/usage.json` e likhe.
- Meter nije kono model call kore na, tai **meter er jonno apnar limit ba token ek totao khoroch hoy na**.
- Login token expire hole nijei refresh kore `.credentials.json` e save kore, Claude Code jevabe kore sevabei. Tai `claude` command age moto kaj korte thake.

## Auto keep-alive ping (PSTU-1, PSTU-2)
5h window shudhu prothom message pathanor por shuru hoy. `config.json` e jei account e `"keepalive": true` ache, `backend/keepalive.py` proti **1 minute** e check kore. Oi account er window sesh hole (ba kono window cholche na thakle) sathe sathe ekta chhotto ping pathay: Haiku, `hi`, `max_tokens: 1`, mane **8 input + 1 output token**. Tate notun window shuru hoye jay, 24/7.
- Ping er age abar usage check kore, tai apni nije window shuru kore thakle ping jay na.
- API ping e window na khulle `claude --print hi` diye abar chesta kore. Eita nischit kaj kore, tobe token beshi khay.
- Ek-i account e 3 minute er moddhe ekbar er beshi ping jay na.
- Widget e oi card e `AUTO` chinho ar `PING` line e shesh ping kokhon gelo seta dekhay. Holud/lal hole ping fail koreche.
- Bondho korte `config.json` theke `"keepalive": true` muche din. Reinstall lagbe na.
```bash
python3 ~/Documents/claude-usage-meter/backend/keepalive.py --dry-run   # ke ke ping pabe dekhay, kichu pathay na
journalctl --user -u claude-usage-keepalive -n 20                     # ping log
```

## Install / Uninstall
```bash
cd ~/Documents/claude-usage-meter
./install.sh      # timer chalu + widget install
./uninstall.sh    # sob muche fele
```
Widget desktop e na thakle: Desktop e right-click → **Add or Manage Widgets…** → "Claude Usage Meter" drag kore rakhun.
Resize korte widget er upor mouse rakhun, tarpor kinare dhore tanun.

## Account bodlano / notun account jog kora
`backend/config.json` edit korun:
```json
{ "accounts": [ { "name": "PSTU", "dir": "~/.claude-pstu" },
                { "name": "PSTU-1", "dir": "~/.claude-pstu1", "keepalive": true }, ... ] }
```
Widget nijei account er shonkha onujayi meter er shonkha thik kore ney.

## Update interval bodlano
`backend/claude-usage-meter.timer` e `OnUnitActiveSec=10min` bodlan, tarpor `./install.sh` abar chalan.

## Troubleshooting
```bash
python3 ~/Documents/claude-usage-meter/backend/fetch_usage.py     # haate chaliye output dekhun
systemctl --user list-timers | grep claude-usage                   # timer cholche kina
journalctl --user -u claude-usage-meter.service -n 20              # log
systemctl --user restart plasma-plasmashell                        # widget code update er por
```
`LOGIN EXPIRED` dekhale oi account e ekbar `claude` chaliye login korun.

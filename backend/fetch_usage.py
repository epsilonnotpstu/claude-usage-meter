#!/usr/bin/env python3
"""Fetch Claude 5-hour and weekly usage for several Claude Code accounts.

Writes ~/.cache/claude-usage-meter/usage.json, which the Plasma widget reads.
Only calls the usage endpoint and, when a login token has expired, the OAuth
refresh endpoint. Neither one runs the model, so neither one uses up your limits.
(The separate keepalive.py is what sends tiny pings, for accounts that opt in.)
Tokens are never printed or logged.
"""
import fcntl
import json
import os
import sys
import tempfile
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
CONFIG_FILE = HERE / "config.json"
CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "claude-usage-meter"
OUT_FILE = CACHE_DIR / "usage.json"
KEEPALIVE_FILE = CACHE_DIR / "keepalive.json"
LOCK_FILE = CACHE_DIR / ".lock"

USAGE_URL = "https://api.anthropic.com/api/oauth/usage"
TOKEN_URL = "https://platform.claude.com/v1/oauth/token"
CLIENT_ID = "9d1c250a-e61b-44d9-88ed-5944d1962f5e"
UA = "claude-usage-meter/1.0"
REFRESH_MARGIN_MS = 5 * 60 * 1000

DEFAULT_ACCOUNTS = [
    {"name": "PSTU", "dir": "~/.claude-pstu"},
    {"name": "PSTU-1", "dir": "~/.claude-pstu1"},
    {"name": "PSTU-2", "dir": "~/.claude-pstu2"},
]


def load_accounts():
    try:
        return json.loads(CONFIG_FILE.read_text())["accounts"]
    except FileNotFoundError:
        return DEFAULT_ACCOUNTS


def now_ms():
    return int(time.time() * 1000)


def atomic_write(path: Path, data: str, mode=0o600):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=path.parent, prefix=".tmp-")
    try:
        with os.fdopen(fd, "w") as f:
            f.write(data)
        os.chmod(tmp, mode)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def http_json(url, method="GET", headers=None, body=None, timeout=20):
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header("User-Agent", UA)
    req.add_header("Content-Type", "application/json")
    for k, v in (headers or {}).items():
        req.add_header(k, v)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode())


def refresh_token(cred_path: Path):
    """Exchange the refresh token for a new one and save it the way Claude Code does."""
    creds = json.loads(cred_path.read_text())
    oauth = creds["claudeAiOauth"]
    resp = http_json(TOKEN_URL, method="POST", body={
        "grant_type": "refresh_token",
        "refresh_token": oauth["refreshToken"],
        "client_id": CLIENT_ID,
    })
    # Re-read right before writing, in case Claude Code refreshed in the meantime.
    creds = json.loads(cred_path.read_text())
    oauth = creds["claudeAiOauth"]
    oauth["accessToken"] = resp["access_token"]
    if resp.get("refresh_token"):
        oauth["refreshToken"] = resp["refresh_token"]
    if resp.get("expires_in"):
        oauth["expiresAt"] = now_ms() + int(resp["expires_in"]) * 1000
    if resp.get("scope"):
        oauth["scopes"] = resp["scope"].split()
    atomic_write(cred_path, json.dumps(creds), mode=0o600)
    return oauth["accessToken"]


def get_token(cred_path: Path, force_refresh=False):
    oauth = json.loads(cred_path.read_text())["claudeAiOauth"]
    if force_refresh or oauth.get("expiresAt", 0) < now_ms() + REFRESH_MARGIN_MS:
        return refresh_token(cred_path), True
    return oauth["accessToken"], False


def fetch_usage(token):
    return http_json(USAGE_URL, headers={
        "Authorization": f"Bearer {token}",
        "anthropic-beta": "oauth-2025-04-20",
    })


def window(d):
    if not d:
        return None
    pct = d.get("utilization_precise")
    if pct is None:
        pct = d.get("utilization")
    return {"pct": pct, "resets_at": d.get("resets_at")}


def account_usage(acc, previous):
    name = acc["name"]
    cred_path = Path(os.path.expanduser(acc["dir"])) / ".credentials.json"
    result = {"name": name, "status": "ok", "error": None, "refreshed": False}
    try:
        if not cred_path.exists():
            raise RuntimeError("not logged in")
        token, refreshed = get_token(cred_path)
        try:
            data = fetch_usage(token)
        except urllib.error.HTTPError as e:
            if e.code != 401 or refreshed:
                raise
            token, refreshed = get_token(cred_path, force_refresh=True)
            data = fetch_usage(token)
        result["refreshed"] = refreshed
        result["five_hour"] = window(data.get("five_hour"))
        result["seven_day"] = window(data.get("seven_day"))
        result["fetched_at"] = datetime.now(timezone.utc).isoformat()
    except Exception as e:  # keep the last good numbers, flag them as stale
        msg = f"HTTP {e.code}" if isinstance(e, urllib.error.HTTPError) else str(e)[:120]
        if isinstance(e, urllib.error.HTTPError) and e.code in (400, 401):
            result["status"] = "expired"
            msg = "login expired - run claude in this account"
        else:
            result["status"] = "error"
        result["error"] = msg
        prev = previous.get(name) or {}
        for k in ("five_hour", "seven_day", "fetched_at"):
            result[k] = prev.get(k)
    return result


def lock(blocking=True):
    """Serialize fetch and keep-alive runs.

    Both may refresh an account's OAuth token, and the refresh token rotates, so
    two refreshes at once can log the account out. Returns the open lock file
    (keep it open to hold the lock), or None when non-blocking and busy.
    """
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    f = open(LOCK_FILE, "w")
    try:
        fcntl.flock(f, fcntl.LOCK_EX | (0 if blocking else fcntl.LOCK_NB))
    except BlockingIOError:
        f.close()
        return None
    return f


def load_keepalive_state():
    try:
        return json.loads(KEEPALIVE_FILE.read_text())
    except Exception:
        return {}


def run():
    """Fetch every account and write usage.json. Caller must hold lock()."""
    try:
        previous = {a["name"]: a for a in json.loads(OUT_FILE.read_text())["accounts"]}
    except Exception:
        previous = {}
    ka_state = load_keepalive_state()
    accounts = []
    for acc in load_accounts():
        result = account_usage(acc, previous)
        result["keepalive"] = bool(acc.get("keepalive"))
        if result["keepalive"]:
            result["ping"] = ka_state.get(acc["name"])
        accounts.append(result)
    out = {"updated_at": datetime.now(timezone.utc).isoformat(), "accounts": accounts}
    atomic_write(OUT_FILE, json.dumps(out, indent=1), mode=0o644)
    for a in accounts:
        f = (a.get("five_hour") or {}).get("pct")
        w = (a.get("seven_day") or {}).get("pct")
        extra = " (token refreshed)" if a.get("refreshed") else ""
        print(f"{a['name']:8} 5h={f}% week={w}% status={a['status']}{extra}"
              + (f" [{a['error']}]" if a["error"] else ""))
    return 0 if all(a["status"] == "ok" for a in accounts) else 1


def main():
    with lock():
        return run()


if __name__ == "__main__":
    sys.exit(main())

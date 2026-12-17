#!/usr/bin/env python3
"""Keep the 5-hour window running back to back on accounts that opt in.

A 5-hour window only starts with the first message. This script runs every
minute (systemd user timer). For each account in config.json with
"keepalive": true it checks the cached usage.json, which costs no network call,
and when the window has ended (or none is running) it sends the smallest
possible ping, so a new window opens right away.

Ping order, as in claude-scheduler:
  api  POST /v1/messages with the OAuth token, Haiku, max_tokens=1, "hi".
       About 8 input tokens and 1 output token.
  cli  `claude --print hi` under that account's CLAUDE_CONFIG_DIR. Used only
       when the api ping did not open a window: it is reliable, but the CLI
       sends its own system prompt, so it costs far more tokens.

State goes to ~/.cache/claude-usage-meter/keepalive.json, and fetch_usage.py
merges it into usage.json for the widget. Tokens are never printed or logged.
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))  # python3 -I drops the script's dir from sys.path

import fetch_usage as fu  # noqa: E402

MESSAGES_URL = "https://api.anthropic.com/v1/messages"
MODEL = "claude-haiku-4-5-20251001"
PROMPT = "hi"
GRACE_S = 5             # ping this long after resets_at, so the new window is live
COOLDOWN_S = 3 * 60     # never ping the same account more often than this
CONFIRM_DELAYS_S = (5, 15)
CLI_TIMEOUT_S = 120
SANDBOX = fu.CACHE_DIR / "sandbox"
PING_FIELDS = ("backend", "window_until", "input_tokens", "output_tokens", "cost_usd")


def utcnow():
    return datetime.now(timezone.utc)


def parse_ts(s):
    try:
        return datetime.fromisoformat(s.replace("Z", "+00:00")) if s else None
    except ValueError:
        return None


def window_open(five_hour, now):
    reset = parse_ts((five_hour or {}).get("resets_at"))
    return reset is not None and now < reset.timestamp() + GRACE_S


def cred_path(acc):
    return Path(os.path.expanduser(acc["dir"])) / ".credentials.json"


# ------------------------------------------------------------------- pings

def ping_api(acc):
    path = cred_path(acc)
    body = {"model": MODEL, "max_tokens": 1, "messages": [{"role": "user", "content": PROMPT}]}

    def send(token):
        return fu.http_json(MESSAGES_URL, method="POST", body=body, timeout=60, headers={
            "Authorization": f"Bearer {token}",
            "anthropic-beta": "oauth-2025-04-20",
            "anthropic-version": "2023-06-01",
        })

    token, refreshed = fu.get_token(path)
    try:
        resp = send(token)
    except urllib.error.HTTPError as e:
        if e.code != 401 or refreshed:
            raise
        token, _ = fu.get_token(path, force_refresh=True)
        resp = send(token)
    usage = resp.get("usage") or {}
    return {"input_tokens": usage.get("input_tokens"), "output_tokens": usage.get("output_tokens")}


def claude_bin():
    return shutil.which("claude") or str(Path.home() / ".local/bin/claude")


def ping_cli(acc):
    SANDBOX.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, CLAUDE_CONFIG_DIR=os.path.expanduser(acc["dir"]))
    cmd = [
        claude_bin(), "--print", PROMPT,
        "--model", "haiku",
        "--output-format", "json",
        "--allowedTools", "",
        "--permission-mode", "plan",
        "--disable-slash-commands",
        "--strict-mcp-config",
        "--no-session-persistence",
        "--system-prompt", "Reply with exactly: ok",
        "--settings", json.dumps({"disableAllHooks": True}),
    ]
    proc = subprocess.run(cmd, cwd=SANDBOX, env=env, capture_output=True, text=True,
                          timeout=CLI_TIMEOUT_S)
    if proc.returncode != 0:
        raise RuntimeError(f"claude exit {proc.returncode}: {(proc.stderr or proc.stdout).strip()[:160]}")
    try:
        out = json.loads(proc.stdout)
    except json.JSONDecodeError:
        return {}
    if out.get("is_error"):
        raise RuntimeError(str(out.get("result"))[:160])
    usage = out.get("usage") or {}
    return {"input_tokens": usage.get("input_tokens"), "output_tokens": usage.get("output_tokens"),
            "cost_usd": out.get("total_cost_usd")}


def confirm_window(acc):
    """Re-read usage until resets_at shows up. Returns it, or None."""
    for delay in CONFIRM_DELAYS_S:
        time.sleep(delay)
        res = fu.account_usage(acc, {})
        reset = (res.get("five_hour") or {}).get("resets_at")
        if reset and window_open(res.get("five_hour"), time.time()):
            return reset
    return None


def keep_alive(acc, dry_run=False):
    """Ping one account if its window is closed. Returns a state record, or None."""
    fresh = fu.account_usage(acc, {})
    if fresh["status"] == "expired":
        return {"ok": False, "error": "login expired - run claude in this account"}
    if fresh["status"] != "ok":
        return {"ok": False, "error": f"usage check failed: {fresh['error']}"}
    if window_open(fresh.get("five_hour"), time.time()):
        return None  # a window is already running (maybe the user started one)
    if dry_run:
        print(f"{acc['name']:8} would ping: api {MODEL} max_tokens=1 {PROMPT!r}")
        return None

    errors = []
    for backend, fn in (("api", ping_api), ("cli", ping_cli)):
        try:
            usage = fn(acc)
        except Exception as e:
            msg = f"HTTP {e.code}" if isinstance(e, urllib.error.HTTPError) else str(e)[:160]
            errors.append(f"{backend}: {msg}")
            continue
        reset = confirm_window(acc)
        if reset:
            return {"ok": True, "backend": backend, "window_until": reset, "error": None, **usage}
        errors.append(f"{backend}: sent but no window opened")
    return {"ok": False, "error": "; ".join(errors)}


# -------------------------------------------------------------------- main

def due_accounts(state, force=False):
    """Accounts whose window has ended, judged from the cached usage.json only.

    Also drops a recorded ping failure from state when the cache shows that
    account's window is open after all (say, the user logged in again and
    started one): such an account is never due, so nothing else would clear it.
    Returns (due accounts, whether state changed)."""
    try:
        cached = {a["name"]: a for a in json.loads(fu.OUT_FILE.read_text())["accounts"]}
    except Exception:
        cached = {}
    now = time.time()
    due, changed = [], False
    for acc in fu.load_accounts():
        if not acc.get("keepalive"):
            continue
        last = parse_ts((state.get(acc["name"]) or {}).get("last_attempt_at"))
        if not force and last and now - last.timestamp() < COOLDOWN_S:
            continue
        c = cached.get(acc["name"]) or {}
        if not force and c.get("status") == "ok" and window_open(c.get("five_hour"), now):
            prev = state.get(acc["name"]) or {}
            if prev.get("ok") is False:
                state[acc["name"]] = {k: v for k, v in prev.items() if k not in ("ok", "error")}
                changed = True
            continue
        due.append(acc)
    return due, changed


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--dry-run", action="store_true", help="show what would be pinged, send nothing")
    ap.add_argument("--force", action="store_true", help="ignore the cache and cooldown (still skips open windows)")
    args = ap.parse_args()

    held = fu.lock(blocking=False)
    if held is None:
        print("another fetch/keep-alive run is busy; skipping")
        return 0
    with held:
        state = fu.load_keepalive_state()
        due, cleared = due_accounts(state, force=args.force)
        if not due:
            if cleared and not args.dry_run:
                fu.atomic_write(fu.KEEPALIVE_FILE, json.dumps(state, indent=1), mode=0o644)
                fu.run()  # put the cleared state in usage.json for the widget
                print("cleared stale ping errors")
            print("no window to open")
            return 0

        pinged = False
        for acc in due:
            rec = keep_alive(acc, dry_run=args.dry_run)
            if args.dry_run:
                continue
            prev = state.get(acc["name"]) or {}
            now = utcnow().isoformat()
            if rec is None:
                # Window already open: remember we looked and keep the last ping's
                # info, but drop an old failure, which is no longer true.
                if prev.get("ok") is False:
                    prev = {k: v for k, v in prev.items() if k not in ("ok", "error")}
                state[acc["name"]] = {**prev, "last_attempt_at": now}
                print(f"{acc['name']:8} window already open")
                continue
            pinged = True
            if rec["ok"]:  # a new ping replaces the last one's tokens and cost
                prev = {k: v for k, v in prev.items() if k not in PING_FIELDS}
            entry = {**prev, **rec, "last_attempt_at": now}
            if rec["ok"]:
                entry["last_ping_at"] = now
            state[acc["name"]] = entry
            if rec["ok"]:
                print(f"{acc['name']:8} window opened via {rec['backend']} "
                      f"({rec.get('input_tokens')} in / {rec.get('output_tokens')} out tokens), "
                      f"resets {rec['window_until']}")
            else:
                print(f"{acc['name']:8} ping FAILED: {rec['error']}")

        if not args.dry_run:
            fu.atomic_write(fu.KEEPALIVE_FILE, json.dumps(state, indent=1), mode=0o644)
            if pinged:
                fu.run()  # refresh usage.json so the widget shows the new window now
    return 0


if __name__ == "__main__":
    sys.exit(main())

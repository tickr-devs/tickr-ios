"""Local check server for the chart's replay: passes GETs on to a running `tickr demo` and adds one
finished day before the demo's day. Loopback only; no command is passed on.
Address http://127.0.0.1:8791/<state>, state: ok | empty (no bars) | failed (journal unreadable) | slow."""
import json, random, subprocess, sys, time, urllib.error, urllib.request
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit
from zoneinfo import ZoneInfo

UP = sys.argv[1] if len(sys.argv) > 1 else "http://127.0.0.1:8776"
NY = ZoneInfo("America/New_York")

def up(path):
    try:
        with urllib.request.urlopen(UP + path, timeout=60) as r: return r.status, r.read()
    except urllib.error.HTTPError as e: return e.code, e.read()

def ts(t): return t.astimezone(timezone.utc).strftime("%Y-%m-%dT%H:%M:%S.000Z")

KEPT = [0.0, None]

def past():
    """`read_past`, at most once a minute."""
    if time.monotonic() - KEPT[0] > 60 or KEPT[1] is None: KEPT[:] = [time.monotonic(), read_past()]
    return KEPT[1]

def read_past():
    """The weekday before the demo's newest day, and the symbols of that day."""
    days = json.loads(up("/days")[1])["days"]
    newest = max(d["day"] for d in days)
    day = datetime.fromisoformat(newest) - timedelta(days=1)
    while day.weekday() > 4: day -= timedelta(days=1)
    symbols = json.loads(up(f"/days/{newest}")[1])["bar_symbols"][:6] or ["ABCD"]
    return day.strftime("%Y-%m-%d"), symbols, days

def bars(day, symbol):
    rnd = random.Random(day + symbol); price = 4 + rnd.random() * 8
    at = datetime.fromisoformat(day + "T09:30").replace(tzinfo=NY); out = []
    for i in range(390):
        drift = 0.004 if 30 < i < 95 else -0.0015 if 95 <= i < 160 else 0.0003
        o = price; c = max(0.5, o * (1 + drift + rnd.gauss(0, 0.005)))
        h = max(o, c) * (1 + abs(rnd.gauss(0, 0.0025))); l = min(o, c) * (1 - abs(rnd.gauss(0, 0.0025)))
        if rnd.random() > 0.02:
            out.append({"start": ts(at + timedelta(minutes=i)), "open": f"{o:.2f}", "high": f"{max(h, o, c):.2f}",
                        "low": f"{l:.2f}", "close": f"{c:.2f}", "volume": str(int(4000 + 60000 * rnd.random() ** 3))})
        price = c
    return out

def trades(day, symbol):
    b = {x["start"]: x for x in bars(day, symbol)}; keys = sorted(b)
    fixture = []; events = []
    for n, (buy, sell) in enumerate([(35, 92), (170, 201)]):
        k1, k2 = keys[buy], keys[sell]; e, x = float(b[k1]["close"]), float(b[k2]["close"])
        t1 = datetime.fromisoformat(k1.replace("Z", "+00:00")) + timedelta(seconds=59)
        t2 = datetime.fromisoformat(k2.replace("Z", "+00:00")) + timedelta(seconds=30)
        qty = 80; gross = f"{(x - e) * qty:.2f}"; stop = f"{e * 0.965:.2f}"
        fixture.append({"trade_id": f"p-{symbol}-{n}", "symbol": symbol, "quantity": str(qty), "entry_price": f"{e:.2f}",
            "exit_price": f"{x:.2f}", "opened_at": ts(t1), "closed_at": ts(t2), "exit_reason": "stop", "stop_price": stop,
            "planned_loss_usd": "50", "result_gross_usd": gross, "stop_confirmed_after_seconds": "1.250", "mae_usd": None,
            "mfe_usd": None, "entry": {"client_order_id": None, "intent_at": None, "sent_at": None, "send_outcome": None,
            "latest_outcome": None, "sends": None, "filled_at": None}, "entry_cause": None, "prices_after": [],
            "prices_after_cause": None, "overshoot_usd": None, "overshoot_r": None, "overshoot_cause": None,
            "strategy": None, "code_version": None, "result_net_usd": None, "entry_cause_codes": [],
            "prices_after_cause_codes": [], "overshoot_cause_codes": []})
        def event(kind, at, price=None, stop_price=None):
            events.append({"seq": 0, "at": ts(at), "kind": kind, "symbol": symbol, "leg": None, "quantity": str(qty),
                "price": price, "stop_price": stop_price, "subject": None, "cause": None, "cause_codes": []})
        event("entry-sent", t1 - timedelta(seconds=2), f"{e:.2f}", stop)
        high = e
        for k in keys[buy + 1:sell]:
            if float(b[k]["high"]) > high * 1.02:
                high = float(b[k]["high"])
                event("stop-moved", datetime.fromisoformat(k.replace("Z", "+00:00")) + timedelta(seconds=40),
                      None, f"{max(float(stop), high * 0.965):.2f}")
    return fixture, events

class H(BaseHTTPRequestHandler):
    def send(self, code, body):
        body = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(code); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_GET(self):
        _, state, *rest = self.path.split("/", 2); path = "/" + (rest[0] if rest else "")
        if self.headers.get("Upgrade"): return self.send(404, {"error": "not_found", "cause": "no socket here", "api_version": 1})
        url = urlsplit(path); q = {k: v[0] for k, v in parse_qs(url.query).items()}
        if state == "look" and path in ("/dark", "/light"):
            done = subprocess.run(["xcrun", "simctl", "ui", "booted", "appearance", path[1:]], timeout=60)
            return self.send(200 if done.returncode == 0 else 500, {"look": path[1:]})
        day, symbols, days = past(); asked = q.get("day") or q.get("date")
        if url.path == "/days":
            code, body = up(path); doc = json.loads(body); like = dict(doc["days"][0])
            t = [x for s in symbols[:2] for x in trades(day, s)[0]]; wins = sum(float(x["result_gross_usd"]) > 0 for x in t)
            like.update(day=day, trades=len(t), wins=wins, losses=len(t) - wins, has_bars=True, result_net_usd=None,
                        result_gross_usd=f"{sum(float(x['result_gross_usd']) for x in t):.2f}")
            doc["days"] = sorted([d for d in doc["days"] if d["day"] != day] + [like], key=lambda d: d["day"], reverse=True)
            return self.send(200, doc)
        if url.path == f"/days/{day}":
            t = [x for s in symbols[:2] for x in trades(day, s)[0]]
            if state == "slow": time.sleep(8)
            return self.send(200, {"environment": "sandbox", "day": day, "trades": t, "bar_symbols": symbols, "api_version": 1,
                "result_gross_usd": f"{sum(float(x['result_gross_usd']) for x in t):.2f}", "result_net_usd": None})
        if asked == day and url.path == "/bars":
            return self.send(200, {"environment": "sandbox", "symbol": q["symbol"], "day": day, "api_version": 1,
                                   "bars": [] if state == "empty" else bars(day, q["symbol"])})
        if asked == day and url.path == "/events":
            ev = sorted((x for s in symbols[:2] for x in trades(day, s)[1]), key=lambda x: x["at"])
            for i, x in enumerate(ev): x["seq"] = i + 1
            bad = state == "failed"
            return self.send(200, {"day": day, "events": [] if bad else ev, "api_version": 1,
                                   "cause": "journal unreadable: journal row 812" if bad else None})
        self.send(*up(path))
    def do_POST(self): self.send(404, {"error": "not_found", "cause": "no commands here", "api_version": 1})
    def log_message(self, *a): pass

if __name__ == "__main__": ThreadingHTTPServer(("127.0.0.1", 8791), H).serve_forever()

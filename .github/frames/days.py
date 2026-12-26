"""Recorded days A (12-22 as the demo has it), B (12-18, not clean), C (12-21, a poor day), and today's position per state
(/flat, /open, /nostop). Address: http://127.0.0.1:<port>/f/<state>."""
import argparse, json, time, urllib.error, urllib.request
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlsplit
B, C = "2026-12-18", "2026-12-21"
OPENED = {}
def ts(t): return t.astimezone(timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")
def parse(s): return datetime.fromisoformat(s.replace("Z", "+00:00"))
def upstream(path):
    for attempt in range(12):
        try:
            with urllib.request.urlopen(UP + path, timeout=60) as r: return r.status, r.read()
        except urllib.error.HTTPError as e: return e.code, e.read()
        except (urllib.error.URLError, ConnectionError):
            if attempt == 11: raise
            time.sleep(0.05 * (attempt + 1))
def held(state): return {"open": ("MVLD", "400", "2.4100", "2.5830", "2.3300", "verified"),
                         "nostop": ("QRTZ", "250", "7.8800", "7.6150", "7.5200", "missing")}.get(state)
def status(doc, state):
    s, now, p = doc.get("status"), parse(doc["served_at"]), held(state)
    if not s or not p: return doc
    sym, qty, entry, last, stop, st = p; opened = OPENED.setdefault(sym, now - timedelta(minutes=6))
    s["positions"] = [{"symbol": sym, "quantity": qty, "entry_price": entry, "opened_at": ts(opened),
        "stop": {"state": st, "price": None if st == "missing" else stop, "client_order_id": f"qa-{sym}-s" if st == "verified" else None},
        "entry": {"client_order_id": f"qa-{sym}-e", "intent_at": ts(opened), "sent_at": ts(opened + timedelta(milliseconds=40)), "send_outcome": "acknowledged",
                  "latest_outcome": "acknowledged", "sends": 1, "filled_at": ts(opened + timedelta(seconds=1.6))},
        "entry_cause": None, "entry_cause_codes": []}]
    s["position"] = s["positions"][0]; s["open_reservations_usd"] = "50"; s["entry_block"] = None
    for k in ("working_entries", "mismatches", "closes", "fences"): s[k] = []
    return doc
def quotes(doc, state):
    q, now, p = doc.get("quotes"), parse(doc["served_at"]), held(state)
    if q and p:
        q.update(written_at=ts(now), stream_received_at=ts(now))
        q["quotes"] = [{"symbol": p[0], "bid": p[3], "ask": str(round(float(p[3]) * 1.002, 4)), "quoted_at": ts(now - timedelta(seconds=1)), "received_at": ts(now - timedelta(milliseconds=600))}]
    return doc
def cause(day):
    at, end = f"{day}T16:12:00.000Z", f"{day}T16:16:00.000Z"
    codes = [{"code": "fence", "params": {"fence": "quantity-mismatch:t-0006", "fence_code": "quantity_mismatch", "held": "3", "expected": "2"}}]
    text = "quantity-mismatch:t-0006: broker holds 3, Detail says 2"
    return {"kind": "reconcile_mismatch", "text": text, "journal_seqs": [841], "count": 1, "text_codes": codes, "symbols": ["HLQN"], "first_at": at, "last_at": at,
            "impact_seconds": 240, "occurrences": [{"at": at, "ended_at": end, "symbol": "HLQN", "text": text, "text_codes": codes}]}
def days(doc, state):
    for d in doc["days"]:
        if d["day"] == B: d["clean"].update(verdict="not_clean", cause=None, causes=[cause(B)])
        if d["day"] == C: d.update(trades=0, wins=0, losses=0, result_gross_usd="0", result_net_usd="0", has_bars=False, parts=["events"])
    return doc
def day(doc, state):
    if doc["day"] == C: doc.update(trades=[], result_gross_usd="0", result_net_usd="0", bar_symbols=[], max_daily_loss_usd=None)
    return doc
class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def answer(self, code, body):
        self.send_response(code); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_GET(self):
        _, _, state, rest = self.path.split("/", 3); path = "/" + rest; url = urlsplit(path)
        if self.headers.get("Upgrade"): return self.answer(404, b"{}")
        if C in (parse_qs(url.query).get("date") or [""])[0] and url.path in ("/flow", "/movers", "/watching", "/skipped", "/symbols", "/decisions", "/observers", "/bars"):
            return self.answer(404, json.dumps({"error": "not_found", "cause": "not recorded", "api_version": 1, "cause_codes": []}).encode())
        code, body = upstream(path)
        change = {"/status": status, "/quotes": quotes, "/days": days}.get(url.path) or (day if url.path.startswith("/days/") else None)
        self.answer(code, json.dumps(change(json.loads(body), state)).encode() if code == 200 and change else body)
    def log_message(self, *a): pass
if __name__ == "__main__":
    p = argparse.ArgumentParser(); p.add_argument("--upstream"); p.add_argument("--port", type=int); a = p.parse_args(); UP = a.upstream
    ThreadingHTTPServer.request_queue_size = 128; ThreadingHTTPServer(("127.0.0.1", a.port), Handler).serve_forever()

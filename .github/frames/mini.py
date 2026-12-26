import argparse, json, time, urllib.error, urllib.request
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
MANY = [("MVLD", "400", "2.4100", "2.5830", "2.3300", "verified"), ("QRTZ", "250", "7.8800", "7.6150", "7.5200", "verified"),
        ("ZNTH", "3200", "0.3127", "0.3391", "0.2950", "verified"), ("ABCD", "90", "11.0500", "11.0500", "10.6000", "verified"),
        ("WXYZ", "1", "998.4000", "1012.7500", "970.0000", "verified"), ("EFGHI", "5000", "0.1999", "0.1874", "0.1850", "pending"),
        ("KLMN", "120", "8.2500", "8.9900", "7.9000", "watched"), ("OPQR", "75", "13.0000", "12.1000", "12.4000", "missing")]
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
def position(p, opened):
    sym, qty, entry, last, stop, st = p; opened = OPENED.setdefault(sym, opened)
    return {"symbol": sym, "quantity": qty, "entry_price": entry, "opened_at": ts(opened),
            "stop": {"state": st, "price": None if st == "missing" else stop, "client_order_id": f"qa-{sym}-s" if st in ("verified", "pending") else None},
            "entry": {"client_order_id": f"qa-{sym}-e", "intent_at": ts(opened), "sent_at": ts(opened + timedelta(milliseconds=40)), "send_outcome": "acknowledged",
                      "latest_outcome": "acknowledged", "sends": 1, "filled_at": ts(opened + timedelta(seconds=1.6))},
            "entry_cause": None, "entry_cause_codes": []}
def status(doc):
    s, now = doc.get("status"), parse(doc["served_at"])
    if not s: return doc
    s["positions"] = [position(p, now - timedelta(minutes=6 + 7 * i)) for i, p in enumerate(MANY)]
    s["open_reservations_usd"] = str(50 * len(MANY)); s["entry_block"] = None
    for k in ("working_entries", "mismatches", "closes", "fences"): s[k] = []
    s["protection_in_force"] = [dict(p, value="20") if p["key"] == "risk.max_open_positions" else p for p in s.get("protection_in_force") or []]
    s["position"] = s["positions"][0]
    return doc
def quotes(doc):
    q, now = doc.get("quotes"), parse(doc["served_at"])
    if not q: return doc
    q.update(written_at=ts(now), stream_received_at=ts(now))
    q["quotes"] = [{"symbol": p[0], "bid": p[3], "ask": str(round(float(p[3]) * 1.002, 4)), "quoted_at": ts(now - timedelta(seconds=1)),
                    "received_at": ts(now - timedelta(milliseconds=600))} for p in MANY]
    return doc
def account(doc):
    a, now = doc.get("account"), parse(doc["served_at"])
    if not a: return doc
    for k in ("read_at", "balance_read_at", "fills_read_at"):
        if a.get(k): a[k] = ts(now - timedelta(seconds=4))
    rows, orders, value, gain = [], [], 0.0, 0.0
    for sym, qty, entry, last, stop, st in MANY:
        mv, pl = float(qty) * float(last), float(qty) * (float(last) - float(entry)); value += mv; gain += pl
        rows.append({"symbol": sym, "quantity": qty, "avg_price": entry, "last_price": last, "market_value_usd": f"{mv:.2f}", "unrealized_pl_usd": f"{pl:.2f}", "day_pl_usd": f"{pl:.2f}"})
        if st in ("verified", "pending"):
            orders.append({"client_order_id": f"qa-{sym}-s", "symbol": sym, "side": "SELL", "type": "STOP_LOSS", "status": "ACCEPTED", "quantity": qty, "limit_price": None, "stop_price": stop, "ours": True})
    a.update(positions=rows, orders=orders, positions_value_usd=f"{value:.2f}", unrealized_pl_usd=f"{gain:.2f}")
    return doc
BORN = datetime.now(timezone.utc) - timedelta(minutes=4)
def silent(bare, doc):
    if bare == "/status" and doc.get("status"):
        now = parse(doc["served_at"])
        doc.update(stale=True, age_seconds=f"{(now - BORN).total_seconds():.3f}")
        doc["status"]["written_at"] = ts(BORN); doc["status"]["freshness"]["last_broker_read_at"] = ts(BORN)
    if bare == "/quotes" and doc.get("quotes"):
        doc["quotes"].update(written_at=ts(BORN), stream_received_at=ts(BORN))
        for q in doc["quotes"]["quotes"]: q.update(quoted_at=ts(BORN), received_at=ts(BORN))
    if bare == "/account" and doc.get("account"):
        doc["stale"] = True
        for k in ("read_at", "balance_read_at", "fills_read_at"):
            if doc["account"].get(k): doc["account"][k] = ts(BORN)
    return doc
CUTS = {}
class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def answer(self, code, body):
        self.send_response(code); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def do_GET(self):
        state = self.path.split("/")[2]
        if state.startswith("cut"):
            first = CUTS.setdefault(state, time.time())
            if time.time() - first > 150: self.close_connection = True; return
        path = "/" + self.path.split("/", 3)[3]; bare = path.split("?")[0]
        if self.headers.get("Upgrade"): return self.answer(404, b"{}")
        if state == "closing" and bare == "/bars" and "symbol=MVLD" in path:
            now = datetime.now(timezone.utc).replace(second=0, microsecond=0)
            rows = [("2.41", "2.60", "2.38", "2.55"), ("2.55", "12.00", "2.50", "11.80"), ("11.80", "30.09", "11.70", "29.71"), ("29.71", "29.80", "29.50", "29.71")]
            day = path.split("day=")[1].split("&")[0] if "day=" in path else now.date().isoformat()
            return self.answer(200, json.dumps({"environment": "sandbox", "symbol": "MVLD", "day": day, "api_version": 1, "bars": [
                dict(zip(("open", "high", "low", "close"), row), start=ts(now - timedelta(minutes=5 - i)), volume="1000") for i, row in enumerate(rows)]}).encode())
        code, body = upstream(path); change = {"/status": status, "/quotes": quotes, "/account": account}.get(bare)
        if code == 200 and change:
            doc = change(json.loads(body))
            if self.path.split("/")[2] == "silent": doc = silent(bare, doc)
            if self.path.split("/")[2] == "blocked" and bare == "/status" and doc.get("status"):
                doc["status"]["entry_block"] = {"cause": "daily_loss_limit", "text": "Daily loss limit", "attention": True, "params": {}}
                doc["status"]["positions"] = doc["status"]["positions"][:2]
            if state == "closing" and bare == "/status" and doc.get("status"):
                first = doc["status"]["positions"][0]; first["stop"] = {"state": "missing", "price": None, "client_order_id": None}
                doc["status"]["closes"] = [{"symbol": first["symbol"], "step": "selling", "sold_quantity": "0", "since": None}]
            body = json.dumps(doc).encode()
        self.answer(code, body)
    def log_message(self, *a): pass
if __name__ == "__main__":
    p = argparse.ArgumentParser(); p.add_argument("--upstream"); p.add_argument("--port", type=int); a = p.parse_args(); UP = a.upstream
    ThreadingHTTPServer.request_queue_size = 128; ThreadingHTTPServer(("127.0.0.1", a.port), Handler).serve_forever()

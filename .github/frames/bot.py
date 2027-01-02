"""A pretend bot for pictures: the app API on 127.0.0.1:8811 from a running `tickr demo`. Address:
http://127.0.0.1:8811/<session>/<start>, start = flat | open (two positions) | exit (one beside a sale). It obeys commands in the bot's own order.
GET /<session>/__ctl?bot=stopped&pause=1&flow_delay=8&cut=now|post|no sets a state: `flow_delay` holds the first
flow reads back for that many seconds, `cut` drops every connection from now on or from the next command on.
GET /<session>/__log says what happened. This branch is never merged."""
import argparse, json, socket, threading, time, urllib.error, urllib.parse, urllib.request, uuid
from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

UP = "http://127.0.0.1:8776"
TWO = [("MVLD", "400", "2.4100", "2.5830", "2.3300", "verified"), ("QRTZ", "250", "7.8800", "7.6150", "7.5200", "verified")]
def ts(t): return t.astimezone(timezone.utc).isoformat(timespec="milliseconds").replace("+00:00", "Z")
def parse(s): return datetime.fromisoformat(s.replace("Z", "+00:00"))
def upstream(path):
    try:
        with urllib.request.urlopen(UP + path, timeout=60) as r: return r.status, r.read()
    except urllib.error.HTTPError as e: return e.code, e.read()
def pos_doc(p, opened):
    sym, qty, entry, last, stop, st = p
    e = {"client_order_id": f"qa-{sym}-e", "intent_at": ts(opened), "sent_at": ts(opened + timedelta(milliseconds=40)),
         "send_outcome": "acknowledged", "latest_outcome": "acknowledged", "sends": 1,
         "filled_at": ts(opened + timedelta(seconds=1.6))}
    return {"symbol": sym, "quantity": qty, "entry_price": entry, "opened_at": ts(opened),
            "stop": {"state": st, "price": None if st == "missing" else stop,
                     "client_order_id": f"qa-{sym}-s" if st in ("verified", "pending") else None},
            "entry": e, "entry_cause": None, "entry_cause_codes": []}
def block(cause, text, attention): return {"cause": cause, "text": text, "attention": attention, "params": {}}

TAKE, DRAIN, HOST, RECOVER, SELL, BUY, CONFIRM = 3, 6, 10, 15, 6, 20, 3
S = {}
LOCK = threading.RLock()

def sess(name, start):
    with LOCK:
        if name not in S and start == "buy": threading.Thread(target=buyer, args=(name,), daemon=True).start()
        return S.setdefault(name, {"start": start, "bot": "running", "pause": False, "since": {}, "progress": None, "last": None,
            "held": [] if start == "flat" else beside_exit() if start == "exit" else list(TWO[:1] if start == "buy" else TWO), "bought": {}, "closing": [], "cut": "no", "flow_delay": 0.0, "flow_first": None, "cmds": [], "commands": [], "log": [], "t0": time.time()})

def beside_exit():
    """400 MVLD bought near the exit of the demo's newest MVLD trade, so both labels ask for one place on the chart."""
    day = max(d["day"] for d in json.loads(upstream("/days")[1])["days"])
    out = [t for t in json.loads(upstream(f"/days/{day}")[1])["trades"] if t["symbol"] == "MVLD"][-1]
    at = float(out["exit_price"])
    return [("MVLD", "400", f"{at - 0.08:.2f}", f"{at + 0.5:.2f}", f"{at - 0.7:.2f}", "verified")]

def buyer(name):
    """Buys the symbol of TWO that is not held, while the bot runs unpaused; ends when the session is reset."""
    time.sleep(1); s = S.get(name)
    while s is not None and S.get(name) is s:
        time.sleep(BUY)
        with LOCK:
            free = [p for p in TWO if p[0] not in [h[0] for h in s["held"]]]
            if s["bot"] == "running" and not s["pause"] and not s["closing"] and free:
                s["held"] = s["held"] + [free[0]]; s["bought"][free[0][0]] = time.time(); say(s, "bought " + free[0][0])

def waits(s, sym): return time.time() - s["bought"].get(sym, 0) < CONFIRM
def fence(kind, sym, text, code, params, now):
    return {"kind": f"{kind}:{sym}", "since": ts(now), "text": text, "code": code, "params": params}

def say(s, what): s["log"].append([round(time.time() - s["t0"], 1), what])

def record(s, c, outcome, cause=None):
    now = ts(server_now())
    c["result"] = {"command_id": c["id"], "kind": c["kind"], "requested_at": c["doc"]["requested_at"], "processed_at": now,
                   "outcome": outcome, "cause": cause, "cause_codes": []}
    say(s, f"{c['kind']} {outcome}")

def server_now(): return parse(json.loads(upstream("/status")[1])["served_at"])

def step(s, c, name):
    s["progress"] = {"command_id": c["id"], "mode": c["body"].get("mode"), "step": name, "since": ts(server_now())}
    say(s, "step " + name)

def sell(s, symbols):
    s["closing"] = symbols; say(s, f"selling {symbols}"); time.sleep(SELL)
    s["held"] = [p for p in s["held"] if p[0] not in symbols]; s["closing"] = []; say(s, f"sold {symbols}")

def obey(s, c):
    time.sleep(TAKE)
    k, body = c["kind"], c["body"]
    if s["bot"] != "running": return record(s, c, "refused", "the bot is stopping")
    if s["start"] == "refuse": return record(s, c, "refused", "no closing order is sent now: outside the regular session")
    if k == "entry-stop-on": s["pause"] = True; return record(s, c, "done")
    if k == "entry-stop-off": s["pause"] = False; return record(s, c, "done")
    if k == "flatten":
        record(s, c, "done"); return sell(s, [body["symbol"]] if body.get("symbol") else [p[0] for p in s["held"]])
    if k == "emergency":
        s["pause"] = True; record(s, c, "done"); return sell(s, [p[0] for p in s["held"]])
    if k == "stop-bot":
        if body.get("mode") == "close_and_stop" and s["held"]:
            s["pause"] = True; step(s, c, "closing_positions"); sell(s, [p[0] for p in s["held"]]); step(s, c, "positions_closed"); time.sleep(TAKE)
        record(s, c, "done"); step(s, c, "stopping"); s["bot"] = "stopping"; time.sleep(DRAIN)
        step(s, c, "stopped"); s["bot"] = "stopped"; s["last"] = server_now(); say(s, "bot stopped")
        return
    record(s, c, "refused", "not in this check")

def start(s):
    time.sleep(HOST); s["bot"] = "starting"; s["progress"] = None; s["last"] = server_now(); say(s, "bot starting")
    time.sleep(RECOVER); s["bot"] = "running"; say(s, "bot running")

def status(doc, state, name):
    s = sess(name, state)
    with LOCK:
        st = doc["status"]; now = parse(doc["served_at"])
        ps, fences = [], []
        for p in s["held"]:
            sym, qty = p[0], p[1]
            bought = s["bought"].get(sym)
            # One time for the whole life of a position: a new one is another trade to the app, with a new close card.
            opened = s.setdefault("opened", {}).setdefault((sym, bought), now - (timedelta(seconds=time.time() - bought + 1.6) if bought else timedelta(minutes=9)))
            if sym in s["closing"]:
                p = p[:5] + ("missing",)
                fences.append(fence("closing", sym, f"a close sells {qty} of {qty}; no stop while it works", "close_selling",
                                    {"selling": qty, "expected": qty}, now))
            elif waits(s, sym):
                p = p[:5] + ("pending",)
                fences.append(fence("unprotected", sym, f"verified stop covers 0 of {qty}", "stop_covers_part",
                                    {"verified": "0", "expected": qty}, now))
            ps.append(pos_doc(p, opened))
        for k in ("working_entries", "mismatches", "fences"): st[k] = []
        if s["pause"]:
            fences.insert(0, {"kind": "entry-stop", "since": ts(now), "text": "Entries stopped by the operator", "code": "", "params": {}})
        kinds = {f["kind"] for f in fences}
        s["since"] = {k: s["since"].get(k, ts(now)) for k in kinds}
        for f in fences: f["since"] = s["since"][f["kind"]]
        st["fences"] = fences
        st["open_reservations_usd"] = str(50 * len(ps))
        st["positions"] = ps; st["position"] = ps[0] if ps else None
        st["bot_state"] = s["bot"]; st["entry_stop"] = s["pause"]
        st["entry_block"] = (block("bot_" + s["bot"], f"The bot is {s['bot']}.", s["bot"] == "stopped") if s["bot"] != "running"
                             else block("entry_stop", "Entries stopped by the operator.", False) if s["pause"]
                             else dict(block(fences[0]["kind"].split(":")[0], fences[0]["kind"] + ": " + fences[0]["text"], True),
                                       params={"fence": fences[0]["code"], **fences[0]["params"]}) if fences else None)
        st["closes"] = [{"symbol": x, "step": "selling", "sold_quantity": "0", "since": None} for x in s["closing"]]
        st["stop_progress"] = dict(s["progress"], open_trades=len(ps)) if s["progress"] else None
        st["recent_commands"] = [c["result"] for c in s["cmds"] if c["result"]][::-1]
        if s["bot"] in ("stopped", "starting"):   # no status is written meanwhile
            age = (now - s["last"]).total_seconds()
            st["written_at"] = ts(s["last"]); st["freshness"]["last_broker_read_at"] = ts(s["last"]); doc["age_seconds"] = f"{age:.1f}"; doc["stale"] = age > 15
        return doc

class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def send(self, code, doc):
        body = doc if isinstance(doc, bytes) else json.dumps(doc).encode()
        self.send_response(code); self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body))); self.end_headers(); self.wfile.write(body)
    def route(self):
        p = self.path.split("/", 3)
        return p[1], p[2].split("?")[0], "/" + (p[3] if len(p) > 3 else "")
    def error(self, code, error, cause): self.send(code, {"error": error, "cause": cause, "api_version": 1, "cause_codes": []})
    def log_message(self, *a): pass
    def drop(self):
        self.close_connection = True
        self.connection.shutdown(socket.SHUT_RDWR)
    def control(self, name, query):
        s = sess(name, "open"); asked = dict(urllib.parse.parse_qsl(query))
        if "bot" in asked: s["bot"] = asked["bot"]; s["last"] = server_now()
        if "pause" in asked: s["pause"] = asked["pause"] == "1"
        if "flow_delay" in asked: s["flow_delay"] = float(asked["flow_delay"])
        if "cut" in asked: s["cut"] = asked["cut"]
        say(s, f"control {asked}"); self.send(200, asked)
    def do_GET(self):
        if self.path.split("/")[2].split("?")[0] == "__ctl":
            return self.control(self.path.split("/")[1], self.path.partition("?")[2])
        name, state, path = self.route(); bare = path.split("?")[0]
        if state == "__reset":
            S.pop(name, None); return self.send(200, {"reset": name})
        if state == "__log": return self.send(200, S.get(name, {}).get("log", []))
        s = sess(name, state)
        if s["cut"] == "now": return self.drop()
        if bare == "/flow" and s["flow_delay"]:
            s["flow_first"] = s["flow_first"] or time.time()
            time.sleep(max(0, s["flow_first"] + s["flow_delay"] - time.time()))
        if self.headers.get("Upgrade"): return self.error(404, "not_found", "no socket here")
        if bare == "/commands/pending": return self.send(200, {"commands": [c["doc"] for c in s["cmds"] if not c["result"]], "api_version": 1})
        if bare == "/commands/receipt":
            hit = next((c for c in s["cmds"] if c["key"] == self.headers.get("Idempotency-Key")), None)
            return self.send(200, {"queued": bool(hit), "accepted": {"command": hit["doc"], "warning": None, "api_version": 1} if hit else None, "api_version": 1})
        code, body = upstream(path)
        if code == 200 and bare == "/status": body = json.dumps(status(json.loads(body), state, name)).encode()
        self.send(code, body)
    def do_POST(self):
        name, state, path = self.route(); s = sess(name, state)
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or b"{}")
        if s["cut"] == "post": s["cut"] = "now"; say(s, f"dropped {path}")
        if s["cut"] == "now": return self.drop()
        served = ts(server_now())
        if path == "/commands/start-bot":
            say(s, "START accepted"); threading.Thread(target=start, args=(s,), daemon=True).start()
            return self.send(202, {"requested_at": served, "stop_marker_cleared": True, "api_version": 1})
        kind = {"/commands/flatten": "flatten", "/commands/stop-bot": "stop-bot", "/commands/emergency": "emergency",
                "/commands/cancel-own-orders": "cancel-own-orders"}.get(path)
        if path == "/commands/entry-stop": kind = "entry-stop-on" if body.get("state") == "on" else "entry-stop-off"
        if not kind: return self.error(404, "not_found", path)
        cid = str(uuid.uuid4())
        doc = {"command_id": cid, "kind": kind, "requested_at": served, "source": "api", "symbol": body.get("symbol"),
               "mode": body.get("mode"), "environment": None, "generation": None, "account": None, "schema_version": 1}
        c = {"id": cid, "kind": kind, "body": body, "doc": doc, "result": None, "key": self.headers.get("Idempotency-Key")}
        s["cmds"].append(c); say(s, f"{kind} accepted")
        threading.Thread(target=obey, args=(s, c), daemon=True).start()
        self.send(202, {"command": doc, "warning": None, "api_version": 1})

if __name__ == "__main__":
    p = argparse.ArgumentParser(); p.add_argument("--upstream", default=UP); p.add_argument("--port", type=int, default=8811)
    a = p.parse_args(); UP = a.upstream
    ThreadingHTTPServer.daemon_threads = True
    ThreadingHTTPServer(("127.0.0.1", a.port), H).serve_forever()

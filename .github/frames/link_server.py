"""Check server for the bot's commands: the app API on 127.0.0.1:8795 from a running `tickr demo`, with a pretend bot
that obeys each command in the steps and order the real one does (runtime/service.py). Nothing reaches a real bot or the
demo's commands. Address: http://127.0.0.1:8795/<session>/<start>, start = flat | open (two positions) | refuse (two
positions, every command refused) | stuck (two positions; the broker never confirms that the stop of a closed
one is off: step stop_unconfirmed) | gone (two positions, the broker holds none of the first: sold by hand) | buy (one position, a second bought every BUY seconds while
fewer than two are held: its stop is pending for CONFIRM seconds under one fence unprotected:<trade>). GET /<session>/__silent | __down | __unknown | __nostop | __lost | __nochart | __nojobs | __nostatus | __up switches the session while the app runs: the bot stops writing its status, the server closes every connection unanswered, the bot reports a state no app knows, the first position loses its stop, both of these, the reads of the chart fail after CUT seconds, the reads of the jobs fail, the reads of the status fail, all fine again. A session named late gets no jobs for its first LATE seconds, one named nosettings no settings at all. GET /<session>/__reset starts over; GET /<session>/__log = what happened and when.
Seconds: TAKE a command waits for the loop pass, DRAIN stopping to stopped, HOST start accepted to the bot's first
status, RECOVER starting to running, SELL close taken to sold (no stop meanwhile, one fence closing:<trade> a position). A stopped bot writes no status: its age grows."""
import argparse, json, threading, time, urllib.error, urllib.request, uuid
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
LATE = 32  # until the jobs answer a session named late
CUT = 12  # a read of the chart on a link that loses it
LIFT, GAP = 4, 3  # LIFT: the stop comes off before a sale (step cancelling_stop); GAP: between the sales of Close all
TRADE = json.loads('{"symbol": "WXYZ", "quantity": "20", "entry_price": "5.10", "exit_price": "5.02", "opened_at": "2026-11-16T15:00:00.123Z", "closed_at": "2026-11-16T15:00:00.123Z", "exit_reason": "stop", "result_gross_usd": "-1.60", "planned_loss_usd": "50", "stop_confirmed_after_seconds": "1.250", "entry": {"client_order_id": "ap-0002-e", "intent_at": "2026-11-16T15:00:00.123Z", "sent_at": "2026-11-16T15:00:00.125Z", "send_outcome": "unknown", "latest_outcome": "acknowledged", "sends": 1, "filled_at": "2026-11-16T15:00:04.123Z"}, "entry_cause": null, "strategy": {"name": "price-action-v1", "version": "1", "settings_version": null}, "code_version": "6c4eec8b0f3a91d2e5b7c6a8d9e0f1a2b3c4d5e6-dirty", "result_exact_usd": "-1.67", "decider": {"kind": "strategy", "name": "price-action-v1", "version": "1"}, "entry_cause_codes": []}')
# Words of a session's name: what the bot is in from its first answer. one: a single position whose prices have five
# characters; flat: none; five: two positions, the first with such prices; watched: the bot itself watches the stops;
# past: after the last entry; entry: an entry order is working; nostoptrade: a trade of the day never had its stop
# confirmed; slow: the first SLOW seconds nothing answers; accounts: two broker accounts to choose from.
FIVE = ("MVLD", "20", "29.10", "29.57", "28.17", "verified")
SLOW = 14
ENTRY = json.loads('{"symbol": "KLMN", "quantity": "15", "limit_price": "9.02", "stop_price": "8.78", "planned_loss_usd": "3.60", "entry": {"client_order_id": "ap-0002-e", "intent_at": null, "sent_at": null, "send_outcome": "acknowledged", "latest_outcome": "acknowledged", "sends": 1, "filled_at": null}, "entry_cause": null, "cancel_requested": false, "entry_cause_codes": []}')
def first(name, start):
    """The positions a session holds first."""
    if start == "flat" or "-flat" in name: return []
    if start == "buy": return list(TWO[:1])
    if "-one" in name: return [FIVE]
    return [FIVE, TWO[1]] if "-five" in name else list(TWO)
S = {}
LOCK = threading.RLock()

def sess(name, start):
    with LOCK:
        if name not in S and start == "buy": threading.Thread(target=buyer, args=(name,), daemon=True).start()
        return S.setdefault(name, {"name": name, "start": start, "bot": "running", "pause": False, "since": {}, "progress": None, "last": None,
            "held": first(name, start), "bought": {}, "closing": [], "steps": {}, "sold": [], "cmds": [], "commands": [], "log": [], "t0": time.time()})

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
    s["closing"] = list(symbols); s["steps"] = {x: ("cancelling_stop", None) for x in symbols}; say(s, f"stop off first {symbols}")
    time.sleep(LIFT)
    if s["start"] == "stuck":
        s["steps"] = {x: ("stop_unconfirmed", ts(server_now())) for x in symbols}; say(s, f"stop not confirmed off {symbols}")
        while S.get(s["name"]) is s: time.sleep(1)   # until the session is reset
        return
    s["steps"] = {x: ("selling", None) for x in symbols}; say(s, f"selling {symbols}"); time.sleep(SELL)
    for n, x in enumerate(symbols):
        if n: time.sleep(GAP)
        gone(s, x)

def gone(s, x, reason="operator-flatten"):
    """The position is sold: its trade is among the day's."""
    now = server_now(); p = next(p for p in s["held"] if p[0] == x)
    result = (float(p[3]) - float(p[2])) * float(p[1])
    s["sold"].append(dict(TRADE, symbol=x, quantity=p[1], entry_price=p[2], exit_price=p[3], exit_reason=reason,
        opened_at=ts(now - timedelta(minutes=9)), closed_at=ts(now), result_gross_usd=f"{result:.2f}", result_exact_usd=None))
    s["held"] = [q for q in s["held"] if q[0] != x]; s["closing"] = [y for y in s["closing"] if y != x]; say(s, f"sold {x}")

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
    if k == "sold-by-hand" and s["start"] == "gone": gone(s, body["symbol"], "sold-by-hand"); return record(s, c, "done")
    if k == "cancel-own-orders": s["entry_gone"] = True; return record(s, c, "done")
    if k == "choose-account": s["account"] = body.get("account"); return record(s, c, "done")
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
            stage = s["steps"].get(sym, ("", None))[0] if sym in s["closing"] else ""
            if stage == "stop_unconfirmed":
                p = p[:5] + ("unknown",)
                fences.append({"kind": f"cancel-unknown:qa-{sym}-s", "since": ts(now), "text": "cancel not confirmed", "code": "", "params": {}})
            elif stage == "selling":
                p = p[:5] + ("missing",)
                fences.append(fence("closing", sym, f"a close sells {qty} of {qty}; no stop while it works", "close_selling",
                                    {"selling": qty, "expected": qty}, now))
            elif waits(s, sym):
                p = p[:5] + ("pending",)
                fences.append(fence("unprotected", sym, f"verified stop covers 0 of {qty}", "stop_covers_part",
                                    {"verified": "0", "expected": qty}, now))
            elif "-watched" in s["name"]: p = p[:5] + ("watched",)
            ps.append(pos_doc(p, opened))
        for k in ("working_entries", "mismatches", "fences"): st[k] = []
        if s["start"] == "gone" and s["held"] and s["held"][0][0] == TWO[0][0]:
            sym, qty = TWO[0][:2]
            st["mismatches"] = [{"symbol": sym, "quantity": qty, "broker_quantity": "0"}]
            fences.append(fence("quantity_mismatch", sym, f"broker holds 0, Detail says {qty}", "quantity_mismatch",
                                {"held": "0", "expected": qty}, now))
        if "-entry" in s["name"] and not s.get("entry_gone"):
            at = ts(now - timedelta(seconds=20)); st["working_entries"] = [dict(ENTRY, entry=dict(ENTRY["entry"], intent_at=at, sent_at=at))]
        if "-nostoptrade" in s["name"] and not s["sold"]:
            s["sold"].append(dict(TRADE, symbol="VLNQ", stop_confirmed_after_seconds=None, exit_reason="operator-flatten",
                opened_at=ts(now - timedelta(minutes=20)), closed_at=ts(now - timedelta(minutes=12))))
        st["trades_today"] = st["trades_today"] + s["sold"]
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
        if "-past" in s["name"] and st["entry_block"] is None:
            st["entry_block"] = dict(block("after_last_entry", "Past the last entry time (15:35 New York).", False), params={"time": "15:35"})
        st["closes"] = [{"symbol": x, "step": s["steps"][x][0], "sold_quantity": "0", "since": s["steps"][x][1]} for x in s["closing"]]
        st["stop_progress"] = dict(s["progress"], open_trades=len(ps)) if s["progress"] else None
        st["recent_commands"] = [c["result"] for c in s["cmds"] if c["result"]][::-1]
        mode, since = s.get("mode", ("up", None))
        if mode in ("unknown", "lost"): st["bot_state"] = "resting"
        if mode in ("nostop", "lost") and ps:
            ps[0]["stop"].update(state="missing", price=None, client_order_id=None)
        if mode == "silent":
            at = s.setdefault("silent_at", now - timedelta(seconds=40)); age = (now - at).total_seconds()
            st["written_at"] = ts(at); doc["age_seconds"] = f"{age:.1f}"; doc["stale"] = True
        if s["bot"] in ("stopped", "starting"):   # no status is written meanwhile
            age = (now - s["last"]).total_seconds()
            st["written_at"] = ts(s["last"]); doc["age_seconds"] = f"{age:.1f}"; doc["stale"] = age > 15
        return doc

def sized(doc):
    """A decision with the checks an entry is sized from, which only an ENTER of the demo day carries."""
    rules = {c["rule"] for c in doc["checks"]}
    for rule, value, sign in (("sizing_risk_per_share", "0.6487", ">"), ("sizing_price", "29.57", ">"), ("planned_loss_limit_usd", "50", ">"),
                              ("notional_cap_usd", "1000", ">"), ("daily_loss_room_usd", "4980.64", ">=")):
        if rule not in rules:
            doc["checks"].append({"rule": rule, "measured": value, "operator": sign, "threshold": "0", "passed": True, "note": "", "against_trigger": False})
    return doc

def money():
    """The broker account of a session named money: a margin account with a balance, two positions and three fills."""
    now = server_now(); at = ts(now - timedelta(seconds=4))
    pos = lambda sym, qty, avg, last, value, result: {"symbol": sym, "quantity": qty, "avg_price": avg, "last_price": last,
        "market_value_usd": value, "unrealized_pl_usd": result, "day_pl_usd": result}
    fill = lambda n, sym, side, qty, price, fees, minutes: {"client_order_id": f"qa-{n}", "symbol": sym, "side": side, "type": "LIMIT",
        "quantity": qty, "price": price, "filled_at": ts(now - timedelta(minutes=minutes)), "fees_usd": fees, "ours": True,
        "net_amount_usd": None, "exact_price": None}
    return {"served_at": ts(now), "age_seconds": "4.000", "stale": False, "api_version": 1, "account": {
        "read_at": at, "equity_usd": "100123.40", "buying_power_usd": "400493.60", "cash_usd": "97156.65", "positions_value_usd": "2966.75",
        "unrealized_pl_usd": "2.95", "day_pl_usd": "-1284.35", "overnight_buying_power_usd": "200246.80", "maintenance_margin_usd": "890.03",
        "margin_calls": 0, "day_trades_left": None, "account_label": "Individual Margin", "balance_read_at": at, "fills_read_at": at,
        "matches_records": True, "mismatch": None, "orders": [], "schema_version": 1,
        "positions": [pos("MVLD", "400", "2.4100", "2.5830", "1033.20", "69.20"), pos("QRTZ", "250", "7.8800", "7.6150", "1903.75", "-66.25")],
        "fills": [fill(1, "WXYZ", "BUY", "1250", "0.8125", "0.07", 40), fill(2, "WXYZ", "SELL", "1250", "128.46", "1.27", 25),
                  fill(3, "MVLD", "BUY", "400", "2.41", "0", 9)],
        "limits_in_force": {"planned_loss_usd": "50", "position_notional_cap_usd": "1000", "max_daily_loss_usd": "5000"}}}

def accounts(s):
    """The broker key's two accounts, both tradable; the chosen one is used at once."""
    now = server_now(); a, b = "a" * 64, "b" * 64; used = s.get("account") or a
    row = lambda handle, label, last4: {"handle": handle, "label": label, "number_last4": last4, "tradable": True,
        "in_use": used == handle, "chosen": used == handle}
    return {"written_at": ts(now), "read_at": ts(now), "accounts": [row(a, "Individual Margin", "4821"), row(b, "Joint Margin", "9034")],
        "chosen_missing": False, "switch_blocked": None, "switch_blocked_cause": None, "schema_version": 1}

def hours(doc, every):
    """The trading day of a session named hours-all (04:00 to 20:00, all sold at 19:49) or hours-day (the regular one, 15:45)."""
    day = doc["session"]
    if day:
        close = parse(day["regular_close"])
        day["first_entry_at"] = day["premarket_open"] if every else day["regular_open"]
        day["last_entry_at"], day["flatten_at"] = (ts(close + timedelta(minutes=m)) for m in ((223, 229) if every else (-25, -15)))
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
    def gone(self, s):
        """The link is down: the connection closes without an answer."""
        if s.get("mode", ("up",))[0] != "down": return False
        self.close_connection = True; self.connection.shutdown(2); return True
    def log_message(self, *a): pass
    def do_GET(self):
        name, state, path = self.route(); bare = path.split("?")[0]
        if state == "__reset":
            S.pop(name, None); return self.send(200, {"reset": name})
        if state in ("__silent", "__down", "__unknown", "__nostop", "__lost", "__nochart", "__nojobs", "__nostatus", "__up"):
            if name not in S: return self.error(404, "not_found", "open the app on this session first")
            S[name]["mode"] = (state[2:], time.time()); S[name].pop("silent_at", None); say(S[name], state[2:])
            return self.send(200, {name: state[2:]})
        if state == "__log": return self.send(200, S.get(name, {}).get("log", []))
        s = sess(name, state)
        if self.gone(s): return
        if self.headers.get("Upgrade"): return self.error(404, "not_found", "no socket here")
        if bare == "/commands/pending": return self.send(200, {"commands": [c["doc"] for c in s["cmds"] if not c["result"]], "api_version": 1})
        if bare == "/commands/receipt":
            hit = next((c for c in s["cmds"] if c["key"] == self.headers.get("Idempotency-Key")), None)
            return self.send(200, {"queued": bool(hit), "accepted": {"command": hit["doc"], "warning": None, "api_version": 1} if hit else None, "api_version": 1})
        if s.get("mode", ("up",))[0] == "nochart" and (bare in ("/bars", "/chart") or bare.startswith("/days")):
            say(s, f"cut {bare}"); time.sleep(CUT); self.close_connection = True; self.connection.shutdown(2); return
        if bare == "/jobs" and s.get("mode", ("up",))[0] == "nojobs": return self.error(503, "unavailable", "jobs unavailable")
        if bare == "/status" and s.get("mode", ("up",))[0] == "nostatus": return self.error(503, "unavailable", "status unavailable")
        if bare == "/settings" and "nosettings" in name: return self.error(503, "unavailable", "settings unavailable")
        if bare == "/jobs" and "late" in name: time.sleep(max(0, s["t0"] + LATE - time.time()))
        if "-slow" in name: time.sleep(max(0, s["t0"] + SLOW - time.time()))
        if bare == "/broker-accounts" and "-accounts" in name: return self.send(200, accounts(s))
        if bare == "/account" and "money" in name: return self.send(200, money())
        code, body = upstream(path)
        if code == 200 and bare == "/status": body = json.dumps(status(json.loads(body), state, name)).encode()
        if code == 200 and bare == "/explain": body = json.dumps(sized(json.loads(body))).encode()
        if code == 200 and bare == "/jobs" and "hours-" in name: body = json.dumps(hours(json.loads(body), "hours-all" in name)).encode()
        self.send(code, body)
    def do_POST(self):
        name, state, path = self.route(); s = sess(name, state)
        if self.gone(s): return
        body = json.loads(self.rfile.read(int(self.headers.get("Content-Length") or 0)) or b"{}")
        served = ts(server_now())
        if path == "/commands/start-bot":
            say(s, "START accepted"); threading.Thread(target=start, args=(s,), daemon=True).start()
            return self.send(202, {"requested_at": served, "stop_marker_cleared": True, "api_version": 1})
        kind = {"/commands/flatten": "flatten", "/commands/stop-bot": "stop-bot", "/commands/emergency": "emergency",
                "/commands/cancel-own-orders": "cancel-own-orders", "/commands/sold-by-hand": "sold-by-hand", "/commands/choose-account": "choose-account"}.get(path)
        if path == "/commands/entry-stop": kind = "entry-stop-on" if body.get("state") == "on" else "entry-stop-off"
        if not kind: return self.error(404, "not_found", path)
        cid = str(uuid.uuid4())
        doc = {"command_id": cid, "kind": kind, "requested_at": served, "source": "api", "symbol": body.get("symbol"),
               "mode": body.get("mode"), "environment": None, "generation": None, "account": body.get("account"), "schema_version": 1}
        c = {"id": cid, "kind": kind, "body": body, "doc": doc, "result": None, "key": self.headers.get("Idempotency-Key")}
        s["cmds"].append(c); say(s, f"{kind} accepted")
        threading.Thread(target=obey, args=(s, c), daemon=True).start()
        self.send(202, {"command": doc, "warning": None, "api_version": 1})

if __name__ == "__main__":
    p = argparse.ArgumentParser(); p.add_argument("--upstream", default=UP); p.add_argument("--port", type=int, default=8795)
    a = p.parse_args(); UP = a.upstream
    ThreadingHTTPServer.daemon_threads = True
    ThreadingHTTPServer(("127.0.0.1", a.port), H).serve_forever()

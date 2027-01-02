"""The real backtest over made-up days, for pictures: http://127.0.0.1:8813/<session>/<start>/backtest...; every other
path goes on to bot.py (:8811). The chat answers by itself with a prepared answer. This branch is never merged.
  python backtest_server.py <tickr-bot checkout> [--dump FOLDER]"""
import json, math, random, shutil, sys, tempfile, threading, time, urllib.error, urllib.parse, urllib.request
from datetime import date, datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
BOT = Path(sys.argv[1]).resolve(); sys.path[:0] = [str(BOT / "src")]
from tickr import config
from tickr.api import contract
from tickr.api.backtest import Backtest, BacktestSettings, BacktestUnavailable
from tickr.backtest.__main__ import main
from tickr.backtest.errors import BacktestRefused
from tickr.backtest.rules.book import rules_as_mapping
from tickr.backtest.rules.chat import DONE, WORKING, Answer, Brief, Proposal, Step
from tickr.backtest.rules.days import FORMAT, Bar, DayHeader, Stock, on_grid, write_day

NOW = datetime(2026, 11, 21, 15, 0, tzinfo=timezone.utc)
HOLIDAYS = {date(2024, 1, 15)}
NAMES = "ORBT KLMN PRSM VXLT DNRA HYLX QBIT MTRA SLVR NVRA TRPZ GRVN LUMI BRKT CRSN ZNTH FLXO PLMR ASTR WNDR ECHO RVLT MGNT SPRK CLVR DRFT TMPL OPAL RIVT NOVA PINE HALO JUNO KITE LARK MESA".split()

def stock(rng, symbol, kind):
    before = on_grid(math.exp(rng.uniform(.5, 3.3))); price = before * (1 + rng.uniform(-.01, .02))
    burst = rng.choice([250, 300, 420, 575, 578, 590, 600, 640, 720, 840]) + rng.randrange(8)
    top = {"up": rng.uniform(.12, .9), "turn": rng.uniform(.1, .5), "down": -rng.uniform(.06, .4)}[kind]
    base = rng.uniform(3e5, 4e6) / before / 60; noise = .004 + abs(top) * .012; level = 0.0; bars = []; hold = rng.choice([3, 4, 5, 6, 8, 12, 25])
    for m in range(240, 1200):
        regular = 570 <= m < 960
        since = m - burst
        if rng.random() > (.97 if regular else .25) and not 0 <= since < 60: continue
        goal = 0 if since < 0 else top * (1 - math.exp(-since / 28))
        if kind == "turn" and since > hold: goal = top * max(-.3, 1 - (since - hold) / (hold * 1.6))
        level += (goal - level) * (.25 if kind == "turn" else .09) + rng.gauss(0, noise)
        o, price = price, max(.5, before * (1 + level))
        a, b = max(o, price), min(o, price); wick = price * noise * .7
        busy = (1 + 9 * math.exp(-max(since, 0) / 35) if since >= 0 else .6) * (1 if regular else .35) * (2.2 if 570 <= m < 585 else 1)
        o, h, l, c = map(on_grid, (o, a + rng.random() * wick, max(.2, b - rng.random() * wick), price))
        bars.append(Bar(m, o, max(h, o, c), min(l, o, c), c, max(1, int(base * busy * rng.lognormvariate(0, .5)))))
    last = [b for b in bars if 570 <= b.minute < 960][-1]
    return Stock(symbol, before, last.close, tuple(bars))

def write_days(folder):
    day, before = date(2024, 1, 3), date(2024, 1, 2)
    while day <= date(2024, 2, 9):
        if day.weekday() < 5 and day not in HOLIDAYS:
            rng = random.Random(day.toordinal()); names = rng.sample(NAMES, 28)
            kinds = ["up"] * 2 + ["turn"] * 16 + ["down"] * 10
            rows = sorted((stock(rng, n, k) for n, k in zip(names, kinds)), key=lambda s: -s.change_percent)
            rose = rng.randint(2300, 5200)
            write_day(folder, DayHeader(FORMAT, day.isoformat(), before.isoformat(), 570, 960, rose, 7600 - rose, 180, 1, 5.0, 1.0, 1e6, len(rows)), rows)
            before = day
        day += timedelta(days=1)

class Child:
    def __init__(self, command, **_):
        self.code = None; self.t = threading.Thread(target=self.go, args=(command,), daemon=True); self.t.start()
    def go(self, command): self.code = main(command[command.index("tickr.backtest") + 1:])
    def wait(self): self.t.join(); return self.code
    def terminate(self): pass

root = Path(tempfile.mkdtemp()); shutil.copytree(BOT / "config" / "calendar", root / "config" / "calendar")
CONFIG = BOT / "config" / "bot.toml"
made = Backtest(BacktestSettings.from_config(config.load(CONFIG, root=root), CONFIG), lambda: NOW, Child)
write_days(made.days_folder); made.chat.write([]); made.chat.write_state(None)
def alive():
    while True: made.chat.touch(); time.sleep(3)
threading.Thread(target=alive, daemon=True).start(); made.chat.clock = lambda: NOW
DAYS = [d.day for d in made.state().days]

def prepared(question, now):
    tighter = {**now, "exit": {**now["exit"], "stop_percent": 3.0}, "entry": {**now["entry"], "volume_times": 3.0, "above_vwap": True}}
    a, b = Brief(18, 96, -412.6, -1204.1), Brief(8, 41, -188.3, -530.9)
    return Answer("0f" * 16, NOW.isoformat(), question, now, DONE, None,
        "Most of the loss comes from stops in the first ten minutes: 31 of 52 losing trades were bought on a jump that had already turned. "
        "Three times the usual volume and a price above VWAP leave most of them out.",
        [Step("see_trades", 0, True), Step("try_rules", 12, True), Step("propose_rules", 0, True)],
        [Proposal("Tighter and louder", "Buys only on triple volume above VWAP and sells sooner.", tighter, 12,
                  Brief(18, 44, 386.2, 41.7), a, Brief(8, 19, 122.4, 18.9), b, "better")])

def ask(question):
    now = rules_as_mapping(made.settings.book.sets[0].rules, made.settings.book)
    made.chat.write([Answer("0f" * 16, NOW.isoformat(), question, now, WORKING, None, "", [Step("see_trades", 0, True), Step("try_rules", 4)])])
    def end(): time.sleep(6); made.chat.write([prepared(question, now)])
    threading.Thread(target=end, daemon=True).start()
    return made.ai()

d = date.fromisoformat
def answer(method, path, q, body):
    path = path.removeprefix("/backtest")
    words = [(r["group"], r["rule"], r["value"]) for r in (body or {}).get("rules", [])]
    if path == "/ai/stop": return 200, made.ai()
    if path == "/ai":
        if method == "DELETE": made.chat.write([]); return 200, made.ai()
        return (202, ask(body["question"])) if method == "POST" else (200, made.ai())
    if path == "": return 200, made.state()
    if path == "/run":
        if method == "POST": return 202, made.start(words, d(body["from"]), d(body["to"]))
        return 200, (made.cancel if method == "DELETE" else made.run)(q["key"], d(q["from"]), d(q["to"]))
    if path == "/sets":
        if method == "DELETE": return 200, made.delete(q["id"])
        return 200, made.save(body["title"], body["about"], body["from_ai"], body.get("id"),
            datetime.fromisoformat(body["saved_at"].replace("Z", "+00:00")) if "saved_at" in body else None, words)
    if path == "/trades":
        return 200, made.trades(q["key"], d(q["from"]), d(q["to"]), contract.BacktestOrder(q.get("order", "time")), int(q["limit"]) if "limit" in q else None)
    if path == "/day": return 200, made.day(d(q["day"]), q.get("key"))
    return 200, made.stock(d(q["day"]), q["symbol"], q.get("key"))

class H(BaseHTTPRequestHandler):
    def log_message(self, *_): pass
    def go(self):
        raw = self.rfile.read(int(self.headers.get("Content-Length") or 0)); u = urllib.parse.urlsplit(self.path)
        if "/backtest" in u.path:
            path = u.path[u.path.index("/backtest"):]
            try: code, out = answer(self.command, path, dict(urllib.parse.parse_qsl(u.query)), json.loads(raw) if raw else None); out = contract.dumps(out).encode()
            except (BacktestRefused, BacktestUnavailable) as e: code, out = 409, json.dumps({"error": "conflict", "cause": str(e), "api_version": 1}).encode()
            print(self.command, self.path, code, flush=True)
        else:
            r = urllib.request.Request("http://127.0.0.1:8811" + self.path, data=raw or None, method=self.command, headers={k: v for k, v in self.headers.items() if k.lower() not in ("host", "connection", "content-length")})
            try:
                with urllib.request.urlopen(r, timeout=60) as a: code, out = a.status, a.read()
            except urllib.error.HTTPError as e: code, out = e.code, e.read()
            except OSError: code, out = 502, b"{}"
        self.send_response(code); self.send_header("Content-Type", "application/json"); self.send_header("Content-Length", str(len(out))); self.end_headers(); self.wfile.write(out)
    do_GET = do_POST = do_DELETE = do_PUT = go

if "--dump" in sys.argv:
    out = Path(sys.argv[sys.argv.index("--dump") + 1]); bot = made.state().sets[0]
    words = [(r.group.value, r.rule, r.value) for r in bot.rules]
    run = made.start(words, DAYS[0], DAYS[-1])
    while run.state.value == "running": time.sleep(.2); run = made.run(run.key, DAYS[0], DAYS[-1])
    day = max(run.days, key=lambda x: x.net_usd).day; seen = made.day(day, run.key)
    best = max((s for s in seen.stocks if s.buys), key=lambda s: s.net_usd)
    trades = made.trades(run.key, DAYS[0], DAYS[-1], contract.BacktestOrder.BEST, 20)
    now = rules_as_mapping(made.settings.book.sets[0].rules, made.settings.book)
    made.chat.write([prepared("Why do these rules lose money, and what would you change?", now)])
    for name, value in (("backtest-v1", made.state()), ("backtest-run-v1", run), ("backtest-trades-v1", trades), ("backtest-day-v1", seen),
                        ("backtest-stock-v1", made.stock(day, best.symbol, run.key)), ("backtest-ai-v1", made.ai())):
        (out / (name + ".json")).write_text(contract.dumps(value))
    print(run.state, run.summary, day, best.symbol, best.net_usd)
else: ThreadingHTTPServer(("127.0.0.1", 8813), H).serve_forever()

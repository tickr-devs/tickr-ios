# Last session on a closed day: origin/main (f6eb6246) vs claude/screens-1214 (68b7a53a)

iPhone 17 Pro simulator, Screen Tour (ScreenTourUITests.testTour), light and dark, default text size.

- weekend/: the bot's last status written on Sunday 2026-12-13, which GET /days lists with
  "session": "none"; the bot's clock reads Monday 2026-12-14 02:00 ET and no Monday row exists.
  Served by a local stub in front of `tickr demo`. main-<appearance>-<shot>.png and
  pr-<appearance>-<shot>.png: tab0 Home, tab1 Positions, tab2 Chart, tab3-section0/1/2 Activity
  Trades / Not taken / Activity.
  - main: Positions says a trade is open while none is; Chart shows "No captured bars" under a
    skeleton header; Activity shows Sunday with no trades.
  - PR: Positions says when the bot starts again; Chart and Activity show Friday, the last session.
  - Home's "+$92.23 today" on both comes from the stub, which keeps Friday's result fields in the
    Sunday status.
- weekend-pairs/: the same shots side by side, main left, PR right.
- live-pairs/: the live demo day (Friday 2026-12-11), main left, PR right. Positions, Chart and
  Activity match apart from live prices.

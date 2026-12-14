# Chart trades and fast movers at AX5 (34037a9a)

iPhone 17 Pro simulator, local demo API, Debug build of claude/chart-ax5-fit at 34037a9a.

- `ax5-<lang>-<light|dark>-<card>.png`: largest accessibility text size.
- `default-en-light-<card>.png`: default text size.
- `main-ax5-es-light-*.png`: the same screens on origin/main 11edb867, for comparison.

Whole at AX5: Chart trades (time and result each on their own line) and Home fast movers
(symbol and time on top, reason under them) in EN and ES, light and dark.

Still breaking on the Symbols screen, Fast movers tab, which this branch does not change:

- `ax5-en-light-symbols-fast2-letters.png`: a "Decision" row's detail ("watching for its
  setup") runs one letter per line in a narrow column beside the chevron.
- `ax5-*-symbols-fast*`: the signal chips ("Movimiento -6.", "$ negociados 5", "$ traded 5.8×")
  run past the card's right edge and are cut; the same on main (`main-ax5-es-light-symbols-fast-overflow.png`).
- The tab strip above the list is cut at both ends ("p set 13" | "Fast").

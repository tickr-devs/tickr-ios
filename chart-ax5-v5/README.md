# Symbols rows and Funnel stage tabs at AX5 (06e1b137)

iPhone 17 Pro and iPad Pro 13-inch simulators, local demo API, Debug build of
claude/chart-ax5-fit at 06e1b137.

- `ax5-<lang>-<light|dark>-symbols-fast-*.png`: Symbols, Fast movers tab, largest text size.
- `ax5-<lang>-<light|dark>-funnel-decision-*.png`: Funnel sheet, Model stage, opened on the
  Decision tab; `-rows` with "Dropped here" picked.
- `default-en-light-*.png`: default text size, iPhone and iPad.
- `main-default-en-light-ipad-symbols-fast.png`: the same iPad screen on origin/main 11edb867.

Whole at AX5: a Decision row's why now sits under the stage track on full lines ("Close above
VWAP", "Cierre por encima del VWAP"); signal chips wrap between words and stay inside the card.

Still off:

- Spanish at AX5: the row chevron sits on or past the card's right edge, and Fast movers rows
  have tall empty bands above and below their content. English rows lay out differently (price,
  change and time each on a line) and keep the chevron inside.
- The selected tab in the tab strip can sit cut at the strip's edge ("Movi…").
- Spanish Funnel sheet, dark: "1 bloqueos" (singular count with a plural noun).
- iPad, default size: Decision rows in the Symbols table are many times taller than the others,
  with empty space above and below. The same on main.

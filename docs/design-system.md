# Tickr design system

The single definition of how the operator apps (macOS and iOS) look and move. It is derived from
the approved design canvas. Code follows it one to one:

- Colours: `apps/shared/Sources/TickrDesign/Palette.swift`.
- Everything else: `apps/shared/Sources/TickrDesign/Tokens.swift` and its `Tokens+*.swift` extensions (motion in `Tokens+Motion.swift`).
- Changing a value means changing this table and the Swift file in the same pull request.

## Rules

1. **Screens use tokens and roles only.** They contain no number, colour or duration of their own.
   - `apps/scripts/check_swift_rules.py` (rule `numbers`, using `check_swift_literals.py`) fails CI on a number other than 0 and 1 unless it is a documented `static let` constant, an enum raw value, a subscript index or a halving `/ 2`.
   - SwiftLint (`.swiftlint.yml`) fails CI on a colour made outside `Palette.swift`, a hue name instead of a role, and a font size outside `Tokens.Typography`.
   - A screen may define its own documented constant only for a value no other screen uses (a chart's padding ratio, say); anything shared belongs in `Tokens`.
   - Rules `result`, `format` and `stopsymbol` check `apps/macos` and `apps/ios` only (the shared package holds the one map they point to): a result's colour only through `Palette.result` / `Tone.result`, numbers only through `Formatting.swift`, a shield SF Symbol only from `StopState` (a shield meaning something else is marked `// symbol: <meaning>`). See "One meaning, one look".
   - The rules check covers `apps/shared`, `apps/macos` and `apps/ios` in the `swift-rules` workflow on every pull request. It has no baseline: every violation fails. The `python-tests` job also runs the check (`tests/test_swift_rules.py`). SwiftLint runs in the same workflow and covers `apps/shared`, `apps/macos` and `apps/ios`; an app's own `.swiftlint.yml` may relax SwiftLint's size limits only, until its long files are split.
2. **No user-facing text in code.** Every string a person reads is defined once, in the target's `L10n.swift`, as `LocalizedStringResource("key", defaultValue: "English")`, and translated in the String Catalog (`Localizable.xcstrings`) beside it. A catalog is committed exactly as Xcode writes it (`apps/scripts/format_xcstrings.py` rewrites it so), and a key's `table:` is a string literal or left out: Xcode's extraction cannot follow a constant, so it would copy the keys into `Localizable.xcstrings` on every build.
   - Views use `L10n` entries. `Text("…")`, `Button("…")`, `Text(verbatim: "…")` and computed properties returning English all fail CI (rule `text`). Other string literals may only be SF Symbol names, documented `static let` identifiers and enum raw values; the one capitalised protocol token allowed in a documented constant is the HTTP scheme `Bearer`.
   - CI fails when an `L10n` key has no Spanish (`es`) translation in the catalog (rule `catalog`).
   - A count followed by a word that agrees with it ("1 open position", "2 abiertas") takes its plural forms from the catalog: a substitution `%#@name@` with `one` and `other` per language, every other count of that text positional (`%2$lld`). CI fails on a count with such a word after it (past an adjective that never changes: "3 open positions") or a determiner before it ("Las 3", also just outside a substitution: "Showing all %#@a1@") without them, and on a counted entry without its English text in the catalog (rule `plural`); units, abbreviations and words that never change are listed in the rule. A bot reason sentence writes the forms of a counted value as `{name#one|other}`, which `ReasonParam.fill` picks by the value; `apps/scripts/kit_reason_strings.py --check` fails on a counted sentence without them.
   - English is the development language, with a Spanish translation for the US market, and the app follows the system language. The catalog language is plain `es`, written in US and Latin American usage, so every Spanish system language (es-US, es-419, es-MX, es-ES) gets it.
   - The user-facing names of the broker environments are "Paper trading" (Webull Sandbox) and "Live trading" (Webull Production), in Spanish "Trading simulado" and "Trading real". Code, config and the bot keep the words sandbox and production.
   - Protocol values from the bot (`exit_reason`, fence `kind`) are shown through a localized title and never translated in place.
3. **System appearance only.** Light and dark follow macOS/iOS; there is no theme switch. Light is designed on its own (soft glows and a tinted shadow), not as an inverted dark.
4. **Components carry the spacing.** Cards, rows, section labels, badges and tags come from shared components. A screen arranges components; it does not restyle them.
5. **Motion has meaning and respects Reduce Motion.** Every animation uses a `Tokens.Motion` curve. With Reduce Motion on, every piece shows its still final state. Anything that reads as data or activity (status dots, flow stages, alarms, counts) moves only when the bot's data changes: one pulse, flight or fade per real event, still in between, never on a timer. Only pure ornament may loop, marked `// decorative: <why>` in code: the brand mark's breathing level, the empty-positions radar (sweep and blips), the event ticker's and the screener chips' scroll, the Settings session card's drifting pre/post-market stripes, and the ticker dots falling through the iPhone's "Funnel today" sheet (`FunnelDrops`, Core Animation; mockup v159). Each loops only while `OrnamentGate` holds (macOS and iOS: Reduce Motion off, the live day shown, fresh status, the bot running), still otherwise. The one exception is loading (mockup v102, see "Loading" below): the skeleton's shimmer and the button spinner mark only that a read or a command is in flight and are on screen only while one is, so they move whenever they show, in Core Animation like the brand level; under Reduce Motion nothing sweeps or turns and they pulse gently in opacity instead. The `loop` rule of `check_swift_rules.py` rejects any other `repeatForever`, `TimelineView(.animation)` or Core Animation `repeatCount = .infinity`.
6. **Formatting: Swift uses 2-space indentation.**
   - `.editorconfig`, SwiftLint's `indentation_width` (every app) and the rules check (rule `indent`, every app) enforce it.
   - Planned with each app's move: the Xcode projects' text settings get the same values, so Xcode indents with 2.
7. **Current Apple stack only.** macOS and iOS 26, Swift 6 with strict concurrency, Swift Testing, Observation, dependencies through Factory, async/await, NavigationStack/SplitView, Swift Charts, String Catalogs, `#Preview`; no deprecated API. The rules check (rule `legacy`, tests included) rejects the old ones; the full list is in CLAUDE.md.

## Colour roles

Each meaning has a fill colour (strokes, fills, glows) and a text colour, which keeps at least 4.5:1
contrast on `surface` in both appearances.

**Text on a solid fill passes WCAG AA too (4.5:1, normal text), in both appearances**, with any
opacity the text is drawn at and any shade over the fill (pressed, a hold's sweep, a tag)
blended in first. A meaning's fill colour (`loss` and the like) is for strokes, washes, halos and
charts; when text or a symbol sits on a solid red, the fill is `lossFill`, with `onLoss` on it.
`PaletteContrastTests` (apps/shared) computes from the palette's values (`Swatch`) every text of a
glass button on its fill, at rest, under the pointer, pressed and held in each tone, every tone's
and verdict's text on `surface`, and white on `lossFill`, and fails below 4.5:1. A button's symbol
on its tile, also on the tile's light top and on a switched-off tile, keeps 3:1.

| Role | Use | Light | Dark |
|---|---|---|---|
| `background` | Window background behind cards | `#EEF2FA` | `#070A16` |
| `surface` | Cards, panels, popovers | `#FFFFFF` | `#0E1326` |
| `surfaceSunken` | Inset areas in a card: charts, wells | `#F6F8FD` | `#0A0F20` |
| `separator` | Card borders, grid lines, tracks | `#E3E8F2` | `#1E2644` |
| `separatorStrong` | Zero lines, radar rings, skeleton blocks (mixed into `surfaceSunken`) | `#CFD7E8` | `#2A3459` |
| `titleBar` | Mac title bar above the sidebar and the screen | `#F3F6FC` | `#0B1022` |
| `sidebar` | Mac sidebar column | `#F1F4FB` | `#0A0E1E` |
| `selection` | Selected sidebar row (with a `separatorStrong` hairline) | `#E3EBFF` | `#172046` |
| `brandTileTop` / `brandTileBottom` | The brand mark's tile gradient (`BrandMark`, app icon, launch screen, tickr.bot site), the same in both appearances | `#141A33` / `#070A16` | `#141A33` / `#070A16` |
| `brandLetter` | The mark's letter on the tile | `#E7EAF6` | `#E7EAF6` |
| `brandTileEdge` | The tile's hairline edge | `#2A3459` | `#2A3459` |
| `brandLine` / `brandMuted` | The mark's level on the tile; muted when the bot is unreachable | `#2DD4BF` / `#5F6A8C` | `#2DD4BF` / `#5F6A8C` |
| `wordmarkDomain` | ".bot" in the wordmark (`Wordmark`), as the site's `--wmdot` | `#6B7493` | `#7C86A8` |
| `textPrimary` | Headlines, primary values | `#0E1430` | `#E7EAF6` |
| `textSecondary` | Body text in rows and lists | `#262F52` | `#C9CFE6` |
| `textTertiary` | Labels next to values, explanations | `#475174` | `#A9B2D3` |
| `textQuaternary` | Captions, hints, "—" | `#5F6A8C` | `#8F99BC` |
| `textLabel` | Uppercase section labels: `CardLabel`, card headers, metric names (the boards' `.lbl`); 4.6:1 on `surface` | `#6A7495` | `#8F99BC` |
| `accent` / `accentText` | Live, brand, running bot, focus | `#0EA5A0` / `#0B766F` | `#2DD4BF` / `#5EEAD4` |
| `profit` / `profitText` | Gains, verified stop, healthy | `#10B981` / `#047857` | `#34D399` / `#6EE7B7` |
| `loss` / `lossText` | Losses, missing stop, alarm, destructive | `#EF4444` / `#B91C1C` | `#F87171` / `#FCA5A5` |
| `lossFill` / `onLoss` | A solid red with text or a symbol on it: the live activity's alarm (white on it 6.5:1 light, 8.3:1 dark) | `#B91C1C` / `#FFFFFF` | `#991B1B` / `#FFFFFF` |
| `warning` / `warningText` | Paused, blocked, stale, closed gate, the Sandbox `EnvironmentBadge` | `#F59E0B` / `#B45309` | `#FBBF24` / `#FCD34D` |
| `info` / `infoText` | Entries, orders, commands in flight | `#3B82F6` / `#1D4ED8` | `#60A5FA` / `#93C5FD` |
| `highlight` / `highlightText` | Recorded day, BACKLOG | `#8B5CF6` / `#6D28D9` | `#A78BFA` / `#C4B5FD` |
| `chipFill` | The Mac title bar's buttons (`.titleBar`); chips draw on `surfaceSunken` (`ChipFace`) | `#F3F6FD` | `#111834` |
| `accentFill` / `onAccent` | Primary button fill and its text | `#0B766F` / `#FFFFFF` | `#2DD4BF` / `#04131A` |
| `sheen` | Light gradient across a filled control (at `Opacity.wash`) | `#FFFFFF` | `#FFFFFF` |
| `seriesVWAP` | VWAP line | = `warning` | = `warning` |
| `seriesFastEMA` | EMA 9 line | = `highlight` | = `highlight` |
| `seriesSlowEMA` | EMA 20 line | = `accent` | = `accent` |
| `seriesATR` / `seriesATRText` | ATR pane | `#EC4899` / `#BE185D` | `#F472B6` / `#F9A8D4` |
| `cyan` / `cyanText` | Live-flow stage Priced (`PipelineStage.fill`, StageColour.swift) | `#0891B2` / `#0E7490` | `#22D3EE` / `#22D3EE` |
| `orange` / `orangeText` | Live-flow stage Bought | `#EA580C` / `#C2410C` | `#FB923C` / `#FB923C` |
| `lime` / `limeText` | Live-flow stage Checked (the broker matches our records) | `#65A30D` / `#4D7C0F` | `#A3E635` / `#A3E635` |
| `seriesUniverse` | Universe stage of the live flow | = `seriesATR` | = `seriesATR` |
| `funnelDrop` / `funnelDropRim` | The ticker dots falling through the iPhone funnel sheet's bars (`FunnelDrops`), their glow, and their rim (at `Opacity.funnelDropRim`, 28%) | `#FFFFFF` / `#000000` | `#FFFFFF` / `#000000` |
| `telegram`, `push` | The alert channels' chips (`ChannelChipStyle`): tint 20% fill, 75% stroke, check badge | `#2AABEE`, `#FF453A` | same |
| `urgentTop`/`urgentBottom`, `soonTop`/`soonBottom`, `tradingTop`/`tradingBottom`, `dayTop`/`dayBottom`, `labTop`/`labBottom` | Notification settings card tiles (gradient top to bottom; the top colour is the card's glow) | `#FF6A5F`/`#E5243B`, `#FDBA74`/`#EA580C`, `#4ADE80`/`#16A34A`, `#7DD3FC`/`#0EA5E9`, `#C4B5FD`/`#8B5CF6` | same |
| `themePositions`, `themeOrders`, `themeBot`, `themeWatchdog`, `themeSecurity`, `themeOther` | The Urgent card's theme tiles | `#FF453A`, `#FF9F0A`, `#FFB340`, `#BF5AF2`, `#FF375F`, `#8E8E93` | same |
| `ruleDayLoss`, `ruleWeekLoss`, `ruleTradeLoss`, `ruleSize`, `rulePositions`, `ruleStreak` | The "Trading rules" tiles: the limits a day, a week and a trade may lose, the position's size, the open positions, losses in a row | `#EC4899`, `#8B5CF6`, `#EF4444`, `#3B82F6`, `#6366F1`, `#F97316` | same |
| `rulePremarket`, `ruleRegular`, `ruleAfterHours`, `ruleFixed`, `ruleHistory` | The same for the three sessions, the rules that never change and the history | `#0EA5E9`, `#22C55E`, `#7C3AED`, `#64748B`, `#475569` | same |
| `onTile` | Symbols on the notification and trading-rule tiles and on a channel chip's check badge | `#FFFFFF` | `#FFFFFF` |
| `notificationSample` | The Urgent card's sample notification (card tinted 7% toward `#8090C0`) | `#F6F7FB` | `#161C31` |
| `tourTip` | The tour's tip and its arrow; raised above the cards in dark mode | `#FFFFFF` | `#222B52` |
| `tourTipBorder` | The tour tip's border | `#CFD7E8` | `#45528A` |
| `tourScrim` | The tour's dim around the lit target, and the tip's shadow | `#080C1E` | `#000000` |
| `glowIndigo`, `glowTeal` | Light background corner glows (at `Opacity.glow`, reach 420 pt; teal centred on the right edge, a fifth down) | `#6366F1`, `#14B8A6` | not drawn |
| `shadow` | Light card shadow (at `Opacity.shadow`) | `#283C96` | not drawn |
| `scrim` | Dimmed backdrop behind a Mac overlay panel (at `Opacity.faint`) and that panel's shadow | `#080C1E` | `#080C1E` |

A money result uses `profitText` above zero, `seriesATRText` (the series pink) below and
`textTertiary` at zero (mockup v100: money losses are pink everywhere; `loss`/`lossText` red is
kept for danger: a missing or rejected stop, alarms, destructive actions). The sign is taken from
the value as shown, rounded to its decimals (cents by default), so "−0.004" shown as "$0.00" is
neutral. Only through `Palette.result` / `Tone.result` (rule `result` of the rules check rejects a
hand-written `>= 0 ? … profit : … loss` in the apps). Text is drawn only in a text role: a fill
(`info`, `loss`) is never text (`PaletteContrastTests` checks every `Tone`'s and every verdict's
text colour at 4.5:1 on `surface` and shows that `info` fails it).

## One meaning, one look (`Meanings.swift`, `Formatting.swift`)

Operator-facing safety and money signals look the same on every screen of both apps.
Each has one map in TickrDesign (which builds on TickrKit's models); screens never
pick these colours, symbols or number formats themselves.

| Meaning | Shared piece | Look |
|---|---|---|
| A stop's protection | `StopState.isProtected` (TickrKit), `StopState.symbol` / `.tone`, `StopState.worst` / `combinedTone` / `combinedSymbol` / `stageTone`, `StopGlyph`, `StopDot` | Mockup v100: verified `checkmark.shield` `profit` (green; amber where a row says it through `StatusV1.stopSaid` and the status no longer stands); pending `hourglass` `warning` (amber); missing `xmark.shield` and unknown `exclamationmark.shield` `loss` (red). A stop's price level: `StopState.levelSymbol` (`shield`) in the state's tone. `StopGlyph(state:symbol:price:style:)` is the glyph tile beside a position's symbol (`.tile` on the Mac Positions card, `.compact` in rows and the menu bar, iOS Home); its label is "ABCD · pending". `StopDot` is on every position tab (both apps) in the state's tone, and the tab's accessibility value says the state. A set of stops (the Mac "Broker stops" safety tile) takes the worst state's tone and symbol (`combinedTone`, `combinedSymbol`: never a fixed check; the bare shield, neutral, with no position). The live flow's broker-stop stage (Mac Overview, Mac menu bar, iOS Home) is `StatusV1.stopStageTone` (`stageTone` on a recorded day): green (its stage colour, mockup v152) with no open position unless a trade of the day ended without a confirmed stop, else the worst of the open and the day's stops, amber at best for the open stops of a status that no longer stands. The Symbols screen's stop stage is named by the bare shield |
| The status headline | `Severity.tone`, `Headline.tone`, `EntryGate.tone`, `HeadlineBanner` | Mockup v108. Tone by severity only: calm `accent` (teal), attention `warning` (amber), alarm `loss` (red); a recorded day `highlight`. `HeadlineBanner` is one pill that hugs its text: `PulseDot` in the tone's fill, the title bold in `textPrimary` and the detail (`Headline.detail`: open positions and how many are protected, or "No open position"; after the holding headline "stops verified", mockup v111: "Holding 2 positions · stops verified") in `textTertiary`, on the tone at `Headline.tint` (12 %) inside a `Headline.border` (45 %) `Stroke.thin` edge, corners `Headline.pillRadius` (a capsule). `.inline` (Mac Overview, menu-bar panel): title · detail on one line in `Headline.title`/`detail` (13 pt), the title's own full stop dropped when a detail follows (both arrangements; an alarm keeps it). `.stacked` (iOS Home, on its own row above the day ring): title over detail (14 / 12.5 pt Dynamic Type styles), corners `Headline.stackedRadius`. Beside it one unsplittable group (`.fixedSize`): a clock, the countdown (`SessionCountdown`, from the bot's `/jobs` on the bot's clock, redrawn every minute, to the edge of the bot's trading day the bot names in `day_boundary`, the apps deciding nothing by the clock: "Trading ends in 42 m" inside the bot's day, "Trading starts in 10 h 25 m" under a day before it, and from a day away its weekday and New York time, "Trading starts Mon 04:00"; hidden when the bot sends none or the edge has passed before the next read) and the gate `Badge` (`EntryGate`, whether the bot may enter now: "Entries open" `profit`, "No new entries" `neutral` for an ordinary block that passes by itself, "Entries paused" and "Entries blocked" `warning`, "Gate closed" `neutral` grey with `Symbols.gateClosed`, the lock, before its words, mockup v109), live day only. Headline priority (mockup v109): alarm, then a block that needs the operator (warning), then held positions ("Holding N …"), then a trading gate closed in config (a calm "Entries off · trading gate closed in config", never a warning), then the calm rest; with the gate closed the grey "Gate closed" badge stands beside whichever headline is shown (an alarm hides it). Layout by fit (`ViewThatFits`), never by character counts: pill and facts on one row, else the facts under the pill, else the pill takes the row and wraps with corners `Headline.wrappedRadius` (12). An alarm always takes the whole row: `Headline.alarmTint` (16 %), the full tone at `Stroke.regular`, title in the tone's text colour, detail `textSecondary`, no gate badge |
| A verdict | `Verdict.color` | ENTER and HOLD `accentText`, WATCH `infoText`, IGNORE `seriesATRText`, EXIT `warningText`: the Chart's explain card and decisions, Watching closely (tag and bar), both apps |
| A trade's reason tag | `Tone.exit(_:)` (on `Board.exitLook`), `Tone.openPosition`, `Tone.refused`, `Tone.notEvaluated` | By the reason, never the result (mockup v99, MacTrades and IOSActivity): OPEN and STRATEGY EXIT `accent`, STOPPED OUT `series` (pink), CLOSED, END-OF-DAY and every other close (operator, lost stream, an entry not filled, a reason this app does not know) `neutral`; a protection failure (stop rejected, unprotected too long; no board draws one) `loss`; REFUSED `warning`, NOT EVALUATED `neutral` |
| A bot event | `Tone(Board.Event.Tone)` | The bot's event tones (ticker, journal, stage details) mapped once to design tones |

**Numbers** come only from `Formatting.swift` (rule `format`): locale-independent, a "." separator
and the U+2212 minus in every language, so a figure reads the same on both apps in English and
Spanish.

| API | Output | Use |
|---|---|---|
| `Money.price` | "0.4567", "0.5000", "1.00", "12.35" (half away from zero), "1,234.50" | Every price: chart axes, readouts, tags, positions, trades, stops, entries. Rule: below $1 four decimals, from $1 two (`subPennyBelow`, `subPennyDigits`); from a thousand grouped with "," in every language. A chart `Double` is read through its shortest text (`Money.decimal`), so 12.345 shows 12.35 |
| `Money.value` | "0.4567", "−0.0123", "1,234.50" | A chart study's value or scale (VWAP, EMA, MACD, RSI, ATR): a price's tick with its minus |
| `Money.signedUSD` | "+$11.80", "−$1,234.50", "$0.00" | A money result (a day, a trade, an open position, MAE/MFE), zero unsigned, grouped with "," |
| `Money.signed` | "+0.6", "−1.0" | A signed figure that is not money, with its digits named (R, a delta of a count); a calendar cell's compact day result is the one figure on purpose without "$", marked `// figure:` |
| `Money.priceChange` | "+0.06", "−0.0012" | A price's move per share, at that price's tick (the prices after an exit, the chart's change): a move, not an amount, so no "$" |
| `Money.usd` | "$250.00", "$1,000,011.80", "−$4.10" | An amount that is not a result: room, limits, balances, fees (never a plus), grouped with "," |
| `Money.wholeUSD` | "$5,000", "$50.50", "−$5,000" | An amount set in whole dollars (a trading rule's limit): cents only when it has some, a minus only below zero, grouped with "," |
| `Money.plain`, `Money.number` | "12.30" / "−0.12" | A plain figure that is not money (statistics, seconds; not grouped), its digits named; with its minus only below zero |
| `ClockText.minutes` / `.seconds` (TickrKit) | "14:06" / "16:58:34" | Every clock time: New York, 24-hour in every language (never "4:58:34 PM") |
| `Percent.signed(fraction:)` / `(points:)` | "+6.21%", "−0.40%" | A price change: `changeDigits` 2 (the Chart's day change and readout, both apps); a screener's change `moverDigits` 1 |
| `Percent.plain` | "52%" | A share or win rate (`StatDigits.percent`) |
| `Volume.compact` | "950", "23.4K", "1.2M" | A share volume (en_US short names in every language) |
| `DayText.day` | "Mon Nov 16", "lun 16 nov" | A trading day: weekday, then the date, no comma, the New York day, in the person's language |

Money is always in dollars: the `format` rule of `check_swift_rules.py` fails a `Money.signed`,
`Money.plain` or `Money.number` call at the cents default (an amount without its "$"), the bot's raw
text of a money or price field (`fill.feesUsd?.text`), and "USD" written after an amount in an
L10n text. A money tone that only means something when there is some (a realized loss, a
reservation) is neutral at "$0.00": `Tone.loss`, `Tone.amount`.

A chart value that is not a number (NaN, infinity) shows the shared dash `Money.missing` ("—"),
never "0.0000". A line setting an `accessibilityValue` may let VoiceOver read a number in the
person's locale.

## Spacing (`Tokens.Space`), 4-point grid

| Token | pt | Use |
|---|---|---|
| `xxs` | 2 | Inside badges, value and unit |
| `xs` | 4 | Icon to label, lines of a compact row |
| `s` | 8 | Items in a row, rows of a list |
| `m` | 12 | Groups inside a card, banner padding |
| `l` | 16 | Between cards; card inner padding |
| `xl` | 24 | Around a screen's content, between sections |
| `xxl` | 32 | Large blocks on wide screens |

## Corner radius (`Tokens.Radius`)

| Token | pt | Use |
|---|---|---|
| `small` | 6 | Badges, tags |
| `chip` | 6 | Every chip (`ChipFace`: choice, on/off, menu label, small data chip), as the boards' `.u-chip` |
| `medium` | 10 | Banners, inset panels |
| `large` | 14 | Small cards (sidebar, menu-bar panel, panels over the chart or a screen) and panels inside a card |
| `card` | 18 | Standard cards on every platform (iPhone, iPad, Mac): Overview, Symbols, the Chart's pane and rail, Trades, the Mac's Settings, Notifications. The radius follows the card's size, never the platform. iPhone and iPad Settings and Config are system `Form` sections: the system's grouped form draws their corners, no token |
| `notice` | 28 | A floating notice or toast (`.notice`): round ends with one or two lines; a taller one keeps these corners, so no line's end stands outside the glass |

## Typography (`Tokens.Typography`)

System font. Numbers, prices, symbols and protocol values are monospaced so digits line up. Text
in rows uses the platform text styles so Dynamic Type applies.

| Token | Font | Use |
|---|---|---|
| `title` | 28 pt bold | Screen header title (the product name, in `infoText`) |
| `largeTitle` | `.largeTitle` bold | A pushed iPhone screen's title over its content, where the bar would cut it, and always on the folded Duo (`ContentTitle`) |
| `display` | 44 pt bold mono | A headline figure set apart from cards (Overview's day result on the Mac) |
| `hero` | 34 pt bold mono | The one key figure of a screen inside a card |
| `panelFigure` | 32 pt bold mono, tracking −1 | The day result in the Mac menu-bar panel |
| `metric` | 24 pt bold mono | Large figures in cards |
| `heading` | 22 pt bold | A screen's heading in its content ("Today · Mon Nov 16" on Trades) |
| `quote` | 20 pt semibold mono | A price beside a symbol heading (the Chart's last price) |
| `figure` | 18 pt bold mono | Figures in compact tiles and stat rows (Trades' day figures, performance) |
| `statusHead` | 14 pt bold | A card's one status line in words (the Mac Bot card's "All checks pass" and its other states); never `figure` |
| `body` / `bodyMono` | `.body` | Values in rows |
| `callout` / `calloutMono` | `.callout` | Labels, explanations |
| `caption` / `captionMono` | `.caption` | Secondary notes |
| `subheadlineMono` | `.subheadline` mono | A detail line under a figure or beside a symbol (menu-bar panel); the Mac title bar's connection status |
| `headingMono` | `.title3` mono | A symbol heading a compact row (menu-bar panel positions) |
| `dayStepper` | 11.5 pt mono | The Mac title bar's day stepper |
| `label` | 11 pt semibold mono, uppercase, tracking 0.8 | Card section labels |
| `badge` | 10.5 pt bold mono, tracking 0.6 | Badges and tags |
| `annotation` / `annotationBold` | 10.5 pt mono | Chart axes, ticker, pipeline values |
| `symbol` | `Size.iconWellSymbol` semibold | SF Symbols in icon wells |
| `symbolCompact` | 13 pt semibold | SF Symbols in compact round icon buttons |
| `button` | `.body` semibold | Command buttons (bot controls) |
| `chip` | `.callout` bold mono | Figures naming a symbol (position tabs, flow chips) |
| `chipTitle` / `chipSmallTitle` | 13 / 11 pt bold mono (iOS footnote / caption2) | A chip's title (`ChipFace`), a small chip's (`.u-chip.sm`) |
| `segment` | 12.5 pt semibold (iOS footnote) | A `SegmentSwitch` segment's title |
| `buttonCompact` | `.callout` semibold | Compact buttons |
| `chipValue` | `.headline` bold mono | Figures of metric chips, icon metrics, large delta tags |
| `chevron` | `.caption2` bold | Chevrons and direction triangles |
| `link` | 12 pt semibold | A card header link (`HeaderLink`) |
| `footerLink` | 12.5 pt semibold | A card footer link's title (`CardFooterLink`) |
| `backTitle` / `backChevron` | 15 pt medium / 17 pt semibold | The back capsule's name and chevron (`BackCapsule`) |

Sizes above are the Mac's (macOS has no Dynamic Type). On iOS every role follows a text style, so
Dynamic Type scales it: `label`, `badge`, `annotation` → `.caption2`; `metric` → `.title2`; `hero`
and `display` → `.largeTitle`; `heading` → `.title2`; `quote` → `.title3`; `figure` → `.headline`; `statusHead` → `.callout` bold; `title` and `subtitle` → `.title`; `symbol` → `.subheadline`;
`panelFigure` → `.largeTitle`; `symbolCompact` → `.footnote`; `link` → `.footnote`; `footerLink` and `backTitle` → `.subheadline`; `backChevron` → `.body`. At the default text size these match the design within a point or two.

## Lines (`Tokens.Stroke`)

| Token | Value | Use |
|---|---|---|
| `hairline` | 0.5 pt | Grids, chart guides |
| `thin` | 1 pt | Card borders, separators, level lines |
| `regular` | 1.5 pt | Indicator lines, outlines |
| `bold` | 2 pt | Price lines, sparklines |
| `ring` | 12 pt | Rings |
| `gauge` | 5 pt | Small gauge ring (`MiniRing`) |
| `dash` | 5 on, 4 off | Stop and entry levels |
| `dashFine` | 3 on, 3 off | Crosshair, planned outlines |

## Opacity (`Tokens.Opacity`)

| Token | Value | Use |
|---|---|---|
| `wash` | 0.10 | Banner backgrounds, a selected chip's wash |
| `glow` | 0.14 | Light background glows |
| `faint` | 0.35 | Volume bars, inactive fills |
| `shadow` | 0.12 | Light card shadow |
| `border` | 0.45 | Accent-tinted borders |
| `muted` | 0.55 | A faded mark (the loader's beam tail, the live brand mark's fade) |
| `medium` | 0.70 | Inactive elements, pulse start |
| `overlay` | 0.85 | Readouts over content |
| `flash` | 0.22 | A new row's tint as it arrives (`arrivalFlash`) |
| `rowHover` | 0.06 | A footer link's row under the pointer (`CardFooterLink`) |
| `tint` | 0.14 | A tinted chip's fill (the footer link's chevron chip) |
| `badgeFill` | 0.14 | A `Badge`'s fill (`.u-badge`) |
| `linkHover` / `linkOutline` | 0.20 / 0.22 | A header link's fill under the pointer and its tinted outline (`HeaderLink`) |
| `disabledLink` | 0.42 | A disabled footer link's title, count and chip (`CardFooterLink`): an option on screen that cannot be used yet |

## Text is never cut

Rule: no truncated or clipped text anywhere in the apps, in English and Spanish.
A text that does not fit wraps, or its layout adapts (a row stacks, a column widens, a card grows
or its pane scrolls); a font never shrinks below its token, and nothing is hidden to make room.
A text that must stay on one line (a chip, a badge, a figure) takes its whole width with
`.fixedSize()`, and the layout around it makes the room. So the apps use no `.lineLimit`,
`.truncationMode`, `.minimumScaleFactor` or `.allowsTightening`: rule `truncation` of
`apps/scripts/check_swift_rules.py` rejects them on every pull request, and the layout sweep
(`.github/workflows/layout-sweep.yml`) reads every picture with `apps/scripts/find_truncated_text.swift`
and fails on any text that ends in an ellipsis the String Catalogs do not have.
A message field grows with its text up to a number of lines and then scrolls: its constant is named
`fieldLines` (`.lineLimit(Self.fieldLines)`), the one line limit the rule lets through.

A card link ("Open chart", "Details") ends only with the disclosure chevron (`HeaderLink`,
`CardFooterLink` in TickrDesign); its title carries no arrow. "→" stays only inside data
("7.15 → 7.48").

## One look per element

Rule: the same element looks the same on every screen of both apps, and the
apps follow the design boards. A control drawn on both apps is one TickrDesign component; an app
arranges components and never restyles them. `apps/scripts/check_swift_rules.py` checks it in
apps/macos and apps/ios on every pull request:

- rule `styles`: no `ButtonStyle`, `PrimitiveButtonStyle`, `ToggleStyle` or `LabelStyle` of an
  app's own; every control look lives in TickrDesign;
- rule `system-buttons`: no system button look (`.bordered`, `.borderedProminent`,
  `.borderless`, `.link`, `.buttonBorderShape`). A button whose label is its own face (a
  `HeaderIcon`, a bare glyph in a row, a calendar's arrows) takes `.buttonStyle(.glyph)`;
- rule `controls`: no system segmented `Picker` (`.pickerStyle(.segmented)`,
  `SegmentedPickerStyle`), only `SegmentSwitch`; no chip look of an app's own (a `ViewModifier`
  named …Chip…), only `ChipFace` and the `.chip` styles;
- rule `symbols`: one SF Symbol per meaning (`Symbols` below); a symbol competing with a shared
  one (`chevron.left` for "previous", the outlined triangle for "failed") fails;
- rule `components`: no view or style type name declared in both apps. A screen or card of one
  app (a name ending in View, Card, Page, Sheet, Panel, Section, Screen or Chart) is that app's own
  arrangement; the pairs written before the rule are listed in the script (`KNOWN_TWINS`) until
  they move into TickrDesign, and a test keeps that list from going stale.

Which component shows which fact, on both apps:

| Fact | Component | Board |
|---|---|---|
| Configuration valid / invalid | `StatusPill` with `Symbols.passed` / `Symbols.failed` (Mac Settings › Config, iOS Settings and Configuration) | MacSystem, IOSSystem ("✓ VALID") |
| Trading gate open / closed | `Badge` (`profitText` open, `warning` closed; the cause in the caption under it): iOS Settings. Beside a status headline the badge says whether the bot may enter now (`EntryGate`, the headline's row above) | Main ("ENTRIES OPEN") |
| A strategy version ("v3") | `Badge(verbatim:color:keepingCase: true)` / `Badge(keepingCase:)`: a version keeps its own case, never "V3" | MacLab, IOSHome |
| Planned, not built yet | `Badge(_:tone: .highlight, planned: true)` | every board's `.bl` |
| Whose rule refused an entry | `RefusedRuleLine`: `Badge(keepingCase:tone:)` "Your limit" `info` (a limit of Trading rules) or "Bot rule" `neutral`, then the rule's value beside its limit in `annotation` ("Quote 8.4 s old, limit 5 s" of one entry; "Limit 2%, up to 3.1% today" or "Cap $1,000, up to $1,240 today" of a count); no badge for the person's own pause and for a cause the app does not know. `RefusedSymbolsList`: the symbols one rule refused, with their times and "×5". `RefusedTally`: "22 blocked by 5 rules ›" over the signals not taken, to the Lab's count | PBlocked |
| A day's clean-day verdict | `Badge` (`profitText` "Clean day · broker and records agree", `warningText` "Needs a look · N ›"); a not-clean badge is a button (`NeedsLookButton`) that opens every cause with its facts and occurrences, a popover from the badge on the Mac and a sheet on the iPhone and iPad, never codes or journal rows. Mac Trades and Overview headers (`CleanBadge`), iOS Home's recorded day; only the own-trades line (`OwnTradesLine`, "Your own trades in the account: SOFI, UK.") runs under it | MacTrades, Main, IOSHome |
| A segmented switch, its chosen segment a raised thumb that slides (Mac Settings theme, Chart range and type, Lab replay span, Activity panes, Watching closely sort) | `SegmentSwitch`; `fit:` sizes segments to their titles (Mac Chart); a `DesignGlyph` may lead a segment (the chart type: candles / line, both apps, a row of its own on iPhone) | Controls, Activity (`.u-seg`) |
| A chip (Chart symbols, ranges' intervals, studies, LIVE, zoom; Lab version and day pickers; a symbol's screeners) | `ChipFace`: `.buttonStyle(.chip(selected:tone:))`, `.toggleStyle(.chip)`, `.chipFace(selected:tone:)` on a `Menu` label, `.chipFace(selected: false, small: true)` for data | Controls (`.u-chip`, `.u-chip.sm`) |
| A Lab version's role (active / trades, candidate) | `Badge(_:tone:)`: `accent`, `warning`; no dot, no symbol | MacLab, IOSLab |
| The configuration as running (Mac Settings › Config) | `Badge(_:tone:)`: "Same as running" `neutral`, "Changed since start" `warning` | MacSystem |
| A symbol's outcome (Mac Symbols) | `Badge`: Passed `profitText`, "At <stage>" `infoText`, "Dropped · <stage>" `seriesATRText`, "Not reached · <stage>" `warningText`; the detail after it in `textSecondary`; WATCH as a blue `Badge` beside it (`VerdictTag`) | MacSymbols |
| The Symbols table's columns (Mac, iPad, unfolded iPhone Duo) | `SymbolsTableFit.Arrangement`, the widest that fits: `whole`; `compact` with the reason under its badge and the stage under its track; `narrow` with the time under the symbol, the change under the price and `shortTitle` titles. Every title sorts in all three and answers a tap over its column's width, at least 28 pt tall (the least control of iOS and iPadOS; two stacked ones share a 56 pt title row); it scrolls sideways only below `narrow` | MacSymbols, IOSDuo |
| The Symbols list on an iPhone's side (below XXL text) | `Screen.sideSubtitle(_:)`: the day and time under the title in the bar, where the bar shows them whole (`ScreenBarMetrics.subtitleFits`) and its centre is not empty; else (`subtitleInBar` false: a message in the bar, a cause, a small iPhone, a folded Duo) under the caption beside the switch, wrapping. The search field stands in the bar, a row takes one line | IOSSymbols |
| A verdict tag (WATCH, IGNORE) | `Badge` in the verdict's colour (Mac `VerdictTag`, iOS `WatchingRow`) | Main, IOSPosition, MacSymbols |
| A trade's reason tag (OPEN, an exit reason, REFUSED, NOT EVALUATED) | `Badge` (Mac Trades table, iOS Activity rows); the tones are `ui-one-meaning`'s exit map | MacTrades, IOSActivity |
| A stop's state in a position's detail (VERIFIED) | `Badge`: `profitText` verified, otherwise `warningText` (Mac "Position on chart") or `lossText` (iOS position chain). In a status that no longer stands (a silent bot, a failed read) a verified stop is `warningText`, "checked 15:03:09" with the time of the last broker read, and a watched one is `warningText` under its own name: `StatusV1.stopSaid` | MacChart, IOSPosition |
| "Show all N" under a card's rows | `CardFooterLink` with the count and the hint "closest 3 of N" (Mac Overview and iOS Home Watching closely) | Controls, Main |
| A link in a card's header | `HeaderLink`; one that pushes a screen is a `NavigationLink` with a `HeaderLinkLabel`, styled `.headerLink()` (iOS Home funnel "Risk ›") | Controls, IOSHome (`.hlink`) |
| Nobody signed in | `guestSignIn` in the environment (nil with an account and at a development address) decides every signed-out look: Settings keeps the account ("Not signed in", "Sign in") and this app only; the sign-in screen has the card "Without an account" (Demo day, App settings) on its first step; the demo day has `GuestBanner` over its first card; the Mac's menu-bar panel says "You're not signed in". Notifications are asked for only after a sign-in | IOSHome, Main, MacSignIn, IOSSignIn, IPadSignIn |
| The demo day | One sign, at the top of every screen: the header's `EnvironmentBadge` (dashed violet DEMO) in place of Paper or Live trading, from the Demo day switch or the tour; opening it starts the tour for whoever has not seen it, once; Mac Settings › Look and menu bar shows the same badge beside its switch. No second DEMO mark anywhere: none on commands, none next to the day | IOSHome, Main, TourDemo |
| Retry after a failed read | `.action(.secondary, size: .compact)` | Controls, IOSPosition |
| The way back to today | `TodayButton`: the Mac title bar's Today, the iPhone's Home day line and Activity calendar | Mac boards (`.tbtn`) |
| The way back from a pushed screen | `BackCapsule` + `.backCapsule` (iOS `BackButton`) | Controls |
| The Mac title bar's buttons (sidebar, ‹ ›, Today) | `TitleBarButtonStyle` (`.titleBar(square:)`), one size: `width` × `height` 32 × 28 pt (macOS's regular control height), radius 7 | Mac boards (`.tbtn`) |
| A header's icon button (iOS) | `HeaderIcon` in a `.glyph` button: the 40 pt glass circle in a 44 pt touch target | iOS boards (`.gbtn`) |

Mockups v98 and v99 settled the boards that drew an element more than one way (segmented
switches, chips, the Lab version role, the clean day): each is now the one component above.
`check_swift_rules.py` rule `controls` keeps it so: no system segmented `Picker` and no chip look
of an app's own in the apps. Still to come, each in its own change: the Chart rail's past-day tags
(TRADED, WATCHED, SKIPPED) once the API gives a past day's symbols; `EnvironmentBadge` and the demo
chip (after #499).

On iOS every chip and every link answers taps over `Size.touchTarget` (`touchTarget()`), drawn
size unchanged.

## Symbols (`Symbols`, TickrDesign)

| Symbol | SF Symbol | Meaning |
|---|---|---|
| `previous` / `next` | `chevron.backward` / `chevron.forward` | One step back or on (days, months, the back capsule, a link's disclosure chevron); turn with the reading direction |
| `pause` | `pause.fill` | Paused: entries paused, the Pause command |
| `failure` | `exclamationmark.triangle.fill` | A read or an action that failed (a failed day, chart bars that did not load) |
| `passed` / `failed` | `checkmark.circle.fill` / `xmark.circle.fill` | A check that passed or failed: a valid configuration, a verified backup, a command done or refused |

## Sizes (`Tokens.Size`)

| Token | pt | Use |
|---|---|---|
| `dot` / `dotSmall` | 8 / 6 | Status dots |
| `iconWell` / `iconWellSymbol` | 44 / 15 | Round icon wells |
| `stage` | 52 | Stages of the live flow |
| `stageGlyph` | 22 | The line glyph in a live-flow stage (`DesignGlyph`, the board's own paths, 2 grid units = 1.8 pt stroke) |
| `choiceSymbol` | 24 | Height of a symbol over a choice cell's name (`ChoiceSymbol`) |
| `menuGlyph` | 13 | The settings gear (`DesignGlyph.settings`) in the macOS menu-bar panel, at `Stroke.glyphHeavy` (2.2 grid units); elsewhere the gear is stroked at `Stroke.gear` (1.9). Both apps draw this one gear for Settings (iOS Home header, Mac menu bar, the Mac sidebar's foot), never an SF Symbol |
| `dayResultWidth` | 324 | Overview's day result beside the header |
| `gridColumnMin` | 300 | Narrowest column of a card grid before it stacks |
| `logo` / `logoSmall` | 52 / 26 | Brand mark's tile (`BrandMark`) in a header, a panel |
| `sparkline` | 34 | Sparkline height |
| `bar` | 8 | Progress bar height |
| `barThin` | 4 | Thin progress bar inside a row (Watching closely) |
| `ticker` | 22 | Ticker strip height |
| `flowMark` | 7 | A symbol's dot on the live flow board |
| `flowChip` | 96 | Least width of a live-flow symbol chip |
| `sideColumn` | 378 | Side column of cards |
| `contentMaxWidth` | 1500 | Content stops growing and centres |
| `shadowRadius` / `shadowOffset` | 10 / 6 | Light card shadow |
| `riseOffset` | 12 | Rise-in distance |
| `touchTarget` | 44 | Least height of a large button |
| `iconButton` / `iconButtonCompact` | 36 / 28 | Round icon buttons |
| `glyph` / `glyphCompact` | 30 / 22 | State glyph tiles |
| `rowSymbol` | 16 | Symbol column of a `ValueRow` |
| `miniRing` | 52 | Small gauge ring |
| `hintMaxWidth` | 260 | Widest hint bubble |
| `popover` | 340 | Widest a detail popover grows (a live-flow stage's details); it narrows and wraps where the screen is narrower, never clips |
| `ringHalo` | 60 | Reach of the halo behind a ring |
| `glassShadowRadius` / `glassShadowOffset` | 7 / 4 | Soft shadow under a glass control (`glassSurface`: back capsule, header icons) |
| `headerLink` | 24 (Mac) / 30 (iOS) | A card header link's capsule (`HeaderLink`); on iOS its touch target is `touchTarget`, part of the layout in a header and past the capsule in a card's last line (`endsCard`), where the card keeps its own padding |
| `footerLink` / `footerChip` | 36 (Mac) / 44 (iOS), 22 | A card footer link's row and its round chevron chip (`CardFooterLink`) |

## Motion (`Tokens.Motion`)

| Token | Curve | Use |
|---|---|---|
| `quick` | snappy | Values rolling, toggles, selection |
| `standard` | spring 0.5 s, damping 0.85 | Views in and out, list changes, section switch |
| `entrance` | spring 0.7 s, damping 0.85 | Cards rising as a screen appears |
| `fill` | spring 1.2 s, damping 0.9 | Rings, bars, counters filling |
| `draw` | ease-out 1.4 s | Lines and charts drawing themselves |
| `stagger` | 0.05 s | Delay between cards of a screen |
| `pulseSeconds` / `pulseScale` | 2.4 s / ×2.2 | One pulse ring per real event (never a loop) |
| `breatheSeconds` / `breatheScale` | 2.4 s / ×1.08 | One swell of a glow when its value changes (never a loop) |
| `rotationSeconds` | 3 s per turn | Radar sweep; it and the blips move only while the bot runs with live, fresh status (`OrnamentGate`), still otherwise |
| `blipScale` / `blipLagSeconds` | ×1.9 / 0.8 s | The radar's two blips: each one's ring (every `pulseSeconds`, ornament) and the second one's lag; also the session now dot's ring, once each time now passes a mark of the session (open, last entry, flatten, close) |
| `openingSparkDelaySeconds` / `openingSpark` | 0.45 s / ease-out 0.25 s | macOS opening: the level slides in as the letter nearly appears |
| `cellStagger` | 0.025 s | Delay between the tiles of a grid filling in (Trades calendar, on appear and month change) |
| `cellLift` | 2 pt | Rise of a calendar tile under the pointer (`quick`) |
| `flash` / `flashSeconds` | ease-out 1.6 s | A genuinely new row's tint fading out (journal, not-taken signals), once per row |
| `tickerSpeed` | 22 pt/s | Event ticker on iPhone, iPad and Mac, whatever the row's length (edges fade over 6% of its width). A finger holding the strip, or the pointer over it on the Mac, stops it where it is. A tap (a click) on an event, moving or still, opens the journal at it with its line marked: iPhone Activity › Journal (a refused entry: Not taken), the Mac's and iPad's Overview journal card (or its sheet when the card hides the line) |
| `pop` / `popStagger` | spring 0.5 s, damping 0.55 / 0.4 s | A dot popping in (`popIn`): the protection chain's steps, one after another, and again when a step changes |
| `bump` / `bumpSeconds` / `bumpScale` | ease-in-out, two halves of 0.6 s / ×1.35 (iPhone), ×1.25 (Mac) | A count growing and settling once when it rises (`bumps(on:)`: Lab refusal counts), never when it falls or first appears |
| `pressScale` | ×0.97 | Buttons and chips while pressed |
| `rowPressScale` / `backPressScale` | ×0.99 / ×0.96 | A footer link's row and the back capsule while pressed |
| `linkNudge` | 2 pt | A footer link's chevron chip moving on under the pointer |
| `glyphPulseScale` | ×1.35 | Pulse outline of a live state glyph, once per event; also today's Trades calendar tile, once per change of today's trading (a trade closed, a position opened or closed) |
| `hintDelay` | 0.45 s | Hover before a hint appears (Mac) |
| `clockTickSeconds` | 1 s | Redraw of clocks, ages ("3 s ago") and the session bar's cursor |
| `nowGlide` | linear, `clockTickSeconds` (1 s) | The session strip's now line (Settings) gliding to each new minute, at an even pace: one move per real change of the time |

## Loss-room ring (`Tokens.Room`)

| Token | Share of the daily limit | Use |
|---|---|---|
| `calm` | 0.5 | Room below it turns the ring amber |
| `alarm` | 0.2 | Room below it turns the ring red |

## Entry model pieces (`Tokens.Model`)

| Token | Value | Use |
|---|---|---|
| `barHeight` | 6 pt | The confidence meter's track and fill |
| `tickHeight` | 14 pt | The cutoff tick, taller than the bar; the meter's height |
| `tickWidth` | `Stroke.bold` | The cutoff tick's width |
| `barMinWidth` | 80 pt | Least width of the meter's bar |
| `trackOpacity` | 0.18 | The track: the fill's colour at this opacity |
| `reasonRows` | 5 | Most reasons a `SignedReasonList` draws |

## Live Activity (`Tokens.LiveActivity`, mockup v361)

The iPhone's Lock Screen card and Dynamic Island (`apps/ios/Widgets`), drawn from the content-state
the bot pushes (TickrKit `TickrActivityAttributes`), in look B (board PLiveStates). The Lock Screen
card and the expanded island share one body within the system's 160 pt: the tickr.bot wordmark
(`StillWordmark`, drawn once with no measuring) beside the day's result, the state line beside
"Refresh 0:15" ("Nuevo en"), a countdown from the push's `pushed_at` to its `refresh_at` that starts over with each push, or "Updated m:ss" (a timer from `status_at`) from a bot that sends no push times, the silent footnote on its own line (a pause reason is in the app: any length must fit 160 pt),
up to `maxRows` rows, most urgent first (`quietRows` while silent; one fixed layout per
state, never `ViewThatFits`, which would stretch the card to 160 pt), and the Positions (count chip), Chart and Activity buttons, which open those tabs
through `tickrbot://` links (`AppLink`). Every state mark sits in one `markBox`: a ringed teal
(`accent`) dot while every stop is protected, a plain teal dot with no position open, an amber
(`warning`) dot while entries are paused, a red (`loss`) ring for a stop not confirmed or the bot's
own silent push, and a grey clock while a stale activity waits (mockup p-silentsplit: the state
line, keyline and result grey, the rows dimmed to `silentRows`, never red or "!" for staleness
alone). The day's result takes `Palette.result`. The island is always black (the system's); the
Lock Screen card is `Palette.liveCard`, black, drawn in the dark appearance. Rows use the shared
`StopTargetBar` (thinner, no ring), or "stop $X" while the bot has no target. The compact island
shows the wordmark's "t" (`compactMark`), the mark and the count (`compactGap` apart), and on the
right two short lines that fit its fixed height: the result (grey while nothing new arrives),
"! ABCD" or "! Bot" (`compactBadgeGap`); under it "Refresh" ("Nuevo en") and the countdown to the next push, or ("Hace") the update's age, the timer
held to `compactTimerWidth`, or `compactCountdownWidth` for the countdown to the bot's next push (a free timer text takes every point offered and stretches the
island), or a clock and the last update's time while nothing new arrives. The minimal island
(another app's activity holds the island) is the wordmark's "t" (`minimalMark`) in a ring
(`minimalRing`, `minimalRingWidth`) coloured by the day's result (grey at zero or while late),
red during the alarm and while the bot is silent. "Updated" is on the card and the expanded
island. The Lock Screen card keeps `cardMargin` all round in every state, `headerGap` under the
wordmark line and `buttonsGap` more above the buttons; within 160 pt the rows give way first.

| Token | Value | Use |
|---|---|---|
| `compactSize` | 14 pt | The compact island's count, "!" text and day result (semibold; the result with tabular digits) |
| `compactCaptionSize` / `compactTimerWidth` / `compactCountdownWidth` / `compactCaptionGap` | 10 / 32 / 24 / 3 pt | The compact island's second line, its age's and its countdown's fixed widths, the gap after its mark |
| `compactTrailingInset` / `cardTimerWidth` | 5 / 38 pt | Room at the compact island's trailing edge (timer overhang, rounded corner); the card's "Updated" timer width |
| `headerFigureSize` | 20 pt | The day result beside the wordmark (bold mono) |
| `captionSize` | 12 pt | "Updated m:ss" and the count chip |
| `rowSize` | 13 pt | A row's symbol and result, the state line, the silent footnote, the buttons |
| `wordmark` | 24 pt | The wordmark's mark height ("ickr.bot" 21 pt) |
| `compactMark` / `compactGap` / `compactBadgeGap` | 16 / 5 / 5 pt | The compact island's "t", its gaps, the gap after its "!" |
| `minimalRing` / `minimalRingWidth` / `minimalMark` | 24 / 2.5 / 12 pt | The minimal island's ring, its line, the "t" inside it |
| `markBox` | 14 pt | The box of every state mark (8 pt dot, 14 pt ring at 1.5 pt, 14 pt clock) |
| `symbolColumn` | 60 pt | Least width of a row's symbol, so the bars line up |
| `figureColumn` | 64 pt | Least width of a row's result, so the bars end together |
| `barHeight` | 6 pt | The bar's track and fill |
| `knob` | 12 pt | The knob at the last price |
| `buttonHeight` / `buttonRadius` | 30 pt / 9 pt | The buttons, filled with the opaque `Palette.liveButton` (#252527) |
| `chipHeight` | 16 pt | The Positions button's count chip, filled with `Palette.liveChip` (#545459) |
| `cardMargin` / `headerGap` / `buttonsGap` | 16 / 6 / 4 pt | The Lock Screen card's margin; under the wordmark line; extra above the buttons |
| `expandedButtonsInset` | 8 pt | The buttons' extra side inset in the expanded island, clear of its rounded bottom corners |
| `maxRows` / `quietRows` | 1 / 0 | Most rows; while silent |
| `silentRows` | 0.45 | The rows' opacity while silent or waiting |

## Candle charts (`Tokens.Chart`)

| Token | Value | Use |
|---|---|---|
| `pricePadding` | 0.08 | Space above and below the visible prices, share of their range |
| `volumeShare` | 0.22 | Height of the volume bars, share of the price range |
| `zoomStep` | ×1.5 | Candles shown per zoom step |
| `studyPaneHeight` | 44 | Each study pane under the Mac's price pane (volume, ATR, RSI, MACD, stochastic), fixed |
| `priceMinHeight` / `priceUsualHeight` | 240 / 420 | The price pane of the Mac's and the iPad's chart fills what the study panes leave of the page, down to its foot, never less than the first; offered no height it is the second |
| `timeAxisHeight` | 22 | The time axis's labels under the Mac chart's bottom pane |
| `axisLabelHeight` / `levelTagHeight` | 13 / 17 | A price axis label and a level tag; a label closer to a tag than half of both is hidden |
| `extendedBandOpacityLight` / `extendedBandOpacityDark` | 0.05 / 0.09 | The pre-market and after-hours band: `textPrimary` at this share in light / dark (mockup v114), price area and volume |
| `sessionBoundaryOpacity` | 0.7 | A session boundary: 1 pt, `Stroke.dashFine` (3 3), `textQuaternary` at this share |
| `extendedVolumeShare` | 0.6 | Extended-hours volume bars, share of a regular bar's opacity |
| `bandCaptionSize` / `bandCaptionInset` | 9 / 6 Mac, 8.5 / 4 iOS | "PRE" / "AFTER" on a band, mono semibold, tracking `bandCaptionTracking` (.06 em); left out when the band is narrower |
| `sessionAxisLabelSize` | 10 Mac, 9 iOS | A Day / 5D time label, mono: sessions `textTertiary`, round times `textQuaternary` |
| `hourLabelSpacing` / `axisLabelGap` / `axisLabelInset` | 64 / 8 / 0 Mac, 56 / 6 / 8 iOS | Least room for a round time, between any two labels, and from the chart's edges |

The Mac chart's panes (`PaneStack`, mockup v103) ask for exactly price + panes + time axis, so the
card holds them whole: nothing is clipped and nothing scrolls inside. The price axis's own labels
give way to the level tags (last price, entry, stop, H / L) on both apps (`AxisLabels` in
TickrKit): "11.80" is never drawn under "L 11.78".

The price scale holds the candles on screen, the levels drawn across the chart (an open
position's entry and stop) and every line that is switched on over them (VWAP, the EMAs, the
moving averages, the Bollinger bands), so a VWAP far above the price is drawn, not cut
(`ChartPriceSpan`). Every series and marker is clipped to the plot: a value off the scale ends at
the plot's edge and never draws over the controls around the chart. On iPad and the unfolded Duo the
clip of a zoomed price pane that carries the time labels reaches `Tokens.Chart.timeAxisHeight` lower
(`PlotClip`), or it would cut them; the price pane therefore leaves out the last price's line, a
decision and a trade that are off its scale.

Day and 5D are one continuous chart of every session (mockup v113): the candles sit back to back
on every range (`ChartSeries.gapless`), so no night, weekend or minute without trades leaves a
hole; a trade, decision or entry is placed by `GaplessClock`. `SessionAxis` (TickrKit) gives the
parts of the day: a band behind the pre-market and after-hours, a dashed boundary where a part or a
day begins (none at the left edge), and the labels, placed in order by `AxisLabelPlacer` (sessions,
then the end, then round times; a session label falls back to its short form). Today's Day chart
keeps the rest of the day as empty slots, from the calendar's session (GET /jobs), so the scale
never jumps: the pre-market and regular session to their end, the after-hours as many slots as the
session before had (`previous_after_candles`). A new candle never moves the person's zoom or
scroll (`ChartViewport.take`): a fitted chart stays fitted, a window at the live edge follows it. Today's session comes from market data (GET /chart, 1d); a
recorded day from the bot's capture (regular session only). Every screen that shows a symbol's
bars or last price of a day (the Chart, the Overview's and the Positions tab's position cards, the
Symbols detail's line) reads them through `DayBars` (TickrKit), so they never show two prices
for one moment (one source of truth per value). Choosing Day opens the whole session in
5-minute candles, 5D in 30-minute ones.

Statistics on the Lab and performance cards use `StatDigits` (`Formatting.swift`): mean R and
profit factor with 2 decimals, win rate and confidence in whole percents.

## Replay of a day (`Tokens.Replay`)

`ReplayBar` (TickrDesign) takes the chart's period row while a finished day is played again: play and
pause, the day as a bar with a `markWidth` × `markHeight` tick at each of the bot's purchases (`info`)
and sales (`warning`), the minute shown, "To the next trade", the speed and Done. A wide screen also
has one minute back and on. What it shows comes from `ChartReplay` (TickrKit): only what the bot
recorded up to the minute shown, the stop where it stood then. `ReplaySession` reads the day (its candles,
trades and events; without any of them nothing plays) and runs the clock while the chart is on screen.
`ReplayDayButton` stands in the place of "Live": "Replay · Mon, Dec 21" in `warningText`, which opens the
days that can be replayed. While the day is read, or could not be, the row holds Done alone
(`ReplayWaitingBar`). The chart opens on the last 40 candles and follows the newest, with 5% of the
window free after it (`ChartViewport.replayRoom`), so a sale on the newest candle shows its mark; nothing live
is drawn.
The tool opens from a `ChoiceCell` on top of the chart tools (the cell of the chart types). Choice
cells stand in a `ChoiceGrid`: one width, and those side by side as tall as the tallest of them.

On the Mac, the iPad and the unfolded Duo the bar takes the whole controls row, the day stands in the header after
the price, and the chart opens on the last 90 candles (`Viewport.replay`). Scrolled back it stays put;
scrolled to the newest candle it follows again. Another day or bot chosen on any screen closes the replay. The rail shows what the bot held and had
done by the minute (`ChartFacts`, the whole-screen chart's side column) and the symbols it traded that day.

| Token | pt | Use |
|---|---|---|
| `railLeast` / `railHeight` | 60 / 34 | Least width of the day's bar, and the height of its touch area |
| `knob` | 18 | The knob |
| `markWidth` / `markHeight` / `markRise` | 3 / 6 / 7 | A purchase's or sale's tick, and how far above the bar's middle it stands |

## Backtest (`Tokens.Backtest`)

Rules of trading tried on past days. The same cards on the iPhone (the Lab tab), the iPad and the Mac (a
section of the sidebar); `wide` lays them side by side.

| Piece | What it shows |
|---|---|
| `BacktestPartSwitch`, `BacktestPeriodButton` | Day, Result or Rules; the chosen days, whose press opens `BacktestCalendar` |
| `BacktestSetChips`, `BacktestMoneyLink` | The sets of rules, each with the colour of its line; the money of the chosen one |
| `BacktestDayStrip` | Each day with its result |
| `BacktestStockList` | What the rules bought that day, the gainers, the losers, all |
| `BacktestChartCard` | The indicators with a tick or a cross at the purchase, the candles, the trades, the day's player |
| `BacktestTradeCard` | Why it was bought, why it was sold, what it made; for a stock not bought, which rule kept it away |
| `BacktestResult` | The total and its line, the figures, the other sets, the days, how it sold, the trades |
| `BacktestRulesEditor`, `BacktestSetList` | Every rule with its switch and value; the sets |
| `BacktestAskButton`, `BacktestAiPanel` | Opens the chat with the AI; the chat with its message field |
| `BacktestProposalCard` | Rules the AI proposes: what they change, and what they made on the days it saw and on the days it did not |

- An indicator that held at the purchase has a green tick, one that did not a pink cross. Indicators the
  rules do not use stand apart and carry neither.
- A purchase is a blue triangle pointing up, a sale one pointing down in the trade's result colour. The
  chosen indicator shades the stretches of the day on which it held.
- A set's colour comes from its place in the list. Pink is not one of them: it stays with losses.
- `BacktestGate` stands in for the cards until the bot has said what there is to try, and says why there
  is nothing.
- The chat stands beside the screen from `chatBeside` points on, `chatWidth` wide; on a narrower one it is a
  sheet, which closes when proposed rules are opened. Violet (`highlight`) marks what the AI made.
- The message field's microphone needs iOS or macOS 27; on 26 it is not there, and the system's own
  dictation still writes into the field.
- `ReplayBar` is the day's player here too, without its Done: the chart is always a finished day.

## Drawings on the chart (`Tokens.Drawing`)

`DrawingLayer` (TickrDesign) draws a person's lines over the candles in `cyan`, `warning`,
`highlight`, `orange` and `info`, in that order for new ones; `DrawingBar` takes the chart's period
row while the tool is open: every kind in a row on a wide chart, the chosen one on the iPhone. A drawing whose time is not on the chart is not drawn.
Touches on a drawing, and every touch while a kind to draw is chosen, are the drawing's; all others
scroll and zoom the chart. A level's price stands on the scale in the level's colour, clear of the
chart's own tags; the scale's plain prices (`ScalePrice`) give way to it, and it gives way to the price of the
pointer or the touched candle. A Fibonacci's words stay whole inside the plot, and those that would cover others are left out.

| Token | Value | Use |
|---|---|---|
| `line` / `selectedLine` | 1.7 / 2.4 pt | A drawing's line, and the selected one's |
| `fill` | 0.12 | Opacity of an area's or a channel's inside |
| `handle` / `ink` | 12 / 22 pt (Mac 20) | A selected drawing's handle, a colour's circle in the bar |
| `retracementDigits` | 1 | Decimals of a retracement's percent |
| `kindColumns` | 3 | Kinds across in the narrow bar's choice |

## Comparison of symbols (`Tokens.Comparison`)

`ComparisonPanel` (TickrDesign), a page of the chart tools, chooses up to four other symbols. Each
is a line over the candles by its change from the first candle on screen (`ComparisonLook`:
`highlight`, `orange`, `info`, `warning` by place); the price scale and its tags then read in percent,
and the price's averages and bands are not drawn. Percents have one decimal: none from 100% on, two on
a scale narrower than 2% (`PercentScale`). A symbol whose candles are not read yet, or that
has none here, stands in the legend with "—".

| Token | Value | Use |
|---|---|---|
| `line` | 1.8 pt | A compared symbol's line |
| `dot` | 9 pt | The line's colour on the symbol's chip |
| `chip` | 84 pt | Least width of a symbol's chip in the panel's grid |
| `symbolsShown` | 12 | Chips before "Show all" |

## Two charts (`Tokens.TwoCharts`)

The second chart shows the first one's day with its own symbol, period and chart type: under it on an
upright iPhone, beside it on the whole screen, the iPad and the Mac, where the side column gives its
width. `ChartHalfHeader` (TickrDesign) over each names it; the active one stands on `selection`, and the
period row, the chart type and the zoom act on it. `ChartSync` (TickrKit) shows the moment pointed at in
one also in the other. The studies' panes are not drawn while two are open; they stay chosen. The
drawing, the replay and the comparison close the second chart.

| Token | Value | Use |
|---|---|---|
| `header` | 32 pt | Least height of the line over each chart |
| `close` | 40 pt | Width of the × at its end |
| `stacked` | 246 pt | Height of each of two charts one over the other, grown with the charts' text, so no further than `CandleChart.largestText` |

## Components

| Component | Where | Rule |
|---|---|---|
| Card | `tickrCard()` + `CardLabel` | `surface` (`surfaceSunken` for the Mac journal's console), `Radius.card` on every platform, `Space.l` padding, `separator` border; light mode adds `shadow`. Cards sharing a grid row are one height (`filling()` on the Mac); in a row of a set height a card scrolls under its header when its content is taller (`ScrollsWhenTall`) |
| Card grid (Mac) | `Grid` of cards | Fills the window's width: equal columns of at least `Size.gridColumnMin`, `Space.l` apart; a narrower window stacks into fewer columns |
| Overview grid (Mac) | `WeightedColumns` | As the Main board: Live flow across the width; Watching closely, Positions, Safety with the bot at 1 : 1.4 : 1 in a 298-point row (cards scroll inside). The "Safety · bot" card has the bot's state pill in its header, the safety facts as `surfaceSunken` tiles in two columns (compact glyph, name in `caption`, value in `annotation` in its tone), then every command as small labelled buttons in two columns; the tiles scroll when the card is short, the commands never do; Risk room, Fast movers, the journal at 1.15 : 1.3 : 0.95 filling the rest of the window's height (at least 150 points). Below a 1040-point screen: Positions across, then the cards in two equal columns |
| Header link | `HeaderLink` (TickrDesign); `HeaderLinkLabel` + `.headerLink()` for a `NavigationLink` | A card header's way elsewhere (Details, Lab, Open chart, Review, the iOS Home funnel's "Risk"): a capsule `Size.headerLink` tall, its tone (`info` unless the card asks for another) at `Opacity.wash` fill (`linkHover` under the pointer) and `linkOutline` stroke, text in the tone's text colour in `Typography.link`, an optional leading symbol, the disclosure chevron last (never an arrow) |
| Footer link | `CardFooterLink` (TickrDesign) | A card's "Show all" (Watching closely on both apps): the card's last row, across its whole width under a `separator` hairline, `Size.footerLink` tall and one button: title in `footerLink` `textPrimary`, a count capsule (`annotationBold`, `surfaceSunken`), an optional hint right-aligned in `annotation` `textQuaternary`, then a `footerChip` circle of `info` at `Opacity.tint` holding the chevron in `infoText`; under the pointer the row tints `info` at `rowHover` and the chip moves on `linkNudge`. Disabled (`.disabled`), while the card's own step is busy (the code step's "Use passkey instead" during a send): title, count and chip at `Opacity.disabledLink`, the hint kept at full strength, no tint under the pointer; when title and hint do not fit on one line the hint goes under the title |
| Choice panels | `choicePanel`, `choiceSheet`, `chartKindSheet` (TickrDesign, `ChoicePresentation`) | The apps' own panels opened from a button or chip (chart tools, chart type, minutes, the day's symbols, lists of choices), never a system menu: a bottom sheet on an upright iPhone and at every accessibility text size, otherwise a popover from the button. An iPhone on its side gets the popover too, as a sheet there takes the whole height and hides the chart; the whole-screen chart's text is capped below the accessibility sizes, its panels' with it, so they are popovers at every setting. Turning the phone closes an open panel, except a sheet opened at an accessibility text size, which stays |
| Footer detail | `FooterDetail` (TickrDesign) | Every "Show all", "Details", "More" and "Why" of a card, on both apps (mockup v148): a `CardFooterLink` with a count or a short summary that opens a popover (Mac) or a sheet (iOS) holding the title, a round X and the content; a card never grows in place. `endsCard: false` for a link with more of the card under it. A capped list (`CappedList`) opens its rows in the same sheet (`CardSheet`) |
| Row expander | `RowExpander`, `ExpandChevron` (TickrDesign) | A row that discloses its own detail under it (a signal not taken, a decision, a config table, "Details" of a failed read): the whole row is the button, the `next` chevron at its end turns 90° while open |
| Back capsule | `BackCapsule` + `.backCapsule` (TickrDesign) | The way back from a pushed screen (iOS `BackButton`; available to the Mac's Symbols screen): glass capsule `Size.iconButton` tall, chevron and name both `textPrimary`; pressed ×`backPressScale`, dimmed to `Opacity.medium` |
| Loading | `Skeleton`, `.inFlight(_:)`, `ProgressLine` (TickrDesign) | See "Loading" below: a skeleton for content, a spinner in the button for a command in flight, a 2 pt line for an operation of known length; never a radar, never the system spinner |
| Confidence meter | `ConfidenceMeter(confidence:cutoff:)` (TickrDesign) | The entry model's score, 0...1 (outside drawn at the nearest end, not finite shows "—"): a capsule track at `Model.trackOpacity`, the fill to the score, a `textPrimary` tick at the cutoff, the percent after it in `calloutMono` bold. Tone: at or above the cutoff `accent` (as ENTER), below it `info` (as WATCH), no cutoff `neutral`. Percents are whole and rounded down, so a 69.9% never reads "70%" beside a 70% cutoff. VoiceOver: "Confidence", "74%, cutoff 70%" (`ModelText`, TickrKit) |
| Model reasons | `SignedReasonList` + `SignedReason` (TickrDesign) | A decision's top reasons, strongest first, at most `Model.reasonRows`: a `plus.circle.fill` in `profitText` (helps) or `minus.circle.fill` in `seriesATRText` (hurts), the shape saying the sign, then the caller's localized text in `callout` `textSecondary`, wrapped, never cut. VoiceOver reads "Helps" or "Hurts" before the text |
| Section label | `CardLabel` | `Typography.label`, uppercase, `textLabel` |
| Stat row | label … value | label `callout` `textTertiary`, value `bodyMono` |
| Badge | `Badge` (TickrDesign) | The apps' one badge (`.u-badge`), for a fact (exit reason, version, role, the trading gate, a day's clean verdict, an outcome): `Typography.badge` uppercase, tone text colour, `Opacity.badgeFill` (14 %) fill, `Opacity.border` (45 %) stroke, `Radius.small`, `Space.xs` × `Space.s` padding; words only, but for a leading symbol where a board draws one (`Badge(_:symbol:tone:)`: the closed gate's lock in `Typography.badgeSymbol`); `planned:` draws it dashed; a version keeps its own case (`keepingCase`) |
| Environment badge | `EnvironmentBadge` (TickrDesign) | The environment the bot runs in, the one look on every screen of both apps (Mac window header, Mac menu-bar panel, iOS Home header, the Trading mode card in both apps' Settings); never a hand-built chip, `StatusPill` or plain `Badge`. A `Badge`: the localized name in capitals, `Typography.badge`, `Radius.small`, `Opacity.badgeFill` fill and `Opacity.border` stroke in the tone that `EnvironmentBadge.Kind` picks from the status value: Sandbox `warning`, Production `loss`, the demo day `highlight` with a `dashFine` dashed edge, an unknown value `neutral`. VoiceOver reads "Environment: Sandbox" everywhere (`ApiText.environmentLabel`, a required argument). No size variants |
| Trading mode | `TradingModePanel` (TickrDesign) in the app's `SettingsCard` | The one content of both apps' Trading mode card (`EnvironmentBadge` in its header): paper \| live as `SegmentSwitch(shown:)`, "Ready for live trading" in `caption` over the count in `heading`, a `MeterBar` of the checks that passed, the next open check, and "Show all" which unfolds every check in place. A press on locked live opens a `CardSheet` with the open checks (a popover on the Mac). Once the bot says that it can be switched (`LiveControl`, GET /broker), a press on live opens "Turn on live trading?" (the account, the daily loss limit, a 2 s hold, then Face ID or Touch ID), and while live is on the card shows that and the row "Turn off live trading" (a 1 s hold) in place of the checks; its badge is `TradingModeBadge`, amber "Turning on" until the bot has moved and "Turning off" while the last live trades end. While it is being turned on, live is raised and "Stay on paper" or a press on paper takes it back at once. A changed money limit shows an amber notice with one teal `ActionCard` that Face ID or Touch ID confirms (`LiveLimitChange` names the limit); a next day's limit stands under "Real money is trading". On a device Apple has not confirmed the press opens "Confirm this iPhone first" with "Sign in again"; a Mac before macOS 27 is told to use another device, and a device without Face ID or Touch ID to set it up. A sheet closes when its question is answered elsewhere or the bot cannot be read; a refused press is noted only on its own button. The words and states are `LiveCard`'s, `LiveText`'s and `ReadinessCard`'s (TickrKit, GET /readiness); a bot without that route leaves the switch alone |
| Trading rules | `TradingRulesView`, `TradingRulesHistoryView` (TickrDesign) | The bot's rules the owner changes, one screen for every app: a row per rule (`SymbolTile` in the rule's own `Palette.rule…` hue, name, value), each opening a sheet with the figure between − and +, a `WarningBanner` on what the value means (`accent` stricter, `warning` looser with the day it starts, `neutral` no change) and a hold card of `Hold.ruleSeconds`. A waiting change shows in `warningText` under the name; a changed row flashes once when its sheet closes |
| Broker keys | `BrokerKeyPanel` (TickrDesign) in the app's `SettingsCard` | One row per key the bot knows, from GET /broker: paper or live, its last four characters, a `Badge` with its state, and a second row for a new key that waits to replace one. A press explains the state in a `CardSheet` (a popover on the Mac). It only informs: the apps never enter or change a key. A refused key's badge is red everywhere, a missing one's only where the bot trades; the row's symbol turns red only where the bot trades without a working key. A bot without the route shows no card |
| Command button | bot controls | `ActionButtonStyle` below |
| Live-flow chips (Mac) | `Marquee` | The screeners' symbols scroll across the top of the live flow: symbol in `chip`, below it the screener and change % in `annotation`, coloured by screener (gainers `profitText`, top actives `infoText`, losers `seriesATRText`; left out of the universe "skipped" in `textQuaternary`, struck through, the cause on hover); `surfaceSunken` fill, `separator` hairline, `Radius.medium`, at least `Size.flowChip` wide. Still on a recorded day. The latest event sits in the card's header before the clock, cut first when the title needs the room |
| Watching row (Mac) | `WatchingRow` | `surfaceSunken` box with `separator` hairline, `Radius.medium`: symbol in `chip`, verdict as a `Badge` (`VerdictTag`; IGNORE in `seriesATRText`), time in `annotation`; the deciding check in `captionMono`; closeness as a `barThin` capsule in the tag's colour, a dashed `dashFine` outline when unknown |
| Live-flow board (Mac) | `Pipeline` dots | Under each stage's value, today's symbols whose furthest stage it is (`FlowBoard`), as `flowMark` dots in the stage's own colour (whatever its state), at most 8 then "+N", wrapping within 104 points; amber while the broker stop waits, red if never confirmed. Universe and risk have a dashed tray, "left out" (`textQuaternary`) or "refused" (`seriesATRText`), naming the first two symbols and how many more, each one's reason on hover. A stage with no symbols shows nothing under it. A dot flies to its new stage (`matchedGeometryEffect`, `Motion.standard`) only when a new read moves it; hover names the symbol and the reason |
| Live-flow stage | pipeline | `Size.stage` circle filled with the stage colour at `Opacity.glow` over the card, `Stroke.bold` ring and a soft glow in the stage colour; name in the stage's text colour. Risk follows `Tone.risk` (Mac and iPad Overview, iOS Home): its own amber while entries are allowed, `neutral` for a calm "not now", without a current status and off by the schedule, `warning` in a close or a pause, `loss` for any other block and a stopped bot. Checked follows `BrokerCheck.tone`: its own lime while the last comparison agrees and holds (`BotHearing.holdsLastCheck`: a heard bot, or one at rest), `warning` for an old match of a bot that should answer and for fences that raise no alarm, `loss` for a mismatch and any other fence, `neutral` while nothing was compared; the detail it opens says an old match and "no fence" in amber too |
| Accent | `.tint` | `info` for links, selection and system controls on both apps, never the system blue |
| Planned tag | `Badge(planned: true)` | BACKLOG: the `Badge` in `highlight`, dashed `dashFine` outline, no fill, `Radius.small` |
| Planned stretch | `Hatch` (TickrDesign) | `highlight` stripes running down to the right, 6 pt (Mac) or 4 pt (iPhone) wide with gaps as wide, at 18% (Mac) or 25% (iPhone); `moving:` drifts them right at 28.3 pt/s (the design's 34 px per 1.2 s, Core Animation), an ornament only while the bot runs with live, fresh status (`OrnamentGate`) |
| Pulse dot | `PulseDot` | `Size.dot`; while `pulsing`, one ring of `pulseSeconds` each time its `event` changes (a new status read, a fill). Still without an event: nothing on screen moves except on real events |
| Headline pill | `HeadlineBanner` (`Tokens.Headline`) | See "One meaning, one look": the pill and, beside it, the countdown and the gate badge (mockup v108) |

## Scrolling

No scroll indicators anywhere, on the Mac or the phone.
Every scroll hides its own indicators with TickrDesign's `withoutScrollIndicators()`
(`scrollIndicators(.never)`, which also beats the Mac's "Always show scroll bars" and the bars a
connected mouse brings): `scrollEdgeHints()` and `scrollEdgeFades()` apply it to the vertical
scroll views, forms and lists, and each sideways scroll view and `Table` applies it itself. A
scrolling chart does not: on the Mac chart with every study it kept the chart screen from
appearing in the UI tests (#711). Each scene's root applies it too, but that alone did not reach the Mac screens' scroll
views (bars on Overview and Trades, 2026-11-19). The `scrollbars` rule of `check_swift_rules.py`
rejects indicators set by hand and any of these scrolls without its modifier.

Every vertical scroll view, form and list has `scrollEdgeHints()`: content passing under a bar
dissolves in the system's soft scroll edge, as in the system's own apps. Only a bar gets it: the
navigation bar on top, the tab bar at the bottom, where the content runs on to the screen's edge. An
edge without a bar (the bottom of a sheet, of a pushed screen, of a screen beside the sidebar) shows
the content plainly up to the edge, and the first and the last row at rest stand clear of the bars.
Nothing else says that there is more: no arrow, and no strip, which took 44 pt from every screen. No
mask over a scroll view and no state that follows the scroll: both cost frames.
`scrollEdgeFades()` is the same for a `Form` or `List`.
The same rule rejects a file with fewer `scrollEdgeHints` calls than vertical scroll views, or
fewer `scrollEdgeFades` calls than forms and lists.

## Sheets

A sheet is as tall as its content (the bot actions opened at half height,
and scrolled): its root applies TickrDesign's `sheetFitsContent()`.
The sheet's scroll view (with `scrollEdgeHints()` or `scrollEdgeFades()`) reports how far its
content runs past its visible height, and the sheet takes its own height plus that as its one
detent. Only content taller than the screen stops at full height and scrolls, with the edge hints.
A title, close button or search above the rows is the scroll view's `sheetHead`, a bar the rows
dissolve under, never a view stacked above the scroll view, which cuts them off on a straight line.
It stands on the sheet's surface, which fades out just above the first row: the
system draws no scroll edge in a sheet opened from inside a scroll view.
A popover's page with one button under it is a `FootedPage`: lower than both, the page scrolls under
the button, a bar with the same ground (`sheetFoot`). A sheet with such a button is a `CardSheet` with
`footed(shows:button:)`; the sheet counts the bar in its height.
A list in such a sheet lays its rows out with `FittedRows`, never a bare `LazyVStack`: a lazy stack
guesses the height of rows it has not made, and the sheet stood short of its last row.
Its background is the surface through `presentationSurface()`, never a `presentationBackground` of
the app's own (`sheets` rule). A sheet that holds cards of its own (Settings on the iPad and the
unfolded Duo) takes the screens' ground instead, through `presentationGround()`, at one size on
every page.
On the Mac a sheet already takes its content's size. The `sheets` rule of `check_swift_rules.py`
rejects a `presentationDetents` of an app's own.

## Loading (`Tokens.Loading`, mockup v102)

Loading uses a skeleton or a spinner, never a radar: the radar is only the empty "no positions"
state's ornament (Mac Overview). Mac and iOS are identical, except the spinner's size. The `loaders`
rule of `check_swift_rules.py` rejects anything else in the apps: `ProgressView`, `TickrLoader`
(removed), `.redacted(reason: .placeholder)`, a `…Shimmer…`, `…Spinner…` or `…Loader…` type of
an app's own, and a radar outside the empty-positions state.

**Nothing moves when data arrives** (after jerky loaders on the iPhone Chart).
A skeleton sits in the same place of the screen's layout as the content it stands for and has
its size: the same cards, rows, row heights and pane heights, never a separate layout of its own
that the content then replaces. Where a value or a line of text loads inside a laid-out view,
the view stands for itself: `.skeleton(_:_:)` lays it out with a sample value (`SkeletonSample`)
and draws a skeleton block in its place, so labels stay real and only the values stand in as blocks. The
swap is instant: no cross-fade, no `rise`, no slide. `LoadingSlot` holds one place (skeleton,
then content); `.loadsInPlace(_:)` marks a screen, card or `Form` whose content replaces a
skeleton, so its `rise`s show at once once the skeleton has been on screen. A re-read keeps the
content on screen and never goes back to the skeleton; controls around the loading content
(toolbars, pickers) stay in place and live.

| Piece | Component | Rule |
|---|---|---|
| Where it loads | `LoadingSlot`, `.skeleton(_:_:)`, `.loadsInPlace(_:)` | See the rule above: the skeleton in the content's place and size, the swap instant, a re-read never back to skeleton |
| Content loading | `Skeleton` + `SkeletonBlock`, `SkeletonGridLine`, and the shapes `SkeletonLines`, `SkeletonRows`, `SkeletonTiles`, `SkeletonCandles`, `SkeletonPane`, `SkeletonTimeAxis` | The shape of the real layout, in its own frame and column grid; nothing real is shown until the data is ready. Blocks: `separatorStrong` mixed 60% into `surfaceSunken`, radius 5; a text line 9 high (radius 4), a value 16, a pill 20 (radius 6). Grid lines `separator` at 45%. Loader E, "assembly" (replacing the breath of mockup v121): the blocks stand still; a skeleton that names what loads (or `runs: true`) has a `RunningBar` 8 pt above it, in the card's padding, as an overlay that takes no room: a 2 pt track in `accent` at 10% whose ends fade out over 10%, and an `accent` segment 32% of its width crossing it once every 2 s, eased `cubic-bezier(.45, 0, .55, 1)`. The run is a function of the wall clock (`RunningBar.offset(at:)`), so every bar runs together and one built again goes on. Reduce Motion or an inactive app: the segment stands still in the middle. A sweeping shimmer over the blocks stays forbidden: the `breath` rule of `check_swift_rules.py` rejects one anywhere in the apps or TickrDesign. One VoiceOver element, "Loading…" (or the Chart's caption) |
| Chart loading (both apps) | `LoadingChart` of each app | The axis grid, a faint candle silhouette that builds (loader E: `SkeletonCandles(builds: true)`; in a 5.6 s cycle the candles rise in left to right from 35% height and clear, each over 8% of the cycle with starts spread over 42%, hold to 78%, fade out together by 93%; on the wall clock; Reduce Motion: every candle still; no running bar on the chart), the price and time axes and every enabled study pane, in the chart's own card and pane heights; the header's price, change and OHLC (Mac) or the bar's symbol, price, change and day's high, low and volume (iOS) as `.skeleton` of themselves in their places; the toolbar (Mac) and the controls under the chart (iOS) stay live; "Loading ABCD · 1 min bars" in the plot's top left (Mac) or on the readout's line (iOS) |
| Symbols loading | each app's `SymbolsSkeleton` | Mac: 18 skeleton rows in the rows' column grid and a detail card as tall as a symbol's own; iOS: 9 two-line rows. The day's line comes with a read of its own: `DayLinePlace` keeps its height while it loads and where there is none |
| Command in flight | `.inFlight(_:)` on a `.command` or `.action` button | `Spinner` in the glyph's place (Mac 16 pt / 2 pt stroke, iOS 20 pt / 2.5 pt; track `textTertiary` at 22%, a quarter arc in `textTertiary`, one turn in 0.9 s, linear; Reduce Motion: still, pulsing), the label becomes the in-progress words ("Closing ABCD position", `OperatorCommand.inFlightTitle`, `InFlightText`); the button is not dimmed, a second click does nothing, VoiceOver reads the words |
| Pull to refresh (iOS) | `.pullRefreshRing()` over `.refreshable`, `RefreshRing` | Mockup p-refresh v220: the screens keep the system bar and the system's refresh behaviour, with its spinner hidden; the command spinner's ring, 28 pt / 2.5 pt, stands centred in the gap under the bar, its arc filling with the pull (full at the pull that starts the refresh), then turning until the data arrives (Reduce Motion: pulsing). Chart has none: it hides the system bar so the day bar sits under the status bar, follows the day live, and keeps vertical drags for the chart |
| Known length | `ProgressLine` | 2 pt, radius 2, track `info` at 18%, fill `info`, its width easing to a new value in 0.3 s (at once under Reduce Motion); the caller writes the caption ("Replay · 12 of 30 days · 40%"). Not wired yet: the Lab replay API reports no share done |

## Controls (`Controls.swift`)

Screens show states, figures and actions as these controls, not as bare text or system-styled
buttons. Prefer a symbol, a gauge or a coloured shape to a word whenever the meaning is clear;
the word then goes into the control's `hint` (tooltip) and its accessibility label, so VoiceOver
still reads it. Every control takes a `Tone`.

| Control | Use | Look |
|---|---|---|
| `Tone` | The meaning of a control | `neutral`, `accent`, `profit`, `loss`, `warning`, `info`, `highlight`, `series` (the ATR pink: a stop-out's tag): each maps to a role's fill and text colour; `Tone.result(_:)` for money |
| `.buttonStyle(.action(.primary))` | The one main action of a view | `ButtonFace`, solid `accentFill`, `onAccent` words, centred, with the glass's rim; `.success` the same in `profit` for the moment it worked |
| `.action(.secondary)` | The second choice | `ButtonFace`, clear glass, `textPrimary` words; a symbol stands on a grey tile; `role: .destructive` draws it destructive |
| `.action(.ghost)` | Quiet link-like actions ("Open chart" + `Chevron`) | `accentText`, accent wash on hover or press |
| `.action(.destructive)` | Destructive actions outside the bot's commands | `ButtonFace`, clear glass with a red tile: give it a `Label` |
| sizes | `.compact` (inline, `Buttons.smallHeight`), `.medium` (a panel's main action), `.regular`, `.large` (phone sheets) | `Typography.buttonCompact` / `Buttons.title`; `Buttons.height` tall (`wideHeight` in a regular width on iOS): 50 / 44 / Mac 36 pt, small 34 / Mac 28 |
| `.buttonStyle(.icon(tone))` | One-symbol actions | `Size.iconButton` circle (`iconButtonCompact`), tone wash and border; needs a `hint` |
| `.buttonStyle(.glyph)` | A button whose label is its own face (`HeaderIcon`, a bare glyph in a row, a calendar's arrows); never the system's borderless look | No chrome or colour of its own; pressed ×`pressScale` and dimmed to `Opacity.medium`; a label that fades while disabled takes `dimmedWhenDisabled()` |
| `.buttonStyle(.washPress(color))` | A tile that opens its details (the iOS live flow's stages) | Its colour at `Opacity.wash` behind it while held, ×`pressScale` (none under Reduce Motion) |
| `.buttonStyle(.titleBar(square:))` (Mac) | The title bar's sidebar, ‹ › and Today | `chipFill`, `separatorStrong` hairline, label `textTertiary`; 32 × 28 pt, radius 7; a titled one as tall with `Space.s` sides |
| `TodayButton` | The way back to today, wherever a day can be changed | Mac: a titled `.titleBar`; iOS: `.action(.ghost, size: .compact)` |
| `ActionCard`, `.buttonStyle(.command(tier))` | The bot's commands (both apps): `.secondary(tone)` pause, resume, cancel orders; `.destructive` close a position, Close all, stop the bot; `.primary` start the bot. A held one is an `ActionCard` | `ButtonFace`: clear glass with light on its rim and a soft shadow; at its leading edge a tile in the tone (`Tone.tileSwatch`; `info`, blue, for a command that only shows more) with the symbol or a `DesignGlyph` (`glyph:`), white (dark on amber); the title in `textPrimary`, wrapping, never cut. A second line inside the button says how it stands: "Hold", "Keep holding", what it waits for (a spinner on the tile), why the last press was not carried out (amber, "!"), why it is off (`commandOff`, grey tile); done is a check on a green tile. A hold fills the button from the leading edge (`holdFill`). The button is as tall as its tallest state, so nothing below it moves. What the command does stands under the button in `Buttons.line` in every state; for `Hold.missedSeconds` after a press that did not count, the line says why instead, in `warningText` (`CommandLine`), and it always keeps the room of those words. `size: .small` hugs its title in a card's header, its detail after the title; an `ActionCard` with `compact:` is the held one (Close all in the Positions header): "Keep holding" takes the title's place, a cause stands under the header (`CommandNoteLine`), and the window's notice says why a press did not count (`HoldRefusalNotice`). A trailing "…" in a title means it asks first |
| `CommandColumns(columns:)` | A row of commands | Equal columns, as many as fit each title on one line, down to one per row; one height per row |
| `ChipFace` / `.buttonStyle(.chip(selected:))` / `.chipFace(selected:)` | Every chip: one of a few choices side by side (position tabs, the Chart's symbols and intervals, zoom, LIVE), a `Menu`'s label (Lab version and day pickers), a symbol's screeners (`small`) | The boards' `.u-chip`: `chipTitle` in `textSecondary` on `surfaceSunken`, `separatorStrong` hairline, `Radius.chip` (6 pt), `Space.xs` × `Space.s` padding; selected: `textPrimary`, outlined in its tone with an `Opacity.wash` wash; `small`: `chipSmallTitle`, `Space.xxs` × 6 pt; on iOS at least 32 pt tall, answering taps over `Size.touchTarget` |
| `FullChartBar`, `FullChartSide` | The chart on the whole screen (an iPhone turned to landscape, or the round button on the chart) | One line on top: ×, the symbol over its price (opens the day's symbols), High / Low, Open / Prev close, Volume / Spread, the live mark; figures that do not fit leave whole, the opening pair first. The chart is fitted to the height (`FullChartFit`: study panes take at most 40 %). The side column (bid and ask, the position, the bot's trades of the day) folds with the handle on its edge; the choice is remembered, and on a folded Duo it starts closed |
| `SegmentSwitch` | The one segmented switch of both apps (the iOS Activity panes, the Chart range and type, the Lab replay span, Watching closely sort, the Mac theme); never `Picker(.segmented)` (rule `controls`) | The boards' `.u-seg`: segments on a `surface` track with a `separator` hairline, 12 pt corners, 3 pt padding, `Space.xs` gaps; titles `segment` in `textTertiary`, wrapping rather than cut, an optional 12 pt `DesignGlyph` before; chosen: `textPrimary` on a 9 pt `surfaceSunken` tile with a `separatorStrong` line under it; at least 32 pt (iOS) / 28 pt (Mac) tall; `fit:` sizes segments to their titles; on iOS each segment answers taps over 44 pt. `init(options:shown:)` shows a choice made elsewhere (the trading mode in Settings: paper \| live): nothing to tap but a locked option when `onLocked:` says why it is locked; an option with `locked:` carries `lock.fill` and a dashed `separatorStrong` edge in `textQuaternary` |
| `SelectionRowStyle` (`.selectionRow(chosen:radius:)`) | A row or part of a card that answers a press as a whole (the Mac's Settings list, the account and the gear at the sidebar's foot) | The selection's tint under the pointer and while pressed; a chosen row keeps it with a hairline |
| `.boxedField()` | A small text field of a fixed width in a row of controls, on the screens the iPad shares with the Mac (the Lab's symbol, the search in the Symbols header). A search across the whole width over its list (the iPhone's Symbols, a sheet of choices) is the `chipFill` capsule instead | iPad: `surface` fill, `separatorStrong` hairline, `Radius.small`, `Space.s` padding; a tap anywhere in the box, or within a touch target of it, starts typing. Mac: the system's rounded-border field |
| `DesignSwitchStyle` (`.designSwitch(tint:)`) | The one on/off switch of both apps (the notification settings grid, the Mac demo day and preferences) | The boards' `.sw`: a capsule track in `tint` when on, `separatorStrong` when off, with a `surface` knob 2 pt in from the edge. iPhone and iPad: the native switch's 51 × 31 pt, a touch target of at least 44 × 44 pt, and switch rows at least 44 pt tall with no gap between them, a label keeping 4 pt above and below it and a group heading 12 pt below the row before (Apple HIG). Mac: 34 × 20 pt, close to AppKit's switch, with 8 pt between rows (`Tokens.Switch`) |
| `TradingDaysPopover` (Mac, iPad) | The toolbar day's list of recorded days (mockup v202, page p-days, boards MacDayPicker, IPadDayPicker); never a system `Menu` | A 340 pt popover under the day: TRADING DAYS / DAY RESULT labels; weekdays only (`WireDate.isWeekend`), newest first, the newest tagged LAST; a row = check (shown day, `infoText`), the day in `symbol`, "N trades · W W · L L" in `caption` `textTertiary`, the result right in `figure`, `Palette.result`; the shown day on an `info` wash; `Lists.dayPickerRows` rows, then `CardFooterLink` "Show all trading days N" to Trades &amp; days. Mac: ↑ ↓ move, Return shows |
| `.toggleStyle(.chip)` | An on/off choice among chips (the Chart's studies, trade marks, both apps) | The chip above, title uppercase; on: the selected chip; off: the plain chip |
| `StateGlyph` | A state without a word (paused, stream fresh, gate closed; a stop's protection through `StopGlyph`) | SF Symbol on a `Size.glyph` tile in the tone, `Opacity.glow` fill; `live` pulses the outline (`Motion.glyphPulseScale`) |
| `StatusPill` | A state that needs its word (bot running, a stop's state in a row) | Capsule, `PulseDot` (one pulse per `event` while live) or a `systemImage` in its place, `Typography.badge` uppercase |
| `IconMetric` | A figure named by a symbol (entry, stop, quantity, time) | Symbol in the tone, `Typography.chipValue` figure, sunken `Radius.medium` chip; the name is its hint. `compact`: a `Radius.small` chip that fits its figure (`captionMono`), in rows under a list item |
| `PartsText` | A short line of facts, one to four, joined by " · " (a position's size and most it can lose, an open trade's line) | One line where it fits, else two, else a line for each fact; a dot stands only between two facts of one line, so none hangs at a line's end |
| `ChipFlow` | A row of chips under a list item | Layout that wraps chips onto new lines (`Space.xs` apart) instead of clipping on a narrow phone or at large Dynamic Type |
| `SteadyFigure` / `FigureShapes` / `ReadoutShapes` | A figure that changes while the pointer or finger moves (the Chart's readout and legends, both apps) | The value drawn over room as wide as the widest shape of its column on the whole chart (digits written as one digit, `FigureShapes.of` takes each sign and power of ten's smallest and largest), so the row never reflows or jumps while scrubbing |
| `OneLineFit` | A row that should stay on one line (the Chart's readout, both apps) | One line, at least as tall as one line of its font whatever is drawn: its gaps tighten, then its text steps down to the compact font, where it does not fit across; given a `wrapped` layout, at the largest text sizes it splits over lines as its last step (the iPhone and iPad readouts) or where it does not fit across (the Mac's narrowest window). Never cut |
| `MetricChip` | A figure whose label must stay visible | Uppercase `label`, `chipValue` figure, unit in `captionMono`, tone rail on the leading edge |
| `DeltaTag` | A money change | Triangle up or down, signed figure, `Tone.result` wash |
| `MeterBar` | A share of a whole, a price between two levels (a gauge; never an operation's progress, which is `ProgressLine`) | `Size.bar` capsule track, glowing gradient fill that grows on appear (`Motion.fill`), optional `MeterMark` figures under it |
| `MiniRing` | A share in a small space | `Size.miniRing`, `Stroke.gauge` track and fill, figure inside |
| `.grows(with:step:)` | A bar showing a value (refusal counts, risk room limits) | Grows in from its leading edge on appear (`Motion.fill`, `stagger` apart), then moves to its new length only when its value changes |
| `.drawsIn(on:)` | A line or chart (sparklines, Trades' R curve, the Lab's day curves) | Draws in from the left on appear and once per change of its data (`Motion.draw`) |
| `CountingText` | A figure (Trades' performance figures, Risk's balances) | Counts up from zero on appear and on to each new value (`Motion.fill`). Inside a layout that picks a size (`RingFigure`, `SizedToFit`): `CountingFigure` around it. At its value at once on a page that a fold or a resized window carried over from the other layout (`figuresStand`) |
| `.arrivalFlash` / `.onArrival` | A row the bot just added (journal line, not-taken signal) | One `Opacity.flash` tint fading out (`Motion.flash`); none for the first rows shown or a whole new list |
| `ValueRow` | "◷ label … value" rows | Symbol in a `Size.rowSymbol` column, `callout` label in `textTertiary`, `bodyMono` value |
| `SectionHeader` | A section's heading with a count and an accessory | Glowing tone tick (`labelSize` tall), uppercase `label`, count capsule |
| `InfoCaption` | Where a value comes from, why something is off | `caption` with a leading symbol |
| `WarningBanner` | A standing state that changes where commands go (the demo day), on every command surface | Symbol and `callout` semibold title in the tone, `caption` detail in `textSecondary`; the tone's fill at `Opacity.wash`, `Stroke.thin` border at `Opacity.border`, `Radius.medium`, `Space.m` padding |
| `UnavailableState` | A view with nothing to show because its read was refused or failed (the chart's "Bars Unavailable" in both apps) | `ContentUnavailableView` with the warning symbol (`Symbols.failure`), the title, and the cause alone in the person's language (`ErrorText.cause`: never the API's status, error code or words); the plain message when there is no cause; the calm waiting caption while the link is down |
| `ConnectionCapsule`, `ConnectionPresenter` | The link to the bot is not fine (TickrKit `ConnectionMessage`), said the same everywhere (board ConnState): reconnecting, slow server (an answer over 5 s), not answering (over a minute; reads slow to one per 30 s), offline, asked to wait, signed out. The screens are never dimmed: their numbers carry "as of HH:MM · not live" | iPhone: a capsule under the header in the state's tone (pulsing dot, the state's word, a countdown ring with its seconds, a chevron). iPad: the same capsule in the navigation bar; Mac: "Reconnecting · as of 12:23" in the title bar's status line. A tap opens the Connection sheet (iPhone) or popover: a hero with the state in plain words, the chain device → server → bot → broker with a badge per node, "Your trades are safe" only when the last answer had every position protected (or none open), one filled Try now with its whole cycle (spinner "Trying…", at most 10 s, then green "Connected" and the sheet closes after 1 s, or a pink "Still no answer" line that shakes once), tries since the last answer, and the raw failure only behind "Show technical details" |
| `CardStaleStrip`, `staleDimmed` | A data card whose own read failed while the link to the bot is up (TickrKit `CardStale`, board CardStale): the funnel, the fast movers, Watching closely. Today and Positions come with /status, whose failure is the link's (`ConnectionCapsule`). While the link is down no card shows a strip or dims | One amber strip at the card's bottom (radius 14, warning wash and border): a "!" badge, "Couldn't update the funnel" over "Showing 13:02 · next try in 15 s" (without data "Couldn't load …" over "No data yet today · …"), and a filled Retry (34 pt) that spins, then shakes the strip once when nothing answered. The card's content dims to 45% only over old data. A tap elsewhere on the strip opens "Funnel not updated" (sheet on the iPhone, popover on the iPad and the Mac): the plain reason, tiles Showing and Next try, Try again with Try now's cycle, and the raw failure behind "Show technical details" |
| `.hint(_:)` | The apps' tooltip | Mac: a `Radius.medium` bubble on `surface` above the view (below it when there is no room) after `Motion.hintDelay` of hover, at most `Size.hintMaxWidth` wide, kept inside the window. It is drawn by `.hintHost()`, which every Mac window and panel root carries; a hint outside a host does not show. Phone: long press shows it in a context menu, which cancels the tap of the button it explains |

## Brand: app icon and launch screen

The product name people see is **Tickr** (bundle display name and the String Catalogs); code,
targets and the repository keep their code name. The mark is "the letter-level": a lowercase t on a 24-unit grid (3-unit strokes, edges on 1.5-unit
steps, concentric hook arcs of radii 3 and 6, both ends cut at 45 degrees) whose crossbar has
broken off into a teal price level (`brandLine`); the stem and hook (`brandLetter`) are the price
path that meets the level and turns up. It sits on a dark tile (`brandTileTop` to
`brandTileBottom`, `brandTileEdge`), the same in light and dark. The wordmark is "t" (the mark)
plus "ickr" in Manrope 700 and ".bot" in a muted grey.

- `apps/scripts/make_brand_assets.py` writes every brand file from one description, with colours
  from `Palette.swift`: the Icon Composer icon `AppIcon.icon` of each app (the tile as its fill,
  then letter and level layers; the system adds Liquid Glass and the tinted rendering) and the iOS launch screen in `apps/ios/Tickr/Assets.xcassets`
  (`LaunchBackground` = `background`, `LaunchMark`). Change the script and run it; never edit the
  generated files. `tests/test_brand_assets.py` fails when they differ.
- In the apps the same tile, letter and level are `BrandMark` (TickrDesign): on appear the letter
  fades in and the level slides into place; while the bot's data is current (macOS Overview
  header, iOS Home bar) the level then breathes (full to `Opacity.muted` and back every
  `BrandMark.breathSeconds`; ornament), still otherwise and with Reduce Motion. `.muted` draws the
  level in `brandMuted`. `BrandGlyph` is letter and level alone in one colour, with a wider gap
  at menu-bar size.
- The wordmark (`Wordmark`, TickrDesign; mockup v189, page p-logo option B, and v191, page
  p-machead option C) is the app's name in headers, the sign-in and the openings: the mark's "t"
  and level (`BrandLetter` in `textPrimary`, level in `brandLine`, `brandMuted` when muted)
  cropped to `Wordmark.crop`, then "ickr" (Manrope 700, `textPrimary`) and ".bot" (Manrope 500,
  `wordmarkDomain`, as the site) in bundled subsets (`TickrWordmark-Bold/Medium.ttf`, OFL) at `wordmarkTextShare` of its
  height: it reads "tickr.bot"; the Home Screen and Dock name is "Tickr.bot".
  `rest` (0…1) shows that much of "ickr.bot", for the openings. Heights: `wordmark` (Mac Overview header, iPhone Home bar and
  sign-in), `wordmarkSmall`, `wordmarkLaunch` (openings, Mac and iPad sign-in). No "Operator"
  word anywhere: the header is the wordmark and the Paper/Live badge.
- iOS opening (`LaunchHandoff`): the app starts exactly as the launch screen (the "t" of the
  wordmark, `LaunchMark`), "ickr.bot" slides out (`wordmarkReveal`), then the wordmark flies into
  Home's bar while the background fades (`launchFly`). Reduce Motion: a cross-fade
  (`launchFadeSeconds`).
- macOS opening (`BrandOpening`, macOS has no launch screen): the first window of a launch opens
  on the background with the wordmark's "t" (`wordmarkLaunch`) in its centre, fading in
  (`openingDrawSeconds`, once the window is on screen and key or active); "ickr" slides out
  (`wordmarkReveal`), then the wordmark flies into Overview's header wordmark, or the sign-in's
  (`openingFly`), while the background fades and the screen shows through, its cards rising one
  after another (`risesHeld` holds them until the flight starts). The header's own wordmark stays
  hidden until the flying one lands on it, so two are never seen. Once per launch
  (`AppModel.openingPlayed`), not on reopening the window. Reduce Motion: the same cross-fade.
- The mark stands for the app only: launch, opening, headers, icons and the menu bar. Empty
  screens never show it: `EmptyState` is the system's `ContentUnavailableView`
  with a quiet SF Symbol (`nothingSymbol`, or `unavailableSymbol` when the list could not be
  read), and loading uses the shared loaders (skeleton, spinner, 2 pt bar). Errors keep a warning
  SF Symbol, so they never look like a calm empty state.
- macOS has no launch screen (Apple HIG). The menu bar extra shows `BrandGlyph` as a template
  image (`BrandGlyph.menuBarSide`) while all is calm and the severity's SF Symbol on attention or alarm, so
  the bot's state stays visible; notifications and the About panel use the app icon.

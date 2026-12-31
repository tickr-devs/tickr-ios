import SwiftUI
import TickrDesign
import TickrKit

// The Overview's parts read from GET /flow, GET /watching and GET /movers: the screeners' chips
// above the pipeline, the symbols the strategy is watching closely, and the fast movers.

/// Values of the pipeline stages that combine the live status with the day's flow.
enum FlowStages {
  /// A stage's value: its count, else `words` from the live status, once the bot has answered for
  /// the day's flow. While it is `awaited`, a lost link included, a stage without a count shows a
  /// dash: the words can take two lines and the count that replaces them takes one, which moved
  /// the cards below.
  static func value(count: String?, words: String?, awaited: Bool) -> String? {
    count ?? (awaited ? nil : words)
  }

  /// Why a stage has no value: its own `cause`, else that the day's flow is still `awaited`; nil
  /// when the bot does not report it.
  static func note(_ cause: String?, awaited: Bool) -> String? {
    cause ?? (awaited ? String(localized: L10n.Common.loading) : nil)
  }

  /// The reconcile stage: its value, or nil with why (a missing value never reads as fine).
  struct Reconcile: Equatable {
    let value: String?
    let note: String?
    /// What the check says, and with it the stage's colour.
    let check: BrokerCheck

    /// The broker and the bot's records agree; false on a fence or a mismatch, nil when unknown.
    var agrees: Bool? { check.agrees }
    var tone: Tone? { check.tone }
  }

  /// Live fences come first (they come from the status, newer than any reconciliation), then the
  /// latest reconciliation's mismatch or match; without one, unknown with the bot's cause.
  /// A match is amber once the last comparison no longer holds (`current` false).
  static func reconcile(
    liveFences: [Fence]?, calm: Bool = false, latest: FlowReconcileV1?, current: Bool
  ) -> Reconcile {
    let fences = liveFences?.blocks ?? []
    let check = BrokerCheck(fencesOn: !fences.isEmpty, calm: calm, agreement: latest?.agreement, current: current)
    if !fences.isEmpty {
      return Reconcile(value: String(localized: L10n.Common.fences(fences.count)), note: nil, check: check)
    }
    switch latest?.agreement {
    case .mismatch: return Reconcile(value: String(localized: L10n.Screener.mismatch), note: nil, check: check)
    case .match: return Reconcile(value: String(localized: L10n.Flow.match), note: nil, check: check)
    case nil: return Reconcile(value: nil, note: latest?.agreementCauseText, check: check)
    }
  }

  /// A recorded day's reconcile stage, from its clean-day verdict (the bot keeps only the latest
  /// reconciliation, so the day's flow has none): a mismatch the journal recorded, else a match
  /// when the day had reconciliation passes; unknown, with the cause, while the verdict is.
  static func reconcile(recorded clean: CleanDay) -> Reconcile {
    if clean.causes.contains(where: { $0.kind == .reconcileMismatch }) {
      return Reconcile(value: String(localized: L10n.Screener.mismatch), note: nil, check: .fails)
    }
    guard clean.verdict != .unknown, clean.reconcileRows > 0 else {
      return Reconcile(value: nil, note: ApiText.prose(clean.causeCodes, text: clean.cause), check: .unknown)
    }
    return Reconcile(value: String(localized: L10n.Flow.match), note: nil, check: .agrees)
  }
}

/// The symbols the screeners returned today, scrolling across the top of the live flow as in the
/// design: each a chip with the symbol over its screener (grey) and change (coloured by sign); one
/// the universe left out is greyed and says it was skipped, with the cause on hover. Every other
/// chip opens the Chart on its symbol, and the row stands still under the pointer. Still on a
/// recorded day or with Reduce Motion (then it scrolls by hand).
struct FlowChips: View {
  @Environment(AppModel.self) private var model
  @AppStorage(ChartView.Keys.symbol) private var chartSymbol = ""
  let chips: [FlowChipV1]
  let moving: Bool

  var body: some View {
    ChipsMarquee(
      items: chips, moving: moving, leastChipWidth: Tokens.Size.flowChip, hint: { L10n.Common.openOnChart($0.symbol) },
      help: { FlowChip.help($0) },
      // A symbol the universe left out has no chart to open.
      opens: { $0.excludedCause == nil },
      open: { chip in
        chartSymbol = chip.symbol
        model.section = .chart
      },
      chip: { FlowChip(chip: $0) })
  }
}

/// Stands in for the chips until the bot answers for the day's flow: the same row of the same boxes
/// (`ChipsMarquee`, `flowChipBox`), laid out with sample words, so it is as tall as they are.
struct FlowChipsOutline: View {
  /// Chips drawn: more than the widest card shows.
  static let count = 24

  var body: some View {
    ChipsMarquee(
      items: Array(0..<Self.count), moving: false, leastChipWidth: Tokens.Size.flowChip, hint: { _ in L10n.Common.loading },
      help: { _ in String() }, opens: { _ in false }, open: { _ in }, chip: { _ in chip })
      .allowsHitTesting(false)
  }

  private var chip: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      SymbolText(SkeletonSample.symbol).font(Tokens.Typography.chip)
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.xs) {
        Text(ScreenerSource.gainers.chipTitle)
        Text(verbatim: Percent.signed(points: SkeletonSample.change, fractionDigits: FlowChip.changeDigits))
      }
      .font(Tokens.Typography.annotation)
    }
    .skeleton(true)
    .flowChipBox()
  }
}

private extension View {
  /// The sunken, outlined box of a chip, the same around its text and around its skeleton.
  func flowChipBox() -> some View {
    padding(.horizontal, Tokens.Space.m)
      .padding(.vertical, Tokens.Space.s)
      .frame(minWidth: Tokens.Size.flowChip, alignment: .leading)
      .background(Palette.surfaceSunken, in: RoundedRectangle(cornerRadius: Tokens.Radius.medium))
      .overlay {
        RoundedRectangle(cornerRadius: Tokens.Radius.medium)
          .strokeBorder(Palette.separator, lineWidth: Tokens.Stroke.thin)
      }
  }
}

private struct FlowChip: View {
  let chip: FlowChipV1

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      SymbolText(chip.symbol)
        .font(Tokens.Typography.chip)
        .foregroundStyle(Palette.textPrimary)
      line
    }
    .flowChipBox()
    .accessibilityElement(children: .combine)
  }

  /// The chip's hover help: why it was skipped and why its change is missing, if so.
  static func help(_ chip: FlowChipV1) -> String {
    [chip.excludedCauseText, chip.changeCauseText].compactMap { $0 }.joined(separator: Format.lineSeparator)
  }

  /// The screener in grey, then its change coloured by sign ("gainers +21.3%" with the change
  /// green, "gainers −2.4%" with it pink), so a gainer that turned down never reads green; a
  /// symbol the universe left out says "skipped", greyed and struck through.
  @ViewBuilder private var line: some View {
    if chip.excludedCause != nil {
      Text(L10n.Flow.chipSkipped)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
        .strikethrough(color: Palette.textQuaternary)
    } else {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.xs) {
        Group {
          if let source = chip.sources.first { Text(source.chipTitle) } else { Text(verbatim: Format.missing) }
        }
        .foregroundStyle(Palette.textTertiary)
        // Without a change (its cause is on hover), the screener alone: never a bare "—%".
        if let change = chip.changePct {
          // Coloured by the value as written: a change that rounds to "0.0%" stays neutral.
          Text(verbatim: Percent.signed(points: change.value, fractionDigits: FlowChip.changeDigits))
            .foregroundStyle(Tone.result(change.value, fractionDigits: FlowChip.changeDigits).text)
        }
      }
      .font(Tokens.Typography.annotation)
    }
  }

  /// Decimals of the change, as the design writes it ("+6.4%").
  static let changeDigits = 1
}

extension ScreenerSource {
  /// The screener as a chip names it, in the person's language.
  var chipTitle: LocalizedStringResource {
    switch self {
    case .gainers: L10n.Flow.chipGainers
    case .losers: L10n.Flow.chipLosers
    case .topActives: L10n.Flow.chipActives
    }
  }
}

/// The symbols the strategy is closest to entering, with the check that decides each and how
/// close it is to passing: the closest few, the card as tall as they are (p-cardheights), and
/// "Show all N ›" opening the full list (`WatchingAllPanel`) over the Overview.
struct WatchingCard: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openWatchingAll) private var openWatchingAll
  /// The closest `WatchingList.shown` rows: across the full-width card on the two-column board
  /// (MainNarrow v110), one under another in the design's grid and on the one-column board.
  @Environment(\.overviewLayout) private var layout

  /// Accessibility id of the card, for the UI tests.
  static let id = "overview-watching"
  /// Space between two rows.
  static let rowSpacing = Tokens.Space.s

  var body: some View {
    Card(L10n.Watching.title) {
      // What each row shows on the right, as in the design.
      Text(L10n.Watching.columns)
        .font(Tokens.Typography.captionMono)
        .foregroundStyle(Palette.textQuaternary)
    } content: {
      Group {
        if let watching = model.watching {
          if watching.rows.isEmpty {
            Footnote(model.isLive ? L10n.Watching.none : L10n.Trades.notRecorded)
          } else {
            let ordered = WatchingList.sorted(watching.rows, by: .closest)
            // Every card as tall as its rows (p-cardheights): the closest few, then the footer.
            let rows = Array(ordered.prefix(WatchingList.shown))
            sizedRows(rows)
            footer(watching, shown: rows.count)
          }
        } else if model.watchingStale == nil {
          Skeleton(L10n.Common.loading) { SkeletonRows(Tokens.Loading.fewRows, badge: true) }
        }
      }
      .staleDimmed(model.watchingStale)
      CardStaleStrip(model.watchingStale, popover: true) { [model] in await model.retry(.model) }
    }
    // The rows take the skeleton's place without rising (design-system "Loading").
    .loadsInPlace(model.watching != nil || model.watchingError != nil)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(Self.id)
  }

  /// "Show all N · closest 3 of N ›": the card's footer link, last in the card, as on the
  /// Controls board; without more rows, only how many of all the watched symbols it shows.
  @ViewBuilder
  private func footer(_ watching: WatchingV1, shown: Int) -> some View {
    let closest = watching.total > shown ? L10n.Watching.closestOf(shown, watching.total) : nil
    if WatchingList.hasMore(watching.rows, shown: shown) {
      CardFooterLink(L10n.Watching.showAll, count: watching.rows.count, hint: closest) { openWatchingAll() }
    } else if let closest {
      Footnote(closest)
    }
  }

  /// The rows as tall as they are: across on the two-column board, where the card spans the width;
  /// one under another in a column of the design's grid or the one-column board.
  @ViewBuilder
  private func sizedRows(_ rows: [WatchingRowV1]) -> some View {
    let links = ForEach(Array(rows.enumerated()), id: \.element.symbol) { index, row in
      ChartLink(row.symbol) { WatchingRow(row: row) }
        .frame(maxWidth: .infinity)
        .rise(step: index)
    }
    if layout == .twoColumns || layout == .twoColumnsResultBelow {
      HStack(alignment: .top, spacing: Self.rowSpacing) { links }
    } else {
      VStack(spacing: Self.rowSpacing) { links }
    }
  }
}

/// One watched symbol as the design draws it: a sunken box with the symbol, its verdict tag and
/// the time on top, the deciding check and where it stands below (`WatchingCheck`), and a thin
/// bar of how far the measured value has come; without a measured distance, why instead of a bar.
struct WatchingRow: View {
  let row: WatchingRowV1
  @Environment(AppModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      HStack(spacing: Tokens.Space.s) {
        SymbolText(row.symbol)
          .font(Tokens.Typography.chip)
          .foregroundStyle(Palette.textPrimary)
        VerdictTag(verdict: row.verdict)
        Spacer(minLength: 0)
        // The symbol's live bid, as every other place shows it (the check below is the decision's
        // own measurement, once a minute).
        if let live = model.livePrice(row.symbol) {
          Text(verbatim: Money.price(live.bid))
            .font(Tokens.Typography.captionMono)
            .foregroundStyle(Palette.textPrimary)
            .contentTransition(.numericText())
            .plainTip(L10n.Position.bid)
        }
      }
      // When the strategy decided, on the row's first line.
      .plainTip(L10n.Watching.decidedAt(Format.marketMinute(row.at.date)))
      Group {
        let state = WatchingCheck.state(row, prices: .money)
        if let check = row.decisiveCheck, let title = WatchingCheck.title(row) {
          // The check's name, then where the measured value stands against what it needs: side
          // by side when both fit on one line, else the figures under the name (a figure taking
          // the line left the name one letter wide).
          let name = Text(verbatim: title)
            .font(Tokens.Typography.caption)
            .foregroundStyle(Palette.textTertiary)
          ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
              name.frame(maxWidth: .infinity, alignment: .leading)
              // Whole beside the name: offered half the row, it wrapped with room left over.
              figures(Text(verbatim: state)).fixedSize()
            }
            VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
              name
              figures(PartsText(verbatim: state))
            }
          }
          .plainTip(check.note)
        } else {
          // No failed check: what the record holds and lacks, in place of the check.
          PartsText(verbatim: state)
            .font(Tokens.Typography.captionMono)
            .foregroundStyle(Palette.textTertiary)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      if let share = WatchingCheck.progress(row) {
        closeness(share)
      } else if let cause = WatchingCheck.unmeasured(row) {
        Text(verbatim: cause)
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textQuaternary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .padding(.horizontal, Tokens.Space.s)
    .padding(.vertical, Tokens.Space.s)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Palette.surfaceSunken, in: RoundedRectangle(cornerRadius: Tokens.Radius.medium))
    .overlay {
      RoundedRectangle(cornerRadius: Tokens.Radius.medium).strokeBorder(Palette.separator, lineWidth: Tokens.Stroke.thin)
    }
  }

  /// Where the measured value stands, as the row's figures.
  private func figures(_ text: some View) -> some View {
    text
      .font(Tokens.Typography.captionMono)
      .foregroundStyle(Palette.textSecondary)
  }

  /// How far the measured value has come towards passing, as a thin bar in the verdict's colour;
  /// for a check against the trigger, from the invalidation (empty) to the trigger (full), which
  /// the tooltip names.
  private func closeness(_ share: Double) -> some View {
    GeometryReader { proxy in
      ZStack(alignment: .leading) {
        Capsule().fill(Palette.separator)
        Capsule().fill(row.verdict.color).frame(width: proxy.size.width * share)
      }
    }
    .frame(height: Tokens.Size.barThin)
    .animation(reduceMotion ? nil : Tokens.Motion.live, value: share)
    .plainTip(WatchingCheck.scale(row, prices: .money) ?? String(localized: L10n.Watching.closeness))
    .accessibilityLabel(Text(L10n.Watching.closeness))
    .accessibilityValue(Text(share, format: .percent))
  }
}

/// A watched symbol's verdict as the design draws it: small mono capitals in an outline of the
/// verdict's colour, no fill.
struct VerdictTag: View {
  let verdict: Verdict

  var body: some View {
    Badge(verdict.title, color: verdict.color)
  }
}

extension CheckV1 {
  /// "rule measured operator threshold" as the bot recorded them; a missing side is a dash.
  var comparisonText: String {
    "\(ApiText.rule(rule)) \(valueText)"
  }
}

/// The day's fast movers (GET /movers): as many newest rows as fill the card (symbol, its one main
/// reason and the time; the rule behind the title's info button), then "Show all N ›" opening the
/// Symbols screen on its Fast movers tab. A new mover rises in as it arrives, a real event of the
/// bot.
struct FastMoversCard: View {
  @Environment(AppModel.self) private var model

  /// Rows the card shows; the rest are on the Symbols screen.
  static let rowCap = 4
  /// Space between two rows.
  static let rowSpacing = Tokens.Space.xs
  /// Accessibility id of the card, for the UI tests.
  static let id = "overview-fast-movers"

  var body: some View {
    Card(L10n.FastMovers.title) {
      // The rule behind an info button (mockup Main): each row names its one main reason.
      if let rules = model.movers?.rules {
        MoverRuleButton(rule: SymbolsBoard.rules(rules))
      }
    } content: {
      Group {
        if let movers = model.movers {
          if movers.movers.isEmpty {
            Footnote(verbatim: movers.rulesCauseText ?? String(localized: L10n.FastMovers.none))
          } else {
            // As tall as its rows (p-cardheights): the newest few, then the footer.
            VStack(spacing: Self.rowSpacing) {
              ForEach(Array(movers.movers.prefix(Self.rowCap).enumerated()), id: \.element.symbol) { index, mover in
                ChartLink(mover.symbol) { FastMoverRow(mover: mover, rules: movers.rules) }
                  .rise(step: index)
              }
            }
            .animation(Tokens.Motion.standard, value: movers.movers.prefix(Self.rowCap).map(\.symbol))
            footer(movers)
          }
        } else if model.moversStale == nil {
          Skeleton(L10n.Common.loading) { SkeletonRows(Self.rowCap) }
        }
      }
      .staleDimmed(model.moversStale)
      CardStaleStrip(model.moversStale, popover: true) { [model] in await model.retry(.movers) }
    }
    .loadsInPlace(model.movers != nil || model.moversError != nil)
    .accessibilityElement(children: .contain)
    .accessibilityIdentifier(Self.id)
  }

  /// "Show all N ›" on the card's bottom edge: the Symbols screen on its Fast movers tab.
  private func footer(_ movers: MoversV1) -> some View {
    CardFooterLink(L10n.FastMovers.showAll, count: movers.movers.count) {
      withAnimation(Tokens.Motion.standard) { model.symbolsTab = .fastMovers }
    }
  }
}

/// One fast mover on the Overview (mockup Main): the symbol, its one main reason (the signal
/// furthest past its rule, `SymbolsBoard.mainReason`) and the bar's time. Texts wrap, never cut.
private struct FastMoverRow: View {
  let mover: FastMoverV1
  let rules: FastMoverRulesV1?

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
      SymbolText(mover.symbol)
        .font(Tokens.Typography.chip)
        .foregroundStyle(Palette.textPrimary)
      Text(verbatim: SymbolsBoard.mainReason(mover, rules: rules))
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 0)
      Text(verbatim: Format.marketTime(mover.at.date))
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
    }
    .padding(Tokens.Space.s)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Palette.surfaceSunken, in: RoundedRectangle(cornerRadius: Tokens.Radius.medium))
    .accessibilityElement(children: .combine)
  }
}

/// The fast movers' rule behind an info button: a click opens it in a popover.
private struct MoverRuleButton: View {
  let rule: String
  @State private var open = false

  var body: some View {
    Button { open = true } label: {
      Image(systemName: InfoCaption.infoSymbol)
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
        // On the card's trailing inset, as the footer's chevron; the target reaches inwards.
        .frame(minWidth: Tokens.Size.headerLink, minHeight: Tokens.Size.headerLink, alignment: .trailing)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .linkPointer()
    .tip(Text(L10n.FastMovers.ruleHint))
    .accessibilityLabel(Text(L10n.FastMovers.ruleHint))
    .popover(isPresented: $open, arrowEdge: .bottom) {
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        CardLabel(L10n.FastMovers.ruleHint)
        Text(verbatim: rule)
          .font(Tokens.Typography.callout)
          .foregroundStyle(Palette.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(Tokens.Space.l)
      .frame(idealWidth: Tokens.Size.popover, maxWidth: Tokens.Size.popover, alignment: .leading)
      .background(Palette.surface)
    }
  }
}

extension AppModel {
  /// The shown day's reconcile stage: live fences and the latest reconciliation today; a
  /// recorded day's clean-day verdict otherwise (its flow carries no reconciliation). A bot at rest
  /// compares nothing, so its last match keeps the stage's colour (`BotHearing.holdsLastCheck`).
  var shownReconcile: FlowStages.Reconcile {
    if !isLive, let clean = days.first(where: { $0.day == shownDay })?.clean {
      return FlowStages.reconcile(recorded: clean)
    }
    return FlowStages.reconcile(liveFences: isLive ? status?.fences : nil, calm: status?.fencesRaiseNoAlarm == true,
      latest: flow?.reconcile, current: hearing?.holdsLastCheck != false)
  }
}

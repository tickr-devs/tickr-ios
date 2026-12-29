import SwiftUI
import TickrDesign
import TickrKit

/// What happened on a day: the day's result curve, closed trades, signals not taken, and the
/// journal, of the day picked on Home: today live from the status, a recorded past day read-only
/// from the bot's history.
struct ActivityView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  enum Pane: String, CaseIterable, Identifiable {
    case trades, skipped, journal
    var id: String { rawValue }

    var title: LocalizedStringResource {
      switch self {
      case .trades: return L10n.Activity.trades
      case .skipped: return L10n.Activity.notTaken
      case .journal: return L10n.Activity.journal
      }
    }

    /// The panes `day` has something for: without its decisions the bot can not say what was not
    /// taken, and without its events there is no journal. Every pane of today (`day` nil).
    static func shown(of day: DaySummary?) -> [Pane] {
      allCases.filter { pane in
        switch pane {
        case .trades: return true
        case .skipped: return day?.has(.decisions) ?? true
        case .journal: return day?.has(.events) ?? true
        }
      }
    }
  }

  /// Order in which the blocks rise in (`rise(step:)`); list rows follow one step apart.
  enum Order: Int { case day = 1, picker, list }

  @Environment(AppModel.self) private var model
  @State private var activity = Container.shared.activityModel()
  /// The open positions' marks (last price, R), as on Positions.
  @State private var prices = Container.shared.positionsModel()
  /// The pane picked last; `section` is the one that shows.
  @State private var picked: Pane = .trades

  private var shownPanes: [Pane] { Pane.shown(of: activity.summary) }
  /// The picked pane, or Trades on a day that has nothing for it.
  private var section: Pane { shownPanes.contains(picked) ? picked : .trades }

  var body: some View {
    // The day is picked on Home only (board PHomeHeader); Activity shows the app's shown day.
    Screen(L10n.App.activity, tab: .activity) {
      if let selected = activity.selectedDay {
        pastDay(selected)
      } else if let resting = restingDay {
        // The status is of a closed day the bot ran on: the last session stands in its place.
        pastDay(resting, label: L10n.Activity.lastSession(DayText.day(resting.noonInNewYork)))
      } else if let status = model.status {
        // "Today" only when the status is of today's New York session; over a weekend or after a
        // day off it is the last session, and nothing about it is live.
        let isToday = activity.sessionDay(of: status) == activity.today
        let day = DayText.day(status.writtenAt.date)
        DayCard(label: String(localized: isToday ? L10n.Common.today(day) : L10n.Activity.lastSession(day)),
          live: isToday && model.response?.stale == false, figures: DayFigures(status, open: prices.openResults))
          .linkDownDimmed()
          .rise(step: Order.day.rawValue)
        panes(status: status)
      } else {
        NoStatusCard(title: L10n.App.activity) {
          VStack(alignment: .leading, spacing: Tokens.Space.l) {
            SkeletonTiles(Tokens.Loading.tiles)
            SkeletonRows(Tokens.Loading.manyRows, badge: true)
          }
        }
        .linkDownDimmed()
      }
    }
    // The figures dim while the link is down, the pane picker does not: it still switches panes.
    .dimsOwnContent()
    // Another pane or day replaces the one shown at once: a crossfade laid one pane's words over
    // the other's. The first status and a loaded day take their skeleton's place at once, without
    // fading or rising (design-system "Loading").
    .loadsInPlace(activity.selectedDay == nil ? model.firstReadDone : activity.day != nil)
    .jumps(on: section)
    .jumps(on: activity.selectedDay)
    // A tap on Home's ticker: today's pane that lists the event, its line marked.
    .onChange(of: model.journalFocus?.id, initial: true) { _, id in
      guard id != nil, let event = model.journalFocus else { return }
      picked = Board.isRefusal(event) ? .skipped : .journal
    }
    .task(id: model.connection.url) {
      guard let url = model.connection.url else { return }
      await activity.loadDays(url)
    }
    // The app's one shown day, picked on Home, shows here.
    .task(id: ShownDayKey(url: model.connection.url, day: model.selectedDay ?? restingDay)) {
      guard let url = model.connection.url else { return }
      await activity.follow(from: url, resting: restingDay)
    }
    .task(id: skippedKey) {
      guard let url = model.connection.url, let day = skippedKey.day else { return }
      // Today's refusals keep coming without a trade closing: read them again while today shows.
      repeat {
        async let skippedRead: Void = activity.loadSkipped(url, day: day)
        async let journalRead: Void = activity.loadJournal(url, day: day)
        _ = await (skippedRead, journalRead)
        guard activity.selectedDay == nil, day == activity.today else { return }
        try? await Task.sleep(for: .seconds(ChartModel.liveReloadSeconds))
      } while !Task.isCancelled
    }
    .task(id: PriceFollowKey(model)) {
      guard let url = model.connection.url, model.status?.positions.isEmpty == false else { return }
      await prices.follow(url)
    }
    .task(id: sessionKey) {
      guard let url = model.connection.url, let status = model.status else { return }
      await activity.loadSession(url, of: status)
    }
    .refreshable {
      await model.pull(AppModel.LiveOwner.status)
      await model.refresh()
      guard let url = model.connection.url else { return }
      await activity.loadDays(url)
      if let selected = activity.selectedDay ?? restingDay {
        await activity.show(selected, from: url, resting: activity.selectedDay == nil)
      }
      if let day = skippedKey.day {
        await activity.loadSkipped(url, day: day)
        await activity.loadJournal(url, day: day)
      }
    }
  }

  /// Changes when the status's session or its closed trades change, reloading the session's
  /// record (for each trade's MAE and MFE, which the status does not carry).
  private var sessionKey: SessionKey {
    SessionKey(url: model.connection.url, day: model.status.map(activity.sessionDay(of:)),
      trades: model.status?.tradesToday.count ?? 0)
  }

  private struct ShownDayKey: Hashable {
    let url: URL?
    let day: WireDate?
  }

  /// The day the Not taken pane lists (the chosen past day, else the status's session), with the
  /// address and the shown trade count, so a refusal recorded meanwhile is read on the next trade.
  private var skippedKey: SkippedKey {
    SkippedKey(url: model.connection.url,
      day: activity.selectedDay ?? restingDay ?? model.status.map(activity.sessionDay(of:)),
      trades: model.status?.tradesToday.count ?? 0)
  }

  private struct SkippedKey: Hashable {
    let url: URL?
    let day: WireDate?
    let trades: Int
  }

  private struct SessionKey: Hashable {
    let url: URL?
    let day: WireDate?
    let trades: Int
  }

  /// The last session shown in place of a closed day's status (`ActivityModel.lastSession(insteadOf:)`);
  /// nil while a day is picked or the status's own day is shown.
  private var restingDay: WireDate? {
    guard activity.selectedDay == nil, let status = model.status else { return nil }
    return activity.lastSession(insteadOf: status)
  }

  @ViewBuilder
  private func pastDay(_ selected: WireDate, label resource: LocalizedStringResource? = nil) -> some View {
    let label = String(localized: resource ?? L10n.Activity.pastDay(DayText.day(selected.noonInNewYork)))
    if let day = activity.day {
      DayCard(label: label, live: false, figures: DayFigures(day))
        .linkDownDimmed()
        .id(selected)
        .rise(step: Order.day.rawValue)
      panes(status: nil)
    } else {
      if let summary = activity.summary {
        DayCard(label: label, live: false, figures: DayFigures(summary))
          .linkDownDimmed()
          .id(selected)
          .rise(step: Order.day.rawValue)
      }
      switch activity.phase {
      case .failed(let cause):
        VStack(spacing: Tokens.Space.m) {
          UnavailableState(L10n.Activity.dayUnavailable(DayText.day(selected)),
            message: L10n.Activity.dayUnavailableDetail, cause: cause)
          Button {
            guard let url = model.connection.url else { return }
            Task { await activity.show(selected, from: url, resting: activity.selectedDay == nil) }
          } label: {
            Text(L10n.Activity.retry)
          }
          .buttonStyle(.action(.secondary, size: .compact))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.dayUnavailable)
        .rise()
      default:
        Skeleton(L10n.Activity.loadingDay) {
          VStack(alignment: .leading, spacing: Tokens.Space.l) {
            SkeletonTiles(Tokens.Loading.tiles)
            SkeletonRows(Tokens.Loading.manyRows, badge: true)
          }
        }
      }
    }
  }

  /// The pane picker and the chosen pane: today's when `status` is given, else the past day's.
  @ViewBuilder
  private func panes(status: StatusV1?) -> some View {
    if shownPanes.count > 1 {
      paneControl
        .rise(step: Order.picker.rawValue)
    }
    Group {
      switch section {
      case .trades:
        if let status {
          TradesList(activity: activity, url: model.connection.url, positions: status.positions,
            marks: prices.marks.filter { model.isCurrent($0.value) },
            trades: status.tradesToday.map { TradeLine($0, recorded: activity.session?.trades ?? []) },
            // "Yet today" only on today; the last session is named by its date.
            empty: (statusIsToday(status) ? L10n.Activity.noTrades
              : L10n.Activity.noTradesOn(DayText.day(status.writtenAt.date)), L10n.Activity.noTradesBody))
        } else {
          TradesList(activity: activity, url: model.connection.url, positions: [],
            trades: activity.day?.trades.map(TradeLine.init) ?? [],
            empty: (L10n.Activity.noTradesOn(DayText.day(activity.selectedDay ?? restingDay ?? activity.today)),
              L10n.Activity.noTradesThatDayBody))
        }
      case .skipped:
        NotTaken(groups: activity.skipped, failure: activity.skippedFailure, resting: restingDay)
      case .journal:
        if let read = activity.journalDay == skippedKey.day ? activity.journal : nil {
          let lines = Board.withResults(read, Board.sales(today: status?.tradesToday, recorded: activity.day?.trades))
          Journal(events: lines, focus: focus(in: lines), reveal: reveal)
        } else if let status {
          let lines = Board.events(status)
          Journal(events: lines, focus: focus(in: lines), reveal: reveal)
        } else {
          ContentUnavailableView {
            Label { Text(L10n.Activity.pastJournalTitle) } icon: { Image(systemName: "list.bullet.rectangle") }
          } description: {
            Text(L10n.Activity.pastJournalBody)
          }
        }
      }
    }
    // The pane's figures dim while the link is down; the picker above keeps its look.
    .linkDownDimmed()
    .transition(.moving(from: .bottom, reduceMotion: reduceMotion))
    .id(section)
  }

  /// Whether `status` is of today's New York session.
  private func statusIsToday(_ status: StatusV1) -> Bool {
    activity.sessionDay(of: status) == activity.today
  }

  /// The line of today's journal a ticker tap asked for; none on a past day.
  private func focus(in lines: [Board.Event]) -> String? {
    guard activity.selectedDay == nil, let event = model.journalFocus else { return nil }
    return Board.focus(of: event, in: lines)
  }

  /// While the tap's line is still to be brought into view: met once by the line.
  private var reveal: (() -> Void)? {
    model.journalReveal ? { model.journalRevealed() } : nil
  }
}

extension ActivityView {
  /// The pane control as on the design: three segments on a card, the chosen one raised; when
  /// they do not fit side by side (large text) they wrap onto rows, each title whole.
  fileprivate var paneControl: some View {
    SegmentSwitch(options: shownPanes.map { ($0, Text($0.title)) },
      selection: Binding(get: { section }, set: { picked = $0 }), identifier: AccessibilityID.activitySection)
      .accessibilityElement(children: .contain)
      .accessibilityLabel(Text(L10n.Activity.show))
  }
}

/// What a day card shows: the net result, the counts and the running total of closed trades.
struct DayFigures: Equatable {
  /// The day's trades counted for the chips under the result; `open` only for today.
  struct Tally: Hashable {
    let closed: Int
    let wins: Int
    let losses: Int
    var open: Int?
  }

  /// The day's result; nil while an open position has no current price yet (`Board.todayResult`):
  /// "—", never the closed trades alone.
  let result: Decimal?
  let counts: LocalizedStringResource
  let tally: Tally
  let curve: [Double]

  init(result: Decimal?, counts: LocalizedStringResource, tally: Tally, curve: [Double]) {
    self.result = result
    self.counts = counts
    self.tally = tally
    self.curve = curve
  }

  /// Today, live from the status, with the open positions' results by symbol at their current
  /// price (`Board.todayResult`).
  init(_ status: StatusV1, open: [String: Decimal]) {
    let stats = Board.dayStats(status)
    result = Board.todayResult(status, open: open)
    counts = L10n.Activity.counts(stats.trades, stats.wins, stats.losses, status.positions.count)
    tally = Tally(closed: stats.trades, wins: stats.wins, losses: stats.losses, open: status.positions.count)
    curve = Self.curve(status.tradesToday.map { ($0.closedAt.date, $0.resultGrossUsd.value) })
  }

  /// A recorded day with its trades.
  init(_ day: DayV1) {
    let results = day.trades.map(\.resultUsd.value)
    result = day.resultUsd.value
    counts = L10n.Activity.pastCounts(results.count, results.filter { $0 > 0 }.count, results.filter { $0 < 0 }.count)
    tally = Tally(closed: results.count, wins: results.filter { $0 > 0 }.count, losses: results.filter { $0 < 0 }.count)
    curve = Self.curve(day.trades.map { ($0.closedAt.date, $0.resultUsd.value) })
  }

  /// A recorded day from the calendar's summary, while its trades load.
  init(_ summary: DaySummary) {
    result = summary.resultUsd.value
    counts = L10n.Activity.pastCounts(summary.trades, summary.wins, summary.losses)
    tally = Tally(closed: summary.trades, wins: summary.wins, losses: summary.losses)
    curve = Self.curve([])
  }

  /// Running total of closed trades in the order they closed, starting at zero.
  static func curve(_ closes: [(Date, Decimal)]) -> [Double] {
    var total = Decimal(0)
    var points: [Double] = [0]
    for (_, result) in closes.sorted(by: { $0.0 < $1.0 }) {
      total += result
      points.append(NSDecimalNumber(decimal: total).doubleValue)
    }
    return points
  }

  static func == (a: DayFigures, b: DayFigures) -> Bool {
    a.result == b.result && a.curve == b.curve && a.tally == b.tally
  }
}

/// A day's result with its counts and its curve, at the top of Activity and over a past day.
struct DayCard: View {
  /// Height of the day's result curve, in points.
  static let curveHeight: CGFloat = 50
  /// Symbols of the day's chips: closed trades, wins, losses, open positions.
  static let closedSymbol = "checkmark"
  static let winsSymbol = "arrow.up"
  static let lossesSymbol = "arrow.down"
  static let openSymbol = "circle"

  let label: String
  let live: Bool
  let figures: DayFigures

  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    // One layout that moves the curve, never a choice of whole arrangements: a view made anew for
    // another arrangement would count the result up from zero again and lose the dot's pulse.
    DayCardLayout(stacked: typeSize.isAccessibilitySize) {
      result
      // A day without closed trades has no curve; one point would draw as a lone ring.
      if figures.curve.count > 1 {
        // The day's result colour, as its figure (IOSActivity: green, red, muted at zero).
        DrawnSparkline(values: figures.curve, color: figures.result.map(Palette.result) ?? Palette.textQuaternary)
          .frame(height: Self.curveHeight)
      }
    }
    // Stacked, the figures would leave the card narrower than the page.
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, Tokens.Space.l)
    .padding(.vertical, Tokens.Space.m)
    .tickrCard()
  }

  /// The day, its result and its counts. The day and the counts wrap, so they ask for no width of their
  /// own: the result alone decides whether the curve fits beside it.
  private var result: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      HStack(spacing: Tokens.Space.s) {
        // One pulse per real change of the day's tally (a trade closed, a position opened).
        if live { PulseDot(Palette.profit, size: Tokens.Size.dotSmall, event: figures.tally) }
        Text(verbatim: label)
      }
      .frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
      .font(Tokens.Typography.annotation)
      .foregroundStyle(Palette.textTertiary)
      // Counts up from zero as the card appears, redrawn in place at each step: a rolling
      // digit transition over the count's long spring left the digits between this line and
      // the chips for most of a second.
      Group {
        if let result = figures.result {
          CountingFigure(NSDecimalNumber(decimal: result).doubleValue, period: label, format: {
            Money.signedUSD(Decimal($0))
          }, content: { counted in
            // On one line at every text size, never "+" alone over the amount.
            WholeFigure(Money.signedUSD(result), font: Tokens.Typography.titleMonoBold) { counted }
          })
          .foregroundStyle(Palette.result(result))
        } else {
          Text(verbatim: Format.missing)
            .foregroundStyle(Palette.textQuaternary)
        }
      }
      .font(Tokens.Typography.titleMonoBold)
      // As on the design: the day's counts as chips; VoiceOver reads the sentence.
      ChipFlow {
        IconMetric(Self.closedSymbol, label: L10n.Activity.hintClosed, value: String(figures.tally.closed),
          compact: true)
        IconMetric(Self.winsSymbol, label: L10n.Activity.hintWins,
          value: String(localized: L10n.Activity.chipWins(figures.tally.wins)), tone: .profit,
          color: Tone.profit.text, compact: true)
        IconMetric(Self.lossesSymbol, label: L10n.Activity.hintLosses,
          value: String(localized: L10n.Activity.chipLosses(figures.tally.losses)), tone: .series,
          color: Tone.series.text, compact: true)
        if let open = figures.tally.open, open > 0 {
          IconMetric(Self.openSymbol, label: L10n.Activity.hintOpen,
            value: String(localized: L10n.Activity.chipOpen(open)), tone: .accent, color: Tone.accent.text,
            compact: true)
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(figures.counts))
      .frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
    }
  }
}

/// The day card's figures and its curve: the figures' line stays whole, so beside a long result the
/// curve gives way first, then goes under the figures, as at accessibility text sizes (`stacked`).
struct DayCardLayout: Layout {
  /// Width of the curve where the result leaves it room, in points.
  static let curveWidth: CGFloat = 120
  /// Width of the curve beside a result too long for its whole width, in points.
  static let curveNarrow: CGFloat = 60
  /// Between the figures and the curve, in points.
  static let gap = Tokens.Space.m

  /// The curve stands under the figures whatever the room.
  let stacked: Bool

  /// The width of the curve beside figures `figures` points wide in `room` points; nil when it goes
  /// under them.
  static func curve(beside figures: CGFloat, room: CGFloat) -> CGFloat? {
    [curveWidth, curveNarrow].first { figures + gap + $0 <= room }
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let frames = frames(width: proposal.width, subviews: subviews)
    return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for (subview, frame) in zip(subviews, frames(width: bounds.width, subviews: subviews)) {
      subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
        proposal: ProposedViewSize(frame.size))
    }
  }

  /// The figures' frame, then the curve's when there is one, from the top leading corner.
  private func frames(width: CGFloat?, subviews: Subviews) -> [CGRect] {
    guard let figures = subviews.first else { return [] }
    let least = figures.sizeThatFits(.unspecified).width
    let whole = subviews.count > 1 && !stacked ? least + Self.gap + Self.curveWidth : least
    let room = width.map { $0.isFinite ? $0 : whole } ?? whole
    func size(_ subview: LayoutSubview, _ width: CGFloat) -> CGSize {
      CGSize(width: width, height: subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height)
    }
    guard let line = subviews.dropFirst().first else { return [CGRect(origin: .zero, size: size(figures, room))] }
    guard !stacked, let curve = Self.curve(beside: least, room: room) else {
      let top = size(figures, room)
      return [CGRect(origin: .zero, size: top),
        CGRect(origin: CGPoint(x: 0, y: top.height + Self.gap), size: size(line, min(Self.curveWidth, room)))]
    }
    let sizes = [size(figures, room - Self.gap - curve), size(line, curve)]
    let height = sizes.map(\.height).max() ?? 0
    return zip(sizes, [0, room - curve]).map { size, x in
      CGRect(origin: CGPoint(x: x, y: (height - size.height) / 2), size: size)
    }
  }
}

#if DEBUG
extension DayFigures {
  /// A sample past day for previews: three closed trades, two wins and a loss, net +42.50 USD.
  static let sampleTally = Tally(closed: 3, wins: 2, losses: 1)
  static let sampleCurve: [Double] = [0, 12, -4, 42.5]
  static let sample = DayFigures(result: 42.5, counts: L10n.Activity.pastCounts(3, 2, 1), tally: sampleTally,
    curve: sampleCurve)
}

#Preview {
  DayCard(label: String(localized: L10n.Activity.pastDay(DayText.day(.now))), live: false, figures: .sample)
    .padding()
    .background(TickrBackground())
}
#endif

/// A closed trade as a row shows it, from today's status or from a recorded day.
struct TradeLine: Identifiable {
  let symbol: String
  let openedAt: Date
  let closedAt: Date
  let exitReason: String
  let quantity: String
  let entryPrice: String
  let exitPrice: String
  let result: Decimal
  /// Result in R; nil when the planned loss is zero.
  let resultR: Decimal?
  /// Seconds from the entry fill to the broker confirming the stop, when recorded.
  let stopAfter: Decimal?
  /// Worst and best open result in USD, a lower bound (only prices proven while the shares were
  /// held), when the bars were captured.
  let mae: Decimal?
  let mfe: Decimal?
  /// Prices at set minutes after the exit, when the bot computed them.
  let pricesAfter: [PriceAfterV1]
  /// The bot code version (short git commit) of the run that opened the trade, when recorded.
  let codeVersion: String?

  /// A trade of today's status. MAE and MFE come from the session's record when it holds the same
  /// trade (symbol, opening and closing time); the status does not carry them.
  init(_ trade: Trade, recorded: [DayTrade]) {
    symbol = trade.symbol
    openedAt = trade.openedAt.date
    closedAt = trade.closedAt.date
    exitReason = trade.exitReason
    quantity = trade.quantity.grouped
    entryPrice = Money.price(trade.entryPrice.value)
    exitPrice = Money.price(trade.exitPrice.value)
    result = trade.resultUsd.value
    let planned = trade.plannedLossUsd.value
    resultR = planned == 0 ? nil : trade.resultUsd.value / planned
    stopAfter = trade.stopConfirmedAfterSeconds?.value
    let same = recorded.first {
      $0.symbol == trade.symbol && $0.openedAt == trade.openedAt && $0.closedAt == trade.closedAt
    }
    mae = same?.maeUsd?.value
    mfe = same?.mfeUsd?.value
    pricesAfter = same?.pricesAfter ?? []
    codeVersion = trade.codeVersion.map(CodeVersion.short)
  }

  init(_ trade: DayTrade) {
    symbol = trade.symbol
    openedAt = trade.openedAt.date
    closedAt = trade.closedAt.date
    exitReason = trade.exitReason
    quantity = trade.quantity.grouped
    entryPrice = Money.price(trade.entryPrice.value)
    exitPrice = Money.price(trade.exitPrice.value)
    result = trade.resultUsd.value
    resultR = trade.resultR
    stopAfter = trade.stopConfirmedAfterSeconds?.value
    mae = trade.maeUsd?.value
    mfe = trade.mfeUsd?.value
    pricesAfter = trade.pricesAfter
    codeVersion = trade.codeVersion.map(CodeVersion.short)
  }

  /// One trade per symbol and opening time.
  var id: String { symbol + Format.separator + openedAt.formatted(.iso8601) }
  /// The trade as `OpenPlaces` names it.
  var key: OpenPlaces.TradeKey { OpenPlaces.TradeKey(symbol: symbol, openedAt: openedAt) }
  /// The New York day the trade opened, which the what-if replays.
  var day: WireDate { WireDate(newYorkDateOf: openedAt) }
}

private struct TradesList: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dynamicTypeSize) private var typeSize
  let activity: ActivityModel
  let url: URL?
  let positions: [Position]
  /// Current marks of the open positions, by symbol.
  var marks: [String: PositionMarks] = [:]
  let trades: [TradeLine]
  /// Title and text shown when there is nothing to list.
  let empty: (title: LocalizedStringResource, body: LocalizedStringResource)

  @State private var places = Container.shared.openPlaces()

  var body: some View {
    let sorted = trades.sorted { $0.closedAt > $1.closedAt }
    VStack(spacing: Tokens.Space.s) {
      ForEach(positions, id: \.symbol) { position in
        // As on the board, the open position leads to its Position screen.
        Button {
          model.selectedSymbol = position.symbol
          model.selectedTab = .positions
        } label: {
          openRow(position)
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text(L10n.Activity.positionOpenHint))
        .rise(step: ActivityView.Order.list.rawValue)
      }
      ForEach(Array(sorted.enumerated()), id: \.offset) { index, trade in
        // As the design (v134): one line per closed trade; a tap opens its sheet with the rest.
        Button {
          places.trade = trade.key
        } label: {
          closedRow(trade)
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text(L10n.Activity.tradeOpenHint))
        .rise(step: ActivityView.Order.list.rawValue + index)
      }
      if trades.isEmpty && positions.isEmpty {
        ContentUnavailableView {
          Label { Text(empty.title) } icon: { Image(systemName: EmptyState.nothingSymbol) }
        } description: {
          Text(empty.body)
        }
      }
    }
    .sheet(item: opened) { trade in
      TradeSheet(trade: trade, activity: activity, url: url)
    }
  }

  /// The closed trade whose sheet is open. Leaving the iPhone screens takes the sheet away without
  /// closing the trade: the Mac screens then have it selected (`OpenPlaces`).
  private var opened: Binding<TradeLine?> {
    Binding(get: { places.trade.flatMap { key in trades.first { $0.key == key } } },
      set: { if places.isShown(.phone) { places.trade = $0?.key } })
  }

  /// An open position: symbol, fill time, the OPEN tag and R while current; under it the shares at
  /// the entry price, the price now, and the stop with its state (`openLine`), plus how many
  /// times the entry was sent when it was not once.
  private func openRow(_ position: Position) -> some View {
    let mark = marks[position.symbol]
    let result = mark.flatMap { mark in
      mark.resultR.map { resultText(Risk.text($0), tone: Tone.result(mark.unrealized)) }
    }
    return HStack(spacing: Tokens.Space.s) {
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          ChipFlow {
            headerText(position.symbol)
            timeText(Format.time((position.entry.filledAt ?? position.openedAt).date))
            Badge(L10n.Activity.openTag, tone: Tone.openPosition)
            if typeSize.stacksRows { result }
          }
          .frame(maxWidth: .infinity, alignment: .leading)
          if !typeSize.stacksRows { result?.fixedSize() }
        }
        Text(Self.openLine(position, in: model.status, current: model.isFresh, mark: mark))
          .font(Tokens.Typography.captionMono)
          .fixedSize(horizontal: false, vertical: true)
      }
      Chevron()
    }
    .padding(Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    // An open position's card is washed in `info`, as on the design.
    .background {
      RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
        .fill(Palette.info.opacity(Tokens.Opacity.wash))
    }
    .tickrCard(radius: Tokens.Radius.card, tint: Palette.info)
    .accessibilityElement(children: .combine)
  }

  /// "10 @ 12.34 · now 12.53 · stop 11.90 · verified": the stop in its state's colour, amber with
  /// the time of its last check while the bot is silent (`current` false), a repeated entry send in pink.
  static func openLine(
    _ position: Position, in status: StatusV1?, current: Bool, mark: PositionMarks?
  ) -> AttributedString {
    let said = status?.stopSaid(position, current: current)
    let state = said?.state ?? position.stop.state
    var text = AttributedString(String(localized: L10n.Common.quantityAt(position.quantity.grouped,
      Money.price(position.entryPrice.value))))
    text.swiftUI.foregroundColor = Palette.textSecondary
    if let mark {
      let price = Money.price(mark.last)
      var now = AttributedString(Format.separator
        + String(localized: mark.isLive ? L10n.Activity.nowPrice(price) : L10n.Activity.lastPrice(price)))
      now.swiftUI.foregroundColor = Palette.textSecondary
      text += now
    }
    var stop = AttributedString(Format.separator + String(localized: L10n.Activity.stopDetail(
      position.stop.price.map { Money.price($0.value) } ?? Format.missing,
      said?.title ?? Board.stopStateTitle(state))))
    stop.swiftUI.foregroundColor = state.tone.text
    text += stop
    if let sends = position.entry.sends, sends != 1 {
      var sent = AttributedString(Format.separator + String(localized: L10n.Activity.sentTimes(sends)))
      sent.swiftUI.foregroundColor = Tone.loss.text
      text += sent
    }
    return text
  }

  /// A closed trade: symbol, open–close time and the exit reason's tag, then the result before the
  /// row's chevron, as on an open row, so the results of all rows stand in one column. At the
  /// largest text sizes the result flows after the tag, which then has the row's whole width.
  private func closedRow(_ trade: TradeLine) -> some View {
    let result = resultText(Money.signedUSD(trade.result), tone: Tone.result(trade.result))
    return HStack(spacing: Tokens.Space.s) {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        ChipFlow {
          headerText(trade.symbol)
          timeText(Format.time(trade.openedAt) + Format.timeRange + Format.time(trade.closedAt))
          // The reason's own tone (strategy exit teal, stopped out pink, other closes grey).
          Badge(verbatim: Board.exitReasonTitle(trade.exitReason).uppercased(), tone: Tone.exit(trade.exitReason))
          if typeSize.stacksRows { result }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        if !typeSize.stacksRows { result.fixedSize() }
      }
      Chevron()
    }
    .padding(Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .contentShape(Rectangle())
    .tickrCard(radius: Tokens.Radius.card)
    .accessibilityElement(children: .combine)
  }

  private func headerText(_ symbol: String) -> some View {
    SymbolText(symbol)
      .font(Tokens.Typography.calloutMono.bold())
  }

  private func timeText(_ time: String) -> some View {
    Text(verbatim: time)
      .font(Tokens.Typography.annotation)
      .foregroundStyle(Palette.textQuaternary)
  }

  private func resultText(_ result: String, tone: Tone) -> some View {
    Text(verbatim: result)
      .font(Tokens.Typography.calloutMono.bold())
      .foregroundStyle(tone.text)
  }
}

/// The active strategy's entries the bot did not take that day (GET /skipped): refused at
/// admission, with the single recorded cause, or made too late to act on. Above the cards, how
/// many and what they would have made together (the bot's what-if replays, `WhatIfSummary`).
/// Repeats on one symbol for one reason are one card, which opens in place for the what-if.
private struct NotTaken: View {
  @Environment(AppModel.self) private var model
  let groups: [SkippedGroup]?
  let failure: String?
  /// The last session listed in place of a closed day's status; nil for the status's or a picked day.
  let resting: WireDate?
  /// Rows a new read brought while the list was on screen: each flashes once.
  @State private var arrived: Set<String> = []
  /// Cards open on their what-if.
  @State private var opened: Set<String> = []

  var body: some View {
    // One view, so the rows remember that a skeleton stood there (`loadsInPlace`).
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      list
    }
    .loadsInPlace(groups != nil || failure != nil)
  }

  @ViewBuilder
  private var list: some View {
    if let groups {
      // A failed refresh after a good read: the rows stay, marked as the last read.
      if let failure {
        ReadFailureNote(L10n.Activity.notTakenStale, detail: failure)
      }
      if groups.isEmpty {
        ContentUnavailableView {
          Label { Text(L10n.Activity.notTakenTitle) } icon: { Image(systemName: "hand.raised") }
        } description: {
          Text(L10n.Activity.notTakenNone)
        }
      } else {
        NotTakenHeader(signals: groups.reduce(0) { $0 + $1.count }, setups: groups.count, summary: WhatIfSummary.make(groups))
          .rise(step: ActivityView.Order.list.rawValue)
        // A card of its own, as every row of the pane; none on a day without a refusal.
        let signals = groups.flatMap(\.signals)
        if signals.contains(where: { $0.admission == .refused }) {
          RefusedTally(signals) { model.showRefusals(resting: resting) }
            .padding(.horizontal, Tokens.Space.m)
            .tickrCard()
            .rise(step: ActivityView.Order.list.rawValue)
        }
      }
      VStack(spacing: Tokens.Space.s) {
        ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
          // A genuinely new refusal tints its row once (the board flashes the newest row).
          SkippedRow(group: group, arrived: arrived.contains(group.id), isOpen: Binding(
            get: { opened.contains(group.id) },
            set: { open in if open { opened.insert(group.id) } else { opened.remove(group.id) } }))
            .rise(step: ActivityView.Order.list.rawValue + index)
        }
      }
      .onArrival(of: groups.map(\.id)) { arrived = $0 }
    } else if let failure {
      ReadFailureNote(L10n.Activity.notTakenFailed, detail: failure, standsAlone: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    } else {
      Skeleton(L10n.Common.loading) { SkeletonRows(Tokens.Loading.rows, badge: true) }
    }
  }
}

/// "4 not taken" and, when any replay ran, "If taken: +$6.00": dollars only,
/// since R weighs each setup by its own stop and may differ in sign; each row says its R.
private struct NotTakenHeader: View {
  /// Every signal not taken, repeats too, as the blocked ones under it are counted.
  let signals: Int
  /// The rows below, one a setup, as the what-if replays them.
  let setups: Int
  let summary: WhatIfSummary?

  /// The summary, only when at least one setup was replayed: a sum of nothing is no result.
  private var replayed: WhatIfSummary? {
    guard let summary, summary.notReplayed < setups else { return nil }
    return summary
  }

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        countText
        Spacer(minLength: Tokens.Space.s)
        totalText
      }
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        countText
        totalText
      }
    }
    .padding(.horizontal, Tokens.Space.xs)
    .accessibilityElement(children: .combine)
  }

  private var countText: some View {
    Text(L10n.Activity.notTakenCount(signals))
      .font(Tokens.Typography.annotationBold)
      .foregroundStyle(Palette.textTertiary)
  }

  @ViewBuilder
  private var totalText: some View {
    if let replayed {
      // One line at ordinary text sizes; at the large ones each figure has a line of its own, whole.
      RowStack(alignment: .firstTextBaseline, spacing: Tokens.Space.xs) {
        Text(L10n.Activity.ifTaken)
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textTertiary)
        Text(verbatim: Money.unbroken(Money.signedUSD(replayed.resultUsd)))
          .font(Tokens.Typography.calloutMono.bold())
          .foregroundStyle(Palette.result(replayed.resultUsd))
      }
    }
  }
}

/// One card of the Not taken pane, three lines as on the board: the symbol, its time (with the
/// repeats) and the what-if result in R; the cause; whose rule it was and its value. It opens in
/// place for the what-if levels and result, the prices after and how the replay was made.
private struct SkippedRow: View {
  let group: SkippedGroup
  /// Whether the row just arrived with a new read: it tints once.
  var arrived = false
  @Binding var isOpen: Bool

  /// When the bot decided: "16:27" or, for repeats, "16:27–16:29 ×3"; repeats within one minute (or on one bar)
  /// read "16:27 ×3", never "16:27–16:27".
  private var when: String {
    let first = Format.time(group.first.decidedAt)
    guard group.count > 1 else { return first }
    let last = Format.time(group.latest.decidedAt)
    let span = last == first ? first : first + Format.timeRange + last
    return span + ChartFormat.space + String(localized: L10n.Activity.repeats(group.count))
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      Button {
        withAnimation(Tokens.Motion.quick) { isOpen.toggle() }
      } label: {
        summary
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(isOpen ? .isSelected : [])
      if isOpen {
        WhatIfDetails(group: group)
          .transition(.opacity)
      }
    }
    .tint(Palette.textTertiary)
    .padding(Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    // Inside the card, inset from its rounded edge.
    .arrivalFlash(arrived, color: Palette.info, outset: EdgeInsets(top: -Tokens.Space.xs,
      leading: -Tokens.Space.xs, bottom: -Tokens.Space.xs, trailing: -Tokens.Space.xs))
    .tickrCard()
    .sensoryFeedback(.selection, trigger: isOpen)
  }

  private var summary: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      // One line while it fits, else the symbol, time and result wrap as chips.
      ViewThatFits(in: .horizontal) {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          symbolText
          whenText
          Spacer(minLength: Tokens.Space.s)
          resultText
          ExpandChevron(open: isOpen)
        }
        ChipFlow {
          symbolText
          whenText
          resultText
          ExpandChevron(open: isOpen)
        }
      }
      if let cause = group.cause {
        CauseText(cause: cause)
      } else {
        // Not refused: decided on a minute the bot had put aside to protect a fill.
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          Text(L10n.Activity.tooLateTitle)
            .font(Tokens.Typography.callout)
            .foregroundStyle(Palette.textSecondary)
          Text(L10n.Activity.tooLateDetail)
            .font(Tokens.Typography.annotation)
            .foregroundStyle(Palette.textQuaternary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
    .multilineTextAlignment(.leading)
    .frame(maxWidth: .infinity, alignment: .leading)
    .contentShape(Rectangle())
  }

  private var symbolText: some View {
    SymbolText(group.latest.symbol)
      .font(Tokens.Typography.bodyMono.bold())
      .foregroundStyle(Palette.textPrimary)
  }

  private var whenText: some View {
    Text(verbatim: when)
      .font(Tokens.Typography.captionMono)
      .foregroundStyle(Palette.textTertiary)
      // It may wrap (between words) rather than lose the repeat count at its end.
      .fixedSize(horizontal: false, vertical: true)
  }

  /// The first signal's replay in R (what the header sums); a dash when it could not run.
  private var resultText: some View {
    let r = group.first.whatIf.resultR?.value
    return Text(verbatim: r.map(Risk.text) ?? Format.missing)
      .font(Tokens.Typography.calloutMono.bold())
      .foregroundStyle(r.map(Palette.result) ?? Palette.textQuaternary)
      .accessibilityLabel(Text(L10n.Activity.ifTakenResult(r.map(Risk.text) ?? Format.missing)))
  }
}

/// An open Not taken card: "What-if 5.14 · stop 5.03 → +$2.40 · hit the stop" (or why it could
/// not replay), the prices after the signal and how the replay was made. Figures are the bot's.
private struct WhatIfDetails: View {
  let group: SkippedGroup

  private var ending: LocalizedStringResource? {
    switch group.first.whatIf.exitReason {
    case .stop: L10n.Activity.replayStop
    case .strategyExit: L10n.Activity.replayStrategyExit
    case .flatten: L10n.Activity.replayFlatten
    case .endOfData: L10n.Activity.replayEndOfData
    case .other: WhatIfExit.otherTitle
    case nil: nil
    }
  }

  /// The levels, then the result in its colour (neutral at zero) and how the replay ended.
  private var line: AttributedString {
    let signal = group.first
    var text = AttributedString(localized: L10n.Activity.whatIfLevels(
      signal.entryPrice.map { Money.price($0.value) } ?? Format.missing,
      signal.stopPrice.map { Money.price($0.value) } ?? Format.missing))
    text.swiftUI.foregroundColor = Palette.textSecondary
    if let result = signal.whatIf.resultGrossUsd?.value {
      var shown = AttributedString(Format.arrow + Money.signedUSD(result))
      shown.swiftUI.foregroundColor = Palette.result(result)
      text += shown
      if let ending {
        var tail = AttributedString(Format.separator + String(localized: ending))
        tail.swiftUI.foregroundColor = Palette.textTertiary
        text += tail
      }
    } else if let cause = ApiText.prose(signal.whatIf.causeCodes, text: signal.whatIf.cause) {
      var tail = AttributedString(Format.separator + String(localized: L10n.Activity.noReplay(cause)))
      tail.swiftUI.foregroundColor = Palette.textQuaternary
      text += tail
    }
    return text
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      // One text, so it wraps as a whole at large Dynamic Type instead of clipping a row of parts.
      Text(line)
        .font(Tokens.Typography.captionMono)
        .fixedSize(horizontal: false, vertical: true)
      AfterLine(prices: group.first.pricesAfter)
      Text(group.count > 1 ? L10n.Activity.whatIfNoteRepeats : L10n.Activity.whatIfNote)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

/// Where the price went after a signal or an exit, per share: "after 1m +0.12 · 5m −0.30 ·
/// 15m —". Each change in its direction's colour; a minute with no captured bar shows a dash.
/// Nothing when the bot sent no prices.
struct AfterLine: View {
  let prices: [PriceAfterV1]

  private var line: AttributedString { Self.line(prices) }

  /// "after 1m +0.12 · 5m −0.30", each change coloured by its sign; a missing price reads "—".
  static func line(_ prices: [PriceAfterV1]) -> AttributedString {
    var text = AttributedString(String(localized: L10n.Activity.after))
    text.swiftUI.foregroundColor = Palette.textQuaternary
    for (index, point) in prices.enumerated() {
      let lead = (index == 0 ? ChartFormat.space : Format.separator)
        + String(localized: L10n.Activity.minutesAfter(point.minutes)) + ChartFormat.space
      var label = AttributedString(lead)
      label.swiftUI.foregroundColor = Palette.textQuaternary
      let change = point.changeUsd?.value
      var value = AttributedString(change.map { Money.priceChange($0, at: point.price?.value) } ?? Format.missing)
      value.swiftUI.foregroundColor = change.map(Palette.result) ?? Palette.textQuaternary
      text += label + value
    }
    return text
  }

  var body: some View {
    if !prices.isEmpty {
      // Small, as on the design; it wraps when the line is too narrow, never cut.
      Text(line)
        .font(Tokens.Typography.annotation)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}

/// A refusal in words: the rule's title, then whose rule it is and its value beside its limit.
/// A cause this app has no words for reads "Other reason", never the bot's code or its text.
private struct CauseText: View {
  let cause: RefusalCause

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      Text(cause.known.map(L10n.Cause.title) ?? L10n.Cause.other)
        .font(Tokens.Typography.callout.weight(.semibold))
        .foregroundStyle(Palette.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
      RefusedRuleLine(owner: cause.owner, value: cause.value)
    }
  }
}

private struct Journal: View {
  let events: [Board.Event]
  /// The line a tap on Home's ticker asked for, marked, and its request to be brought into view.
  var focus: String?
  var reveal: (() -> Void)?

  var body: some View {
    Group {
      if events.isEmpty {
        Text(L10n.Activity.nothingYet)
          .font(Tokens.Typography.subheadline)
          .foregroundStyle(Palette.textTertiary)
          .frame(maxWidth: .infinity, alignment: .leading)
      } else {
        JournalLines(events, focus: focus, reveal: reveal)
      }
    }
    .padding(.horizontal, Tokens.Space.m)
    .padding(.vertical, Tokens.Space.s)
    .tickrCard(radius: Tokens.Radius.card)
    .rise(step: ActivityView.Order.list.rawValue)
  }
}

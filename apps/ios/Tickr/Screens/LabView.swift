import SwiftUI
import TickrDesign
import TickrKit

/// Model lab, pushed on the Backtest (IOS2Lab board, mockup v155): the version that trades and its
/// day, the replay that compares two versions, and the day's entries the safety rules blocked. The
/// board's version chart, next version and profit by confidence need an API the bot does not have yet.
struct LabView: View {
  /// Symbol in front of a warning that the data is a failed or last read.
  static let warningSymbol = "exclamationmark.triangle.fill"

  /// Order in which the blocks rise in (`rise(step:)`).
  private enum Order: Int { case active = 1, replay, refusals }

  @Environment(AppModel.self) private var model
  @State private var lab = Container.shared.labModel()
  /// The open positions' marks, for today's result with them at their current price.
  @State private var prices = Container.shared.positionsModel()
  /// The recorded days, for what the bot has of the shown one.
  @State private var homeDay = Container.shared.homeDayModel()

  var body: some View {
    Screen(L10n.Lab.title, back: BacktestText.title) {
      if !model.isLive, lab.pastDay?.day != model.shownDay {
        // A recorded day whose record is not read yet, or could not be.
        if let failure = lab.pastDayFailure {
          ReadFailureNote(L10n.Lab.dayFailed, detail: failure, standsAlone: true)
        } else {
          Skeleton(L10n.Common.loading) {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
              SkeletonTiles(Tokens.Loading.tiles)
              SkeletonLines(Tokens.Loading.fewLines)
            }
          }
          .padding(Tokens.Space.l)
          .tickrCard()
        }
      } else if let status = model.status {
        ActiveCard(active: ActiveDay(status: status, past: model.isLive ? nil : lab.pastDay, open: prices.openResults))
          .rise(step: Order.active.rawValue)
        // The replay starts now and is about the last sessions, never the recorded day shown.
        if model.isLive {
          LabReplayCard(lab: lab, url: model.connection.url)
            .rise(step: Order.replay.rawValue)
        }
        // The refusals come from the day's decisions: no card for a day without them.
        if model.isLive || homeDay.shown?.has(.decisions) ?? true {
          RefusalsCard(counts: lab.refusals, failure: lab.refusalsFailure,
            day: model.isLive ? nil : model.shownDay)
            .rise(step: Order.refusals.rawValue)
        }
      } else {
        NoStatusCard(title: L10n.Lab.title) { SkeletonLines(Tokens.Loading.lines, leadingValue: true) }
      }
    }
    .repeatsAlarm()
    // The first status and a recorded day's cards take their skeleton's place without rising
    // (design-system "Loading").
    .loadsInPlace(model.firstReadDone
      && (model.isLive || lab.pastDay?.day == model.shownDay || lab.pastDayFailure != nil))
    .task(id: sessionKey) {
      await load()
      // Today's refusals keep coming: read them again while the Lab shows today.
      while model.isLive, let url = model.connection.url, let day = labDay, day == model.today {
        try? await Task.sleep(for: .seconds(ChartModel.liveReloadSeconds))
        guard !Task.isCancelled else { return }
        await lab.loadRefusals(url, day: day)
      }
    }
    .task(id: followKey) {
      guard let url = model.connection.url, model.status?.positions.isEmpty == false else { return }
      await prices.follow(url)
    }
    .refreshable {
      await model.pull(AppModel.LiveOwner.status)
      await model.refresh()
      await load()
    }
  }

  /// The address and the day the Lab shows (the status's session, or the app's recorded day); a
  /// change reads the day again.
  private var sessionKey: [String] {
    [model.connection.url?.absoluteString, labDay?.text].compactMap { $0 }
  }

  /// Changes when the address or the open positions change, restarting the marks' reads.
  private var followKey: FollowKey {
    FollowKey(url: model.connection.url, positions: model.status?.positions.map(\.symbol) ?? [])
  }

  private struct FollowKey: Hashable {
    let url: URL?
    /// The open positions' symbols: a position opening or closing restarts the reads, a status
    /// that only updates a position (its stop, its entry) does not, or a slow read never finished.
    let positions: [String]
  }

  /// The day the Lab shows: the app's recorded day, else the status's session.
  private var labDay: WireDate? {
    model.isLive ? model.status.map { WireDate(newYorkDateOf: $0.writtenAt.date) } : model.shownDay
  }

  /// Size of the active strategy's day curve, in points, as on the design.
  static let curveWidth: CGFloat = 70
  static let curveHeight: CGFloat = 20

  /// "Today · 3 closed, 2 won, 1 lost · 1 open", or a recorded day's "Nov 14 · 3 closed, 2 won, 1 lost".
  static func daySummary(_ active: ActiveDay) -> LocalizedStringResource {
    let results = active.closes.map(\.result)
    if let day = active.recordedDay {
      return L10n.Lab.pastDaySummary(DayText.day(day.noonInNewYork), results.count, results.filter { $0 > 0 }.count,
        results.filter { $0 < 0 }.count)
    }
    return L10n.Lab.daySummary(results.count, results.filter { $0 > 0 }.count, results.filter { $0 < 0 }.count,
      active.open)
  }

  /// The day's realized result after each closed trade, from zero.
  static func curve(_ active: ActiveDay) -> [Double] {
    let sorted = active.closes.sorted { $0.at < $1.at }
    var total = Decimal.zero
    return [0] + sorted.map { close in
      total += close.result
      return NSDecimalNumber(decimal: total).doubleValue
    }
  }

  private func load() async {
    guard let url = model.connection.url, let day = labDay else { return }
    await lab.load(url, day: day, past: !model.isLive)
  }
}

/// The trading strategy's day as the Lab shows it: today's from the status, or a recorded day's
/// from its record (GET /days/<date>), never a mix of the two.
struct ActiveDay {
  /// The version that trades; on a recorded day every one that opened its trades, the latest last,
  /// none when that was not recorded (never today's in its place).
  let strategies: [StrategyId]
  /// Each closed trade: when it closed and its result.
  let closes: [(at: Date, result: Decimal)]
  /// The day's result: a recorded day's as the bot reports it; today's with the open positions at
  /// their current price (`Board.todayResult`), nil until every one has it ("—").
  let total: Decimal?
  /// Positions still open (none on a recorded day).
  let open: Int
  /// The recorded day shown; nil for the status's session.
  let recordedDay: WireDate?

  init(status: StatusV1, past: DayV1?, open results: [String: Decimal]) {
    if let past {
      strategies = past.strategies
      closes = past.trades.map { (at: $0.closedAt.date, result: $0.resultUsd.value) }
      total = past.resultUsd.value
      open = 0
      recordedDay = past.day
    } else {
      strategies = [status.strategy]
      closes = status.tradesToday.map { (at: $0.closedAt.date, result: $0.resultUsd.value) }
      total = Board.todayResult(status, open: results)
      open = status.positions.count
      recordedDay = nil
    }
  }
}

/// "Which version trades" (IOS2Lab): the active version's name with its version and the Active
/// badge, then its day's result big with the day's trades under it and the day's curve beside it,
/// on a card edged in the accent. At large text sizes the curve goes under the result. A recorded
/// day's is "Traded that day", without the badge: what was active then need not be now.
private struct ActiveCard: View {
  let active: ActiveDay

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      CardLabel(active.recordedDay == nil ? L10n.Lab.active : L10n.Lab.tradedThatDay)
      ForEach(active.strategies, id: \.self) { strategy in
        if active.recordedDay == nil {
          // The name, its version and the badge on one line while they fit whole; else the badge
          // over the name, which then has the card's whole width (never a hyphen inside a word).
          ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.xs) {
              name(strategy).fixedSize()
              Spacer(minLength: Tokens.Space.s)
              badge
            }
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
              badge
              name(strategy).fixedSize(horizontal: false, vertical: true)
            }
          }
        } else {
          name(strategy)
        }
      }
      RowStack(alignment: .bottom, spacing: Tokens.Space.s) {
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          let total = active.total.map(Money.signedUSD) ?? Format.missing
          // Whole, and never wider than the card: it would widen the page past the screen.
          WholeFigure(total, font: Tokens.Typography.metric) {
            Text(verbatim: total)
              .font(Tokens.Typography.metric)
              .foregroundStyle(active.total.map(Palette.result) ?? Palette.textQuaternary)
              .contentTransition(.numericText())
          }
          PartsText(LabView.daySummary(active))
            .font(Tokens.Typography.annotation)
            .foregroundStyle(Palette.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .layoutPriority(1)
        Spacer(minLength: 0)
        let curve = LabView.curve(active)
        if curve.count > 1 {
          DrawnSparkline(values: curve, color: active.total.map(Palette.result) ?? Palette.textQuaternary)
            .frame(width: LabView.curveWidth, height: LabView.curveHeight)
            .accessibilityHidden(true)
        }
      }
    }
    .padding(Tokens.Space.l)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tickrCard(tint: Palette.accent)
  }

  /// The strategy's name and its version, side by side on their baseline.
  private func name(_ strategy: StrategyId) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.xs) {
      Text(verbatim: StrategyName.title(strategy.name))
        .font(Tokens.Typography.title3MonoBold)
        .foregroundStyle(Palette.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .layoutPriority(1)
      Text(verbatim: L10n.Lab.versionTag(StrategyName.version(strategy.name, strategy.version)))
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
        .fixedSize()
    }
  }

  /// The version's role, as every version's role on both apps: a `Badge`.
  private var badge: some View {
    Badge(L10n.Lab.activeBadge, tone: .accent).fixedSize()
  }
}

/// A card title's "i" (the boards' `.info`): a tap shows or hides what the card counts under the
/// title, in place; never a hover. Its touch target is `Size.touchTarget`.
struct InfoToggle: View {
  @Binding var shown: Bool
  /// What VoiceOver calls it ("What this counts").
  let label: LocalizedStringResource

  var body: some View {
    Button {
      withAnimation(Tokens.Motion.quick) { shown.toggle() }
    } label: {
      Image(systemName: InfoCaption.infoSymbol)
        .font(Tokens.Typography.callout)
        .foregroundStyle(shown ? Palette.infoText : Palette.textTertiary)
        // Laid out at the glyph's size beside a card title; the tap area reaches a touch target.
        .touchReach()
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(label))
    .accessibilityAddTraits(shown ? .isSelected : [])
  }
}

/// "Blocked by safety rules" (IOS2Lab): how many times that day the platform's limits refused an
/// entry the active version wanted, big, then one bar per cause, the most frequent first: the
/// first `shownCauses`, then "Show all N ›". Under a cause, whose rule it is and its value; a tap
/// opens the symbols it refused. The "i" says what it counts. A tap on Activity's "22 blocked by
/// 5 rules" brings the card into view once its count is read.
private struct RefusalsCard: View {
  /// Names the card for the page's scroll.
  static let scrollID = "lab.refusals"

  @Environment(AppModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.pageScroll) private var pageScroll
  let counts: [RefusalCount]?
  let failure: String?
  /// The recorded day shown; nil for today.
  let day: WireDate?
  @State private var showsInfo = false

  /// Causes the card shows before "Show all" (the board's three).
  static let shownCauses = 3

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      CardHeaderLayout(beside: true, reach: Tokens.Space.m) {
        CardLabel(L10n.Lab.refusals)
        InfoToggle(shown: $showsInfo, label: L10n.Lab.refusalsAbout)
      }
      if showsInfo {
        InfoCaption(L10n.Lab.refusalsInfo)
          .transition(.opacity)
      }
      if let failure {
        ReadFailureNote(counts == nil ? L10n.Lab.refusalsFailed : L10n.Watching.stale, detail: failure,
          standsAlone: counts == nil)
      }
      if let counts {
        // The day's total, big, with its day ("today", or the recorded day).
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          Text(verbatim: String(counts.reduce(0) { $0 + $1.count }))
            .font(Tokens.Typography.metric)
            .foregroundStyle(Palette.textPrimary)
            .contentTransition(.numericText())
          Group {
            if let day {
              Text(verbatim: DayText.day(day.noonInNewYork))
            } else {
              Text(L10n.Lab.refusalsToday)
            }
          }
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textTertiary)
        }
        .accessibilityElement(children: .combine)
        if counts.isEmpty {
          InfoCaption(L10n.Lab.noRefusals)
        }
        let most = Double(counts.first?.count ?? 1)
        // The most frequent causes, then "Show all N ›".
        CappedList(counts, id: \.id, title: L10n.Lab.refusals, order: .mostFirst, limit: Self.shownCauses,
          spacing: Tokens.Space.m, fills: false) { _, count in
          RowExpander {
            RefusedSymbolsList(count.symbols)
          } label: {
            row(count, share: Double(count.count) / most)
          }
        }
      } else if failure == nil {
        Skeleton(L10n.Common.loading) { SkeletonRows(Tokens.Loading.rows) }
      }
    }
    .padding(Tokens.Space.l)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tickrCard()
    .id(Self.scrollID)
    .task(id: model.refusalsReveal && counts != nil) { await bringIntoView() }
  }

  /// One cause: its words and count, its bar, then whose rule it is and its value.
  private func row(_ count: RefusalCount, share: Double) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      HStack(spacing: Tokens.Space.s) {
        StateGlyph(count.cause?.known?.symbol ?? RefusalCode.unknownSymbol, tone: .warning,
          label: causeText(count), style: .compact)
        causeText(count)
          .font(Tokens.Typography.callout)
          .foregroundStyle(Palette.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
        Spacer()
        Text(verbatim: String(count.count))
          .font(Tokens.Typography.calloutMono.bold())
          .foregroundStyle(Palette.textPrimary)
          // One bump each time the bot refused that cause again.
          .bumps(on: count.count)
      }
      MeterBar(fraction: share, tone: .warning)
        .accessibilityHidden(true)
      RefusedRuleLine(owner: count.cause?.owner, value: count.value(today: day == nil))
    }
    .multilineTextAlignment(.leading)
    .accessibilityElement(children: .combine)
  }

  /// Brings the card to the top of the page once its count is laid out, and says so.
  private func bringIntoView() async {
    guard model.refusalsReveal, counts != nil, let pageScroll else { return }
    await Task.yield()
    withAnimation(reduceMotion ? nil : Tokens.Motion.standard) {
      pageScroll.scrollTo(Self.scrollID, anchor: .top)
    }
    model.refusalsRevealed()
  }

  /// The cause in words; one this app has none for reads "Other reason".
  private func causeText(_ count: RefusalCount) -> Text {
    guard let cause = count.cause else { return Text(L10n.Lab.noCause) }
    return Text(cause.known.map(L10n.Cause.title) ?? L10n.Cause.other)
  }
}

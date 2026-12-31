import SwiftUI
import TickrDesign
import TickrKit

/// Where the bot trades and what still stands before live trading: the environment's badge, paper |
/// live and the bot's checks, and turning live trading on and off once the bot can switch it
/// (`TradingModePanel`). Another environment (the demo day, a name set in config) raises no segment
/// and is named by its badge. A closed trading gate stops every entry, so its cause stands under them.
struct EnvironmentSection: View {
  let status: StatusV1
  /// The bot's checks before live trading; nil before they are read and from a bot without them.
  let readiness: ReadinessCard?
  /// Why the checks could not be read, if they could not.
  let error: String?
  /// Live trading's switch; nil from a bot that cannot switch it.
  let live: LiveControl?

  var body: some View {
    // Its screen's title already says "Trading mode".
    SettingsCard(L10n.Settings.environment) {
      TradingModeBadge(status.environment, card: live?.card)
    } content: {
      TradingModePanel(BotEnvironment(rawValue: status.environment), card: readiness, error: error, live: live)
        .padding(.vertical, Tokens.Space.xs)
      if !status.tradingGate.open {
        SettingsRow(L10n.Settings.gate, systemImage: Symbols.gateClosed, tone: EntryGate.closed.tone) {
          // The gate as a fact, the same badge as the Mac Overview's header (GATE CLOSED).
          Badge(L10n.Settings.gateClosed, tone: .warning)
        }
        InfoCaption(verbatim: ApiText.gate(status.tradingGate), tone: .warning)
      }
    }
  }
}

/// Today's trading day in New York time as a bar from the bot's `/jobs` session (its exchange
/// calendar: extended hours either side of the regular session, half days included), with a
/// cursor at now; then when the bot's last entry of the day is and when it sells everything, which is
/// after the regular close when it trades after hours. Or why there is no session today, or that the
/// bot's jobs could not be read.
struct SessionSection: View {
  /// What the card shows under its title.
  enum Shown: Equatable {
    case session(SessionTimesV1)
    /// No session today, and why (a weekend, a closure).
    case none(cause: String)
    case failed(String)
    /// Not read yet, or an answer that says nothing of the session.
    case unknown

    init(_ times: SessionTimesV1?, cause: String?, error: String?) {
      if let times {
        self = .session(times)
      } else if let cause {
        self = .none(cause: cause)
      } else if let error {
        self = .failed(error)
      } else {
        self = .unknown
      }
    }
  }

  /// Whether the extended hours' planned stripes drift: an ornament that reads as "the bot is at
  /// work", so only while it is (`OrnamentGate`: running, the live day with a fresh status,
  /// motion allowed).
  static func stripesMove(reduceMotion: Bool, model: AppModel) -> Bool {
    OrnamentGate.moves(reduceMotion: reduceMotion, current: model.showsLiveStatus,
      botState: model.status?.botState)
  }

  /// Symbols of the last-entry and close-everything rows.
  static let lastEntrySymbol = "clock.badge.checkmark"
  static let flattenSymbol = "rectangle.portrait.and.arrow.right"

  /// Today's session from `/jobs`, or what stands in its place.
  let shown: Shown
  /// Whether the planned stripes drift (`stripesMove`).
  let moving: Bool

  var body: some View {
    SettingsCard(L10n.Settings.session, note: Self.note(span)) {
      switch shown {
      case .session(let times):
        let span = SessionSpan(times)
        SessionBar(span: span, moving: moving)
          .padding(.vertical, Tokens.Space.s)
        SettingsRow(L10n.Risk.lastEntry, systemImage: Self.lastEntrySymbol, tone: .info) {
          Text(verbatim: Format.time(span.lastEntry))
        }
        SettingsRow(L10n.Risk.flatten, systemImage: Self.flattenSymbol, tone: .neutral) {
          Text(verbatim: Format.time(span.flatten))
        }
      case .none(let cause):
        Text(verbatim: cause)
          .font(Tokens.Typography.callout)
          .foregroundStyle(Palette.textTertiary)
      case .failed(let error):
        ReadFailureNote(L10n.ReadFailed.jobs, detail: error, standsAlone: true)
      case .unknown:
        Text(verbatim: Format.missing).foregroundStyle(Palette.textTertiary)
      }
    }
  }

  private var span: SessionSpan? {
    if case .session(let times) = shown { SessionSpan(times) } else { nil }
  }

  /// Where the hours come from, and which of the extended ones the bot trades; nothing about them
  /// while there is no session, or while the bot does not say.
  static func note(_ span: SessionSpan?) -> LocalizedStringResource {
    guard let span, let early = span.tradesPreMarket else { return L10n.Settings.sessionFooter }
    switch (early, span.tradesAfterHours) {
    case (true, true): return L10n.Settings.sessionFooterAll
    case (true, false): return L10n.Settings.sessionFooterPreMarket
    case (false, true): return L10n.Settings.sessionFooterAfterHours
    case (false, false): return L10n.Settings.sessionFooterRegular
    }
  }
}

/// The day's extended hours, filled lighter where the bot trades them and striped where it does not
/// (or an older bot does not say), with the regular session filled and a cursor at
/// now on the bot's clock; every time from `span`.
///
/// Its motion, as the design's: the cursor glides to each new minute at an even pace
/// (`Motion.nowGlide`), once per real change of the time; the planned stripes drift while `moving`
/// (ornament). Under Reduce Motion both stand still.
private struct SessionBar: View {
  let span: SessionSpan
  let moving: Bool
  @Environment(AppModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var typeSize

  /// Height of the bar, in points.
  static let height: CGFloat = 18

  var body: some View {
    TimelineView(.periodic(from: .now, by: Tokens.Motion.clockTickSeconds)) { context in
      // The bot's clock, as the Mac's strip: the phone's own may be off.
      let now = model.botTime(context.date)
      let minute = SessionSpan.minute(now)
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        // The clock is one word that never breaks; from `stacksRows` the part of the day goes
        // under it, so the two never squeeze the time into pieces.
        let layout = typeSize.stacksRows
          ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.xxs))
          : AnyLayout(HStackLayout())
        layout {
          Text(verbatim: Format.clock(now))
            .font(Tokens.Typography.bodyMono.bold())
            .monospacedDigit()
            .contentTransition(.numericText())
            .fixedSize()
          if !typeSize.stacksRows { Spacer() }
          Text(Self.partName(span.part(at: now)))
            .font(Tokens.Typography.captionMono)
            .foregroundStyle(Palette.textTertiary)
        }
        GeometryReader { proxy in
          let width = proxy.size.width
          let x = { (date: Date) -> CGFloat in CGFloat(span.share(date)) * width }
          ZStack(alignment: .leading) {
            Capsule().fill(Palette.separator)
            extended(traded: span.tradesPreMarket == true)
              .frame(width: x(span.regularOpen))
            extended(traded: span.tradesAfterHours)
              .frame(width: width - x(span.regularClose))
              .offset(x: x(span.regularClose))
            Rectangle()
              .fill(Palette.accent.opacity(Tokens.Opacity.border))
              .frame(width: x(span.regularClose) - x(span.regularOpen))
              .offset(x: x(span.regularOpen))
            if span.contains(minute) {
              Rectangle()
                .fill(Palette.textPrimary)
                .frame(width: Tokens.Stroke.bold)
                .offset(x: x(minute))
                .animation(reduceMotion ? nil : Tokens.Motion.nowGlide, value: minute)
            }
          }
          .clipShape(Capsule())
        }
        .frame(height: Self.height)
        // Each time under its own place on the bar (16:00 under the regular close, not spread
        // evenly), the first and last kept inside the bar's ends.
        SessionTimeMarks(shares: marks.map { span.share($0) }) {
          ForEach(marks, id: \.self) { mark in
            Text(verbatim: Format.time(mark)).fixedSize()
          }
        }
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
      }
      .environment(\.timeZone, WireDate.newYork.timeZone)
    }
    .accessibilityElement(children: .combine)
  }

  /// A stretch outside the regular session.
  @ViewBuilder private func extended(traded: Bool) -> some View {
    if traded {
      Rectangle().fill(Palette.accent.opacity(Tokens.Opacity.glow))
    } else {
      Hatch(Palette.highlight, moving: moving)
    }
  }

  /// The times named under the bar: the day's start, the regular open and close, its end.
  private var marks: [Date] { [span.start, span.regularOpen, span.regularClose, span.end] }

  /// What the part of the day is called beside the clock.
  static func partName(_ part: SessionSpan.Part) -> LocalizedStringResource {
    switch part {
    case .regular: L10n.Settings.regularHours
    case .preMarket: L10n.Settings.preMarket
    case .afterHours: L10n.Settings.afterHours
    case .closed: L10n.Settings.closed
    }
  }
}

/// The checks before trusting the bot with a session, from its status and its last broker read.
/// Each one pops in as it passes; unknown is never shown as passed.
struct PreflightSection: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let results = Preflight.run(status: model.response, readFailed: model.fetchError != nil, account: model.account)
    SettingsCard(L10n.Settings.rightNow) {
      StatusPill(summary(results), tone: summaryTone(results))
        .contentTransition(.opacity)
    } content: {
      ForEach(results) { result in
        check(result)
          .animation(Tokens.Motion.standard, value: result.outcome)
          .accessibilityElement(children: .combine)
      }
      if let mismatch = model.account?.account.mismatch.flatMap(ApiText.mismatch) {
        Text(verbatim: mismatch)
          .font(Tokens.Typography.footnote)
          .foregroundStyle(Palette.lossText)
      } else if let failure = model.accountError {
        ReadFailureNote(L10n.Settings.accountFailed, detail: failure)
      }
    }
  }

  /// A check's mark, name and detail in one line; from `stacksRows` the detail goes under the
  /// name, where beside it a narrow column broke its words letter by letter ("run nin g").
  @ViewBuilder
  private func check(_ result: Preflight.Result) -> some View {
    let mark = icon(result.outcome)
      .transition(.scale(scale: Tokens.Motion.enterScale).combined(with: .opacity))
    let words = Text(detail(result.check))
      .font(Tokens.Typography.captionMono)
      .foregroundStyle(Palette.textTertiary)
    if typeSize.stacksRows {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.m) {
        mark
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          Text(title(result.check))
          words
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    } else {
      HStack(spacing: Tokens.Space.m) {
        mark
        Text(title(result.check))
        Spacer()
        words.multilineTextAlignment(.trailing)
      }
    }
  }

  @ViewBuilder
  private func icon(_ outcome: Preflight.Outcome) -> some View {
    switch outcome {
    case .passed:
      Image(systemName: Symbols.passed)
        .foregroundStyle(Palette.profit)
        .symbolEffect(.bounce, value: outcome)
        .accessibilityLabel(Text(L10n.Access.passed))
    case .failed:
      Image(systemName: Symbols.failed).foregroundStyle(Palette.loss)
        .accessibilityLabel(Text(L10n.Access.failed))
    case .unknown:
      Image(systemName: "circle.dashed").foregroundStyle(Palette.textQuaternary)
        .accessibilityLabel(Text(L10n.Access.checking))
    case .notNeeded:
      Image(systemName: "minus.circle").foregroundStyle(Palette.textQuaternary)
        .accessibilityLabel(Text(L10n.Settings.notNeeded))
    }
  }

  private func summaryTone(_ results: [Preflight.Result]) -> Tone {
    if results.contains(where: { $0.outcome == .failed }) { return .loss }
    if results.contains(where: { $0.outcome == .unknown }) { return .neutral }
    return .profit
  }

  private func summary(_ results: [Preflight.Result]) -> LocalizedStringResource {
    let failed = results.filter { $0.outcome == .failed }.count
    if failed > 0 { return L10n.Settings.failing(failed) }
    if results.contains(where: { $0.outcome == .unknown }) { return L10n.Settings.checking }
    return L10n.Settings.allPassed
  }

  private func title(_ check: Preflight.Check) -> LocalizedStringResource {
    switch check {
    case .botRunning: return L10n.Settings.checkBotRunning
    case .statusCurrent: return L10n.Settings.checkStatusCurrent
    case .streamFresh: return L10n.Settings.checkStreamFresh
    case .brokerMatches: return L10n.Settings.checkBrokerMatches
    case .stopsVerified: return L10n.Settings.checkStopsVerified
    case .gateOpen: return L10n.Settings.checkGateOpen
    }
  }

  private func detail(_ check: Preflight.Check) -> LocalizedStringResource {
    let status = model.status
    switch check {
    case .botRunning:
      return status?.botState.title ?? L10n.Common.unknown
    case .statusCurrent:
      return Format.age(model.response, readAt: model.lastReadAt, now: .now, failed: model.fetchError != nil)
    case .streamFresh:
      guard let stream = status?.freshness.stream else { return L10n.Common.unknown }
      return stream == .off ? L10n.Settings.streamNoPosition : stream.title
    case .brokerMatches:
      guard let account = model.account?.account else { return L10n.Common.unknown }
      return L10n.Settings.brokerCounts(account.positions.count, account.orders.count)
    case .stopsVerified:
      guard let positions = status?.positions else { return L10n.Common.unknown }
      return L10n.Settings.stops(positions.filter { $0.stop.state == .verified }.count, positions.count)
    case .gateOpen:
      guard let gate = status?.tradingGate else { return L10n.Common.unknown }
      return gate.open ? L10n.Settings.gateOpen : L10n.Settings.gateClosed
    }
  }
}

/// The bot's own check of the morning (GET /system `morning_check`): each check with a mark, and when
/// it ran. Nothing here runs it again: the API has no such command.
struct MorningCheckSection: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    SettingsCard(SystemText.morningCheck) {
      if let check = model.system?.morningCheck {
        // New York day and time, so an older result never reads as today's.
        Text(verbatim: DayText.day(check.day) + Format.separator + ClockText.minutes(check.finishedAt.date))
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textQuaternary)
      }
    } content: {
      if let system = model.system {
        if let check = system.morningCheck {
          if let result = Self.result(check) {
            Text(result).foregroundStyle(SystemCard.morningCheck(system).tone.text)
          }
          ForEach(check.checks, id: \.name) { row($0) }
        } else {
          Text(verbatim: system.morningCheckCauseText ?? Format.missing).foregroundStyle(Palette.textTertiary)
        }
      } else if let error = model.systemError {
        ReadFailureNote(SystemText.readFailed, detail: error, standsAlone: true)
      } else {
        SystemPanelLoading()
      }
    }
  }

  /// One check: a check or a cross in its colour, and its name.
  private func row(_ check: PreflightCheckV1) -> some View {
    HStack(spacing: Tokens.Space.m) {
      Image(systemName: check.passed ? Symbols.passed : Symbols.failed)
        .foregroundStyle(check.passed ? Palette.profit : Palette.loss)
        .accessibilityLabel(Text(check.passed ? L10n.Access.passed : L10n.Access.failed))
      Text(SystemText.check(check.name)).fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }

  /// The check's outcome where its rows do not say it: no session, an invalid configuration, a
  /// failure the record pins on no check; nil where they do.
  static func result(_ check: MorningCheckV1) -> LocalizedStringResource? {
    switch check.outcome {
    case .noSession: SystemText.noSession
    case .configInvalid: SystemText.configInvalid
    case .ready: nil
    case .failed: check.checks.contains { !$0.passed } ? nil : SystemText.failed(ClockText.minutes(check.finishedAt.date))
    }
  }

  /// The check in a word or two, for the row that opens it.
  static func summary(_ check: MorningCheckV1) -> LocalizedStringResource {
    let failed = check.checks.filter { !$0.passed }.count
    return result(check) ?? (failed > 0 ? L10n.Settings.failing(failed) : L10n.Settings.allPassed)
  }
}

/// Places each label under its share (0 to 1) of the width: centred there and moved in so it
/// stays inside the width. A label that would touch the one before it on its line goes down to
/// the first line where it fits, so at large text sizes the times stand in two lines instead of
/// running into each other ("04:0009:30").
struct SessionTimeMarks: Layout {
  let shares: [Double]
  /// The least room between two labels on one line, and between the lines.
  static let gap = Tokens.Space.xs

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
    let width = proposal.width ?? sizes.reduce(0) { $0 + $1.width + Self.gap }
    return CGSize(width: width, height: Self.height(Self.placements(width: width, sizes: sizes, shares: shares), sizes: sizes))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
    let height = sizes.map(\.height).max() ?? 0
    for (index, place) in Self.placements(width: bounds.width, sizes: sizes, shares: shares).enumerated() {
      let y = bounds.minY + CGFloat(place.line) * (height + Self.gap)
      subviews[index].place(at: CGPoint(x: bounds.minX + place.x, y: y), proposal: ProposedViewSize(sizes[index]))
    }
  }

  /// The height of labels of `sizes` placed on the lines of `placements`, with `gap` between lines.
  static func height(_ placements: [(x: CGFloat, line: Int)], sizes: [CGSize]) -> CGFloat {
    let lines = (placements.map(\.line).max() ?? -1) + 1
    let height = sizes.map(\.height).max() ?? 0
    return CGFloat(lines) * height + CGFloat(max(lines - 1, 0)) * gap
  }

  /// Each label's left edge and line: under its share, kept inside the width, on the first line
  /// whose last label ends at least `gap` before it.
  static func placements(width: CGFloat, sizes: [CGSize], shares: [Double]) -> [(x: CGFloat, line: Int)] {
    var lineEnds: [CGFloat] = []
    return sizes.enumerated().map { index, size in
      let share = index < shares.count ? CGFloat(shares[index]) : 1
      let x = min(max(share * width - size.width / 2, 0), max(width - size.width, 0))
      if let line = lineEnds.firstIndex(where: { $0 + gap <= x }) {
        lineEnds[line] = x + size.width
        return (x, line)
      }
      lineEnds.append(x + size.width)
      return (x, lineEnds.count - 1)
    }
  }
}

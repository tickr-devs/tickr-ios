import SwiftUI
import TickrDesign
import TickrKit
import TickrScreens

/// The first screen (IOS2Home board, mockup v155; its top as board PCalHome): the wordmark, the
/// calendar and the gear in the bar, the one line that says what the bot is doing with the
/// environment's badge at its end, the day's result, the day's events as a ticker, open positions,
/// the funnel on one line and the fast movers. The calendar picks the shown day, a sideways swipe
/// steps it; pausing entries and stopping the bot live in Settings. In landscape (IOS2Landscape)
/// the same in two columns.
struct HomeView: View {
  /// Order in which the blocks rise in (`rise(step:)`); open positions follow one step apart.
  private enum Order: Int { case day = 1, summary, ticker, positions, flow = 6, movers }

  @Environment(AppModel.self) private var model
  @State private var prices = Container.shared.positionsModel()
  @State private var dayModel = Container.shared.homeDayModel()
  /// What is open over Home and stays open across a fold: the calendar, the Symbols screen, Risk.
  @State private var places = Container.shared.openPlaces()
  /// The day was stepped since Home appeared: later days land in place instead of rising.
  @State private var dayStepped = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.verticalSizeClass) private var verticalSizeClass

  /// Whether Home's looping ornaments (the brand mark's halo, the ticker's scroll) move: they read
  /// as "the bot is at work", so only on the live day with a fresh status while the bot runs.
  private var ornamentMoves: Bool {
    guard model.isLive else { return false }
    return OrnamentGate.moves(reduceMotion: reduceMotion, current: model.showsLiveStatus,
      botState: model.status?.botState)
  }

  var body: some View {
    @Bindable var model = model
    Screen(L10n.App.name, tab: .home) {
      // The wordmark the opening flies into (LaunchHandoff), in place of the title (mockup v189,
      // board IOSHome). Its level is muted while the link is down: it says nothing about a bot it
      // cannot hear.
      LaunchHeldWordmark(tone: model.fetchError == nil ? .brand : .muted)
        .accessibilityAddTraits(.isHeader)
        .onGeometryChange(for: CGRect.self) { proxy in
          proxy.frame(in: .global)
        } action: { frame in
          // Only the wordmark laid out whole and on screen: while the bar places its items it
          // may pass through other frames, and an opening aimed at one of those flew past the
          // screen's left edge.
          if LaunchLanding.isWhole(frame, height: Tokens.Size.wordmark) {
            model.homeMarkCentre = CGPoint(x: frame.midX, y: frame.midY)
            // Set with the place, so a wordmark the sign-in reported for a moment at launch (on an
            // iPad, larger than Home's) never sets the landing's size.
            model.homeMarkHeight = Tokens.Size.wordmark
          }
        }
    } actions: {
      daySwitch
      Button {
        model.settingsShown = true
      } label: {
        HeaderIcon(.settings)
          .foregroundStyle(Palette.textPrimary)
      }
      .accessibilityLabel(Text(L10n.Home.settings))
      .accessibilityIdentifier(AccessibilityID.settings)
      .tourTarget(.settingsButton)
    } content: {
      // A newer App Store version (board IOSUpdates): nothing shows without one.
      UpdateAvailableCard()
      // Only the day's content follows a sideways swipe: the title row, the tab bar and the
      // background stay put (the whole screen, tab bar and all,
      // slid out and black showed behind it). A day after the first one lands in place, with no
      // fade and rise of its cards (they replayed on each day and read as jitter).
      dayContent
        .environment(\.arrivesInPlace, dayStepped)
        .daySwipe(dayModel.arrows, back: { step { dayModel.back() } }, forward: { step { dayModel.forward() } })
    }
    .brandTitle()
    .navigationDestination(isPresented: symbolsShown) { SymbolsView().pushedScreen() }
    .navigationDestination(isPresented: riskShown) { RiskView().pushedScreen() }
    // Pushed from the gear, or by the tour for its Settings tips.
    .navigationDestination(isPresented: $model.settingsShown) { SettingsView().pushedScreen() }
    // Another day lands at once: no crossfade of one day's figures over the other's.
    .jumps(on: model.shownDay)
    .refreshable {
      // The spinner waits for the new status (the bot's fast lane); the day's cards, the settings
      // and the list of days follow as they come, so a busy bot never holds the spinner.
      await model.pull(AppModel.LiveOwner.status, AppModel.LiveOwner.quotes, AppModel.LiveOwner.flow)
      await model.refresh()
      Task {
        await model.refreshAll()
        if let url = model.connection.url { await dayModel.load(url) }
      }
    }
    // A new address or a new day (the bot's clock, known once its status arrives) reads at once.
    .task(id: DaysKey(url: model.connection.url, today: model.today)) { await model.followFlow() }
    .task(id: DaysKey(url: model.connection.url, today: model.today)) {
      guard let url = model.connection.url else { return }
      await dayModel.load(url)
    }
    .task(id: PriceFollowKey(model)) {
      guard let url = model.connection.url, model.status?.positions.isEmpty == false else { return }
      await prices.follow(url)
    }
  }
}

extension HomeView {
  /// Everything under the title row that belongs to the shown day: the part a day swipe moves.
  /// In portrait one column; on an iPhone in landscape (IOS2Landscape board) two: the day on the
  /// left (its result without the ring, what it recorded or the bot does, its events, today's fast
  /// movers), the positions and the funnel on the right (a recorded day's fast movers under it).
  /// One layout for both (`BoardColumns`), so turning the phone moves the cards instead of
  /// building them again.
  fileprivate var dayContent: some View {
    BoardColumns(twoColumns: compactHeight, spacing: Tokens.Space.m) {
      Summary(past: dayModel.shown, open: prices.openResults, showsRing: !compactHeight,
        openSettings: { model.settingsShown = true })
        .rise(step: Order.summary.rawValue)
      switch phase {
      case .unread: EmptyView()
      case .offline: Group { offlineCards }.boardColumn(.trailing)
      case .past(let status):
        // A recorded day: its result above, then what it recorded (the flow, its fast movers);
        // nothing live (no positions, quotes or fences of today).
        pastNote
        Group {
          pastFunnel(status)
          movers(of: model.shownDay)
        }
        .boardColumn(.trailing)
      case .live(let status):
        ticker(status)
        Group {
          positions(status)
          liveFunnel(status)
        }
        .boardColumn(.trailing)
        movers(of: model.today)
      }
    }
  }

  /// Steps the day (a swipe or the day button); the next day then lands in place (`arrivesInPlace`).
  private func step(_ change: () -> Void) {
    dayStepped = true
    change()
  }

  /// The shown day's calendar button in the bar (board PCalHome, variant A): the calendar glyph,
  /// in the highlight colour while a recorded day is shown (the headline then names the day),
  /// dimmed with nowhere to go. VoiceOver reads the day: a recorded day, today, or the last session
  /// (a weekend, a day off), which is never shown as live.
  fileprivate var daySwitch: some View {
    let written = model.status?.writtenAt.date ?? model.botNow
    let isToday = WireDate(newYorkDateOf: written) == model.today
    let past = dayModel.shown.map { DayText.day($0.day.noonInNewYork) }
    let day = past ?? String(localized: isToday ? L10n.Common.today(DayText.day(written))
      : L10n.Activity.lastSession(DayText.day(written)))
    return DaySwitch(day: day, away: past != nil, steps: dayModel.arrows, days: dayModel.days,
      today: model.today, shown: dayModel.day, next: model.response?.nextSessionDay, open: calendarShown) { opens in
        HeaderIcon(.calendar, tint: past != nil ? Palette.highlight : nil)
          .foregroundStyle(!opens ? Palette.textQuaternary : past != nil ? Palette.highlightText : Palette.textPrimary)
      } pick: { picked in
        step { dayModel.show(picked) }
      }
      .accessibilityIdentifier(AccessibilityID.daySwitch)
      .tourTarget(.daySwitch)
  }

  /// The day calendar's sheet. Leaving the iPhone screens takes it away without closing it: the Mac
  /// screens then show theirs (`OpenPlaces`).
  private var calendarShown: Binding<Bool> {
    Binding(get: { places.showsCalendar(.phone) }, set: { places.setCalendar($0, from: .phone) })
  }

  /// The Symbols screen pushed on Home, kept across the layouts the same way.
  private var symbolsShown: Binding<Bool> {
    Binding(get: { places.symbolsTab != nil }, set: { if !$0, places.isShown(.phone) { places.symbolsTab = nil } })
  }

  /// The Risk screen pushed on Home (from the funnel sheet's Risk row), kept the same way: the Mac
  /// screens show it as their Risk section.
  private var riskShown: Binding<Bool> {
    Binding(get: { places.riskShown }, set: { if $0 || places.isShown(.phone) { places.riskShown = $0 } })
  }

  /// An iPhone in landscape: Home lays out in two columns.
  fileprivate var compactHeight: Bool { verticalSizeClass == .compact }

  /// What Home shows under the summary.
  fileprivate enum Phase {
    /// No status yet, with the link not known to be down.
    case unread
    /// Nothing was ever read and the link is down.
    case offline
    /// A recorded day, with the bot's status.
    case past(StatusV1)
    /// Today, with the bot's status.
    case live(StatusV1)
  }

  fileprivate var phase: Phase {
    if model.status == nil && model.connectionState.isNeverConnected { return .offline }
    guard let status = model.status else { return .unread }
    return model.isLive ? .live(status) : .past(status)
  }

  /// Nothing was ever read: the cards keep their titles over a quiet outline, never a
  /// "no position" or zero we do not know (mockup "no connection" v2).
  @ViewBuilder
  fileprivate var offlineCards: some View {
    OfflineCard(L10n.App.positions).rise(step: Order.positions.rawValue)
    OfflineCard(L10n.Watching.title).rise(step: Order.flow.rawValue)
  }

  /// A recorded day says so in a card where today's positions stand.
  fileprivate var pastNote: some View {
    Text(L10n.Home.pastDayNote(DayText.day(model.shownDay.noonInNewYork)))
      .font(Tokens.Typography.subheadline)
      .foregroundStyle(Palette.textTertiary)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(Tokens.Space.l)
      .tickrCard()
      .rise(step: Order.positions.rawValue)
  }

  /// The recorded day's funnel, from what that day recorded.
  fileprivate func pastFunnel(_ status: StatusV1) -> some View {
    let dayFlow = model.flow?.day == model.shownDay ? model.flow : nil
    return FunnelCard(status: status, flow: dayFlow, flowPending: model.flowPending, stale: model.flowStale,
      current: false, recorded: true,
      sources: StageSources(flow: dayFlow, skipped: model.skipped?.day == model.shownDay ? model.skipped : nil,
<<<<<<< HEAD
        watching: nil, status: nil, settings: model.settings),
=======
        watching: nil, status: nil, settings: model.settings, clean: dayModel.shown?.clean,
        checkHolds: true),
>>>>>>> origin/main
      symbols: model.symbols?.day == model.shownDay ? model.symbols : nil, moving: false,
      openRisk: { places.riskShown = true }, openSymbols: { places.symbolsTab = $0 })
      .tourTarget(.funnel)
      .rise(step: Order.flow.rawValue)
  }

  /// The fast movers of `day`, when they were read for it.
  fileprivate func movers(of day: WireDate) -> some View {
    FastMoversCard(movers: model.movers?.day == day ? model.movers : nil, stale: model.moversStale)
      .rise(step: Order.movers.rawValue)
  }

  /// Today's events as the ticker strip, when there are any; none while the bot rests by its
  /// schedule (the last session's events are not today's).
  @ViewBuilder
  fileprivate func ticker(_ status: StatusV1) -> some View {
    if !model.restsBySchedule, let strip = EventStrip.make(status: status,
      skipped: model.skipped?.day == model.today ? model.skipped : nil) {
      strip.moving(ornamentMoves).rise(step: Order.ticker.rawValue)
    }
  }

  /// The open positions, or a card saying there are none.
  @ViewBuilder
  fileprivate func positions(_ status: StatusV1) -> some View {
    if let stopped = model.stoppedPositions {
      // Positions open and nobody watching them (boards IOSHome, PUnattended): the bot's last
      // knowledge of them in place of the live rows, with Start bot. The headline above says why
      // and since when. The panel keeps its own heading where the headline says something else:
      // the link is down, or the stopped bot left a position without a verified stop.
      let headlineSaysStopped = stopped.reason != .stopped || model.headline.botDown
      StoppedPositionsPanel(stopped, showsHeading: model.fetchError != nil || !headlineSaysStopped) { StartBotCard() }
        .tourTarget(.position)
        .rise(step: Order.positions.rawValue)
    } else {
      ForEach(Array(Board.positions(status).enumerated()), id: \.element.symbol) { index, position in
        HomePositionRow(position: position, status: status, marks: prices.marks[position.symbol])
          // The first row is the one the tour's tip points at; a mark behind it keeps the
          // rows' own identity when the order changes.
          .background { if index == 0 { Color.clear.tourTarget(.position) } }
          .rise(step: Order.positions.rawValue + index)
      }
    }
    // Own entry orders working with nothing filled, and those just cancelled: one alone with
    // nothing open as a full card (mockup v160), else a compact row each (mockup v162).
    let entries = model.entryRows
    let compact = !status.positions.isEmpty || entries.count > 1
    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
      EntryCard(row: entry, compact: compact).rise(step: Order.positions.rawValue + status.positions.count + index)
    }
    // Nothing open and no entry working: no card. The headline's line says "No open position"
    // once; the tour's position tip then stands in the middle (a target the day lacks).
  }

  /// Today's funnel, with the status's own values while it is current.
  fileprivate func liveFunnel(_ status: StatusV1) -> some View {
    let todayFlow = model.flow?.day == model.today ? model.flow : nil
    let todaySkipped = model.skipped?.day == model.today ? model.skipped : nil
    let current = model.isFresh && WireDate(newYorkDateOf: status.writtenAt.date) == model.today
    return FunnelCard(status: status, flow: todayFlow, flowPending: model.flowPending, stale: model.flowStale,
      current: current, recorded: false,
      // The status only while it is current, as the stages' own values.
      sources: StageSources(flow: todayFlow, skipped: todaySkipped, watching: nil,
        status: current ? status : nil, settings: model.settings,
        checkHolds: model.hearing?.holdsLastCheck != false),
      symbols: model.symbols?.day == model.today ? model.symbols : nil, moving: ornamentMoves,
      openRisk: { places.riskShown = true }, openSymbols: { places.symbolsTab = $0 })
      .tourTarget(.funnel)
      .rise(step: Order.flow.rawValue)
  }

  /// What VoiceOver says for the day's ring: the result and counts once the day is read, else
  /// that there is no data yet.
  static func dayResultLabel(stats: Board.DayStats?, result: Decimal?) -> LocalizedStringResource {
    guard let stats, let result else { return L10n.Home.dayResultUnavailable }
    return L10n.Home.dayResult(Money.signedUSD(result), stats.wins, stats.losses)
  }

  /// The recorded days are listed again for another bot and when a new day begins.
  fileprivate struct DaysKey: Hashable {
    let url: URL?
    let today: WireDate
  }
}

/// The quote stream under Home's summary ("quotes fresh"), with the status's age only when it is
/// old ("updated 41 s ago · stale · quotes off"),
/// after the dot of `ConnectionFreshness`: the stream's state while fresh statuses of today arrive,
/// else the connection's health. Only a fresh status of today pulses, and only when the colour changes.
private struct AgeLine: View {
  /// Seconds between two counts of the age.
  static let tickSeconds: TimeInterval = 1

  @Environment(AppModel.self) private var model

  var body: some View {
    // While the bot is off by its schedule over a live link the headline says so ("Bot is off
    // until Mon 04:00 ET"); an age of its last status ("updated 3 h ago") is no news then.
    if !(model.restsBySchedule && model.fetchError == nil) {
      // Counts on between reads, and while they fail, rather than freezing at the last answer's age.
      TimelineView(.periodic(from: .now, by: Self.tickSeconds)) { context in content(now: context.date) }
    }
  }

  private func content(now: Date) -> some View {
    let written = model.status?.writtenAt.date ?? model.botNow
    let isToday = WireDate(newYorkDateOf: written) == model.today
    let fresh = model.response?.stale == false && model.fetchError == nil
    let lastAnswer = Self.lastKnown(model.connectionState)
    let freshness = lastAnswer == nil
      ? ConnectionFreshness.color(response: model.response, fetchError: model.fetchError,
        rests: model.restsBySchedule || model.response?.restsStopped == true,
        stream: isToday ? model.status?.freshness.stream : nil)
      : Palette.textQuaternary
    return HStack(spacing: Tokens.Space.xs) {
      PulseDot(freshness, size: Tokens.Size.dotSmall, pulsing: isToday && fresh, event: freshness)
      // While the link is down the numbers above are the last answer's (`AppModel.pricesAt`):
      // "prices as of 12:23", quiet, since the header already speaks (board PSockConn, variant D).
      Text(lastAnswer.map(ConnectionMessage.asOf) ?? line(isToday: isToday, now: now))
        .contentTransition(.numericText())
        .fixedSize(horizontal: false, vertical: true)
    }
    .font(Tokens.Typography.annotation)
    .foregroundStyle(Palette.textQuaternary)
  }

  /// The time of the last answer while the screen shows it as the last known data.
  static func lastKnown(_ state: ConnectionState) -> Date? {
    guard case .stale(let lastSuccess, _) = state else { return nil }
    return lastSuccess
  }

  /// "quotes fresh" while fresh statuses arrive over the live link: the link being fine says
  /// nothing (board PSockConn, variant D). An old status keeps its age ("updated 41 s ago ·
  /// stale"). The quote stream only for a status of today (an old one says nothing about the
  /// stream now). Off is the bot's normal state while flat; that no position is open is the
  /// headline's to say, once.
  private func line(isToday: Bool, now: Date) -> LocalizedStringResource {
    let age = Format.age(model.response, readAt: model.lastReadAt, now: now, stale: !model.restsBySchedule,
      failed: model.fetchError != nil)
    guard isToday, let stream = model.status?.freshness.stream else { return age }
    let quotes = L10n.Flow.quotes(String(localized: stream.title))
    if model.response?.stale == false && model.fetchError == nil { return quotes }
    return L10n.Home.ageQuotes(String(localized: age), String(localized: quotes))
  }
}

/// A Home card while nothing was ever read and the link is down: its title over the still grey
/// outline (`OfflineOutline`), as the Mac's outlined cards.
private struct OfflineCard: View {
  let title: LocalizedStringResource

  init(_ title: LocalizedStringResource) {
    self.title = title
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      CardLabel(title)
      OfflineOutline()
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(Tokens.Space.l)
    .tickrCard()
  }
}

/// The colour of the dot under Home's summary: what the line beside it names.
enum ConnectionFreshness {
  /// Grey after a failed read (no connection is not danger; the banner says why) and while the bot
  /// `rests`, by its schedule or stopped (an old status is expected then), red with no status, amber while the
  /// status is stale. While it is current the dot is the quote `stream`'s, and green without one (a
  /// status of another day says nothing about the stream now).
  static func color(
    response: StatusResponseV1?, fetchError: String?, rests: Bool = false, stream: StreamHealth? = nil
  ) -> Color {
    guard fetchError == nil, !rests else { return Palette.textQuaternary }
    guard let response else { return Palette.loss }
    return response.stale ? Palette.warning : (stream?.tone ?? .profit).fill
  }
}

/// The Home glyph for whether new entries can open.
enum EntriesGlyph {
  /// Symbols of the entries glyph: allowed, calm "not now", blocked (paused by the owner draws
  /// `Symbols.pause`).
  static let entriesAllowedSymbol = "lock.open.fill"
  /// The full stop the "No entries now: …." and "Entries blocked: …." sentences end with: a
  /// cause that is a sentence of its own already ends with one, which then is not doubled.
  static let fullStop = "."
  static let entriesNotNowSymbol = "moon.fill"
  static let entriesBlockedSymbol = "hand.raised.fill"

  /// Whether new entries can open, as on the board: allowed, paused by the owner, a calm
  /// "not now" (outside the session) or blocked; the gate, when closed, has its own glyph. The
  /// bot's own entry block decides, in its precedence: a stopped bot outranks the owner's pause.
  static func make(_ status: StatusV1) -> (symbol: String, tone: Tone, label: LocalizedStringResource) {
    guard let block = status.entryBlock else { return (entriesAllowedSymbol, .profit, L10n.Home.entriesAllowed) }
    if BlockCode(rawValue: block.cause) == .entryStop { return (Symbols.pause, .warning, L10n.Home.entriesPaused) }
    let cause = clause(ApiText.entryBlock(block))
    if status.entriesCalm { return (entriesNotNowSymbol, .neutral, L10n.Home.entriesNotNow(cause)) }
    return (entriesBlockedSymbol, .warning, L10n.Home.entriesBlocked(cause))
  }

  /// The cause as a clause inside the sentence: without its own final full stop ("…: cause."
  /// read "cause.." when the cause was a sentence).
  static func clause(_ cause: String) -> String {
    cause.hasSuffix(fullStop) ? String(cause.dropLast(fullStop.count)) : cause
  }
}

/// The headline on its own row, and under it the ring with the day's result; in landscape, where
/// the board has no room for the ring, the result as a figure over the facts.
struct Summary: View {
  /// Side of the result ring and the width of its track and arc, in points (board PTodayRing).
  static let ringSide: CGFloat = 170
  static let ringLine: CGFloat = 10
  /// Clear share of the circumference between the ring's closed and open parts (board PTodayRing).
  static let partGap = 0.012

  @Environment(AppModel.self) private var model
  @Environment(\.dynamicTypeSize) private var typeSize
  /// The ring grows with the text inside it.
  @ScaledMetric(relativeTo: .title) private var ringSide = Summary.ringSide
  /// A recorded past day to summarize instead of today's status.
  let past: DaySummary?
  /// Today's open positions' results by symbol at their current price (`Board.todayResult`).
  let open: [String: Decimal]
  /// Whether the result stands in its ring (false: a figure on the facts' first line).
  var showsRing = true
  /// Opens Settings: a missing broker account's headline does (`Headline.choosesAccount`).
  var openSettings: () -> Void = {}

  /// The legend's lines while today's result waits for prices (`Board.todayPartsWaiting`).
  private var waitingParts: Board.DayParts? {
    guard past == nil, let status = model.status else { return nil }
    return Board.todayPartsWaiting(status, sample: Decimal(SkeletonSample.price))
  }

  var body: some View {
    // The wins and losses are the closed trades'. The result is in two parts (board PTodayRing):
    // today's closed trades and its open positions at their current price, nil ("—") until every
    // one has a price; a recorded day is flat, its closed trades only.
    let stats = past.map(Board.dayStats) ?? model.status.map(Board.dayStats)
    let parts = past.map { Board.DayParts(closed: $0.resultUsd.value, open: 0) }
      ?? model.status.flatMap { Board.todayParts($0, open: open) }
    let headline = model.headline
    // A recorded day says so with its date (the header's calendar has no caption), in the highlight
    // colour and without a pulse; the live headline is about today.
    // While the link is down the header speaks; no headline about a bot we cannot hear.
    let linkDown = past == nil && model.fetchError != nil
    let text = past.map { String(localized: L10n.Home.recordedDay(DayText.day($0.day.noonInNewYork))) } ?? headline.text
    let detail = past != nil ? String(localized: L10n.Home.recordedNote) : headline.detail
    let tone = past == nil ? headline.tone : Tone.highlight
    // A stale status's text counts its age; read again it is no new event.
    let pulse: Headline.Pulse = past == nil ? headline.pulse : .text(text)
    VStack(alignment: .leading, spacing: Tokens.Space.l) {
      // As IOSHome draws it (mockup v108): the shared headline on its own row above the ring, the
      // title over its detail, with the session countdown and the gate badge on the live day.
      if !linkDown {
        let banner = HeadlineBanner(text, detail: detail, tone: tone, alarm: past == nil && headline.severity == .alarm,
          pulse: past == nil && (headline.severity != .ok || model.response?.stale == false) ? AnyHashable(pulse) : nil,
          arrangement: .stacked, facts: past == nil ? facts : nil)
          .tourMarked()
        // The environment's badge ends the headline's row (board PHomeHeader).
        let full = environmentBadge.map { banner.badge($0) } ?? banner
        // A missing broker account: the headline opens Settings, where the account is chosen.
        if past == nil && headline.choosesAccount {
          Button(action: openSettings) { full }
            .buttonStyle(.plain)
        } else {
          full
        }
      } else if let badge = environmentBadge {
        // While the link is down the header speaks; the badge keeps its place at the end.
        badge.frame(maxWidth: .infinity, alignment: .trailing)
      }
      RowStack(spacing: Tokens.Space.l) {
        if showsRing { ring(stats: stats, parts: parts) }
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
          if !showsRing { resultLine(stats: stats, parts: parts) }
          // The ring's parts in words above the wins and losses, a line each, a zero part left
          // out (board PTodayRing).
          DayPartsLegend(parts, waiting: waitingParts, font: Tokens.Typography.subheadlineMono.weight(.semibold),
            amount: Money.signedUSD)
          if stats?.beforeFees == true {
            // The ring's result does not count the broker's fees yet; wraps rather than cuts.
            Text(L10n.Home.beforeFees)
              .font(Tokens.Typography.footnote)
              .foregroundStyle(Palette.warningText)
              .fixedSize(horizontal: false, vertical: true)
          }
          // As on the board: wins and losses, then the free slots, why entries are closed (only
          // while they are), the version and the status's age, little text beside the big result.
          Group {
            if let stats {
              Text(L10n.Common.winsLosses(stats.wins, stats.losses))
            } else {
              Text(verbatim: Format.missing)
            }
          }
          .font(Tokens.Typography.headline)
          .foregroundStyle(Palette.textPrimary)
          .fixedSize(horizontal: false, vertical: true)
          if let past {
            CleanLine(clean: past.clean)
          } else if let status = model.status {
            if let limit = model.settings?.risk.maxOpenPositions {
              // A working entry holds a slot as the engine counts it (mockup v162: "· 1 pending").
              Text(verbatim: Slots.withPending(String(localized: L10n.Positions.slots(Slots.used(status), limit)),
                status))
                .font(Tokens.Typography.subheadline)
                .foregroundStyle(Palette.textTertiary)
                .contentTransition(.numericText())
                .fixedSize(horizontal: false, vertical: true)
            }
            // Why entries are closed, only while they are: the gate closed in config, else the
            // bot's own block (red when it needs the operator, grey for a calm "not now"). Not
            // while the bot rests by its schedule: the headline says it is off, and the last
            // session's block ("The bot is stopped.") would contradict its calm.
            // A stopped or silent bot's headline says it all too.
            if model.restsBySchedule || (headline.botDown && headline.saysEntryBlock) {
              EmptyView()
            } else if !status.tradingGate.open {
              entryLine(L10n.Home.gateClosed(ApiText.gate(status.tradingGate)), tone: EntryGate.closed.tone)
            } else if status.entryBlock != nil, !headline.saysEntryBlock {
              // Said once: not while the headline already gives the same cause.
              let entries = EntriesGlyph.make(status)
              entryLine(entries.label, tone: entries.tone)
            }
            // The strategy that trades, as the board's "Model l2 12-01a"; never the code version, a
            // commit hash (no developer text on Home).
            Text(L10n.Home.strategy(StrategyName.title(status.strategy.name),
              StrategyName.version(status.strategy.name, status.strategy.version)))
              .font(Tokens.Typography.annotation)
              .foregroundStyle(Palette.highlightText)
            // A bot that is down: the headline says since when, so its status's age is no news.
            if !headline.botDown { AgeLine() }
          }
        }
      }
      .tourTarget(.dayResult)
      // The owner's own trades of a recorded day, a plain line under the ring, never a cause.
      if let past { OwnTradesLine(past.clean) }
    }
    .animation(Tokens.Motion.standard, value: pulse)
  }

  /// "PAPER TRADING" (the demo's "DEMO"): where the bot trades, from its status; the tour's first
  /// tip points at it.
  private var environmentBadge: (some View)? {
    model.status.map { status in
      EnvironmentBadge(ApiText.environment(status.environment), raw: status.environment,
        accessibilityLabel: ApiText.environmentLabel(status.environment))
        .tourTarget(.environment)
    }
  }

  private func entryLine(_ text: LocalizedStringResource, tone: Tone) -> some View {
    Text(text)
      .font(Tokens.Typography.footnote)
      .foregroundStyle(tone.text)
      .fixedSize(horizontal: false, vertical: true)
  }

  /// The headline's facts on the live day: the status's gate, and the countdown to the next start
  /// or end of the bot's trading day from /jobs, on the bot's clock.
  private var facts: HeadlineBanner.Facts {
    let boundary = model.jobs?.dayBoundary
    let offset = model.botClockOffset
    let headline = model.headline
    return HeadlineBanner.Facts(gate: EntryGate.make(model.status, headline: headline)) { local in
      headline.calm ? nil : SessionCountdown.make(boundary: boundary, now: local.addingTimeInterval(offset))
    }
  }

  /// The day's result as a figure: a dash until the day is read and every open position has a
  /// current price, never a $0.00 we do not know nor the closed trades alone; then the whole
  /// result appears once, counting up from zero, and on to each new result (the board's count).
  /// `place` gets the result as it ends and the figure at a font: the count stands outside it, as
  /// the ring and the line change the figure's size with its length.
  @ViewBuilder
  private func figure<Placed: View>(
    parts: Board.DayParts?, @ViewBuilder place: @escaping (String, @escaping (Font) -> ResultFigure) -> Placed
  ) -> some View {
    if let parts {
      CountingFigure(NSDecimalNumber(decimal: parts.total).doubleValue, period: model.shownDay, format: {
        Money.signedUSD(Decimal($0))
      }, content: { counted in
        place(Money.signedUSD(parts.total)) { font in
          ResultFigure(counted: counted, color: Palette.result(parts.total), font: font)
        }
      })
    } else {
      place(Format.missing) { font in
        ResultFigure(counted: nil, color: Palette.textQuaternary, font: font)
      }
    }
  }

  /// The day's result without its ring (`DayResultLine`).
  private func resultLine(stats: Board.DayStats?, parts: Board.DayParts?) -> some View {
    figure(parts: parts) { text, figure in
      DayResultLine(past == nil ? L10n.Home.today : L10n.Home.day, text: text) { figure(Tokens.Typography.metric) }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(Text(HomeView.dayResultLabel(stats: stats, result: parts?.total)))
  }

  /// The day's result in its ring (board PTodayRing): the closed trades' part, then the open
  /// positions' part, each as long as its share of both and in its sign's colour; an empty track
  /// while the result waits for prices, and on a day with nothing closed or open.
  private func ring(stats: Board.DayStats?, parts: Board.DayParts?) -> some View {
    let closed = parts?.closed ?? 0
    let open = parts?.open ?? 0
    return ResultRing(fraction: parts?.closedShare ?? 0, color: Tone.result(closed).fill,
      trailing: parts?.openShare ?? 0, trailingColor: Tone.result(open).fill,
      halo: Tone.result(parts?.total ?? 0).fill, lineWidth: Self.ringLine, gap: Self.partGap) {
      VStack(spacing: Tokens.Space.xxs) {
        CardLabel(past == nil ? L10n.Home.today : L10n.Home.day)
        figure(parts: parts) { text, figure in RingFigure(text) { figure($0) } }
      }
      // Inside the ring's opening at every text size.
      .frame(minWidth: 0, maxWidth: RingFigureLimit.width(side: ringSide, line: Self.ringLine))
      .padding(Tokens.Space.l)
    }
    // Beside the facts the ring keeps its scaled side, growing only when its figures need more;
    // stacked above them at large text sizes, it stops growing at the screen's width, so it is
    // never cut and never widens the page.
    .frame(minWidth: typeSize.stacksRows ? nil : ringSide, minHeight: typeSize.stacksRows ? nil : ringSide)
    .aspectRatio(1, contentMode: .fit)
    .frame(maxWidth: ringSide)
    // An empty track while the result waits for prices; once it has them the ring is drawn anew
    // and fills once, never on from an earlier part.
    .id(parts != nil)
    .accessibilityElement(children: .ignore)
    // Before the day is read the ring shows dashes; VoiceOver says so, never "$0.00, 0 wins".
    .accessibilityLabel(Text(HomeView.dayResultLabel(stats: stats, result: parts?.total)))
  }
}

/// The day's result as `Summary` counts it, or its dash, at one font: one line, whole.
private struct ResultFigure: View {
  /// Nil while the result is not known.
  let counted: CountedText?
  let color: Color
  let font: Font

  var body: some View {
    Group {
      if let counted { counted } else { Text(verbatim: Format.missing) }
    }
    .font(font)
    .foregroundStyle(color)
    .fixedSize()
  }
}

/// One open position on Home as on the design: its stop glyph, symbol and stop level on the left,
/// the price since the fill as a sparkline, and the open result with the last price on the right,
/// while they are current; tapping it opens it on the Positions tab.
struct HomePositionRow: View {
  /// Width of the price sparkline, in points (its height is `Size.sparkline`), as on the design:
  /// with the symbol column it leaves the figures room on a 402-point iPhone.
  static let sparkWidth: CGFloat = 80
  static var sparkHeight: CGFloat { Tokens.Size.sparkline }
  /// Width of the symbol column, in points: a five-letter symbol after its stop glyph.
  static let symbolColumn: CGFloat = 84
  /// A price of the usual length the skeletons are laid out with (`SkeletonSample.price`).
  static let samplePrice = Decimal(SkeletonSample.price)

  @Environment(AppModel.self) private var model
  @Environment(\.dynamicTypeSize) private var typeSize
  let position: Position
  /// The status `position` was read from, never the model's latest: a sold position's row fades out
  /// with its old position, whose stop is off, and the next status no longer has its close, so the
  /// two together would flash a missing stop.
  let status: StatusV1
  let marks: PositionMarks?

  /// The bot is selling this position: its stop is off on purpose, so the row is amber, not red.
  private var closing: Bool { status.isClosing(position.symbol) }
  /// The broker still has to confirm the stop, as after every entry: amber too.
  private var waiting: Bool { status.awaitsItsStop(position) }
  /// The colour of the stop's price: quiet while it needs no look.
  private var stopText: Color {
    if position.stop.state.isProtected || closing { return Palette.textQuaternary }
    return waiting ? Palette.warningText : Palette.lossText
  }
  /// The card's edge: amber while a close or a new stop is on its way, red without a working stop.
  private var tint: Color? {
    if closing || waiting { return Palette.warning }
    return position.stop.state.isProtected ? nil : Palette.loss
  }

  var body: some View {
    Button {
      model.selectedSymbol = position.symbol
      model.selectedTab = .positions
    } label: {
<<<<<<< HEAD
      // At large text sizes the figures go under the symbol instead of squeezing it.
      RowStack(spacing: Tokens.Space.m) {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
          HStack(spacing: Tokens.Space.s) {
            StopGlyph(state: status.coverState(position), symbol: position.symbol, price: position.stop.price)
            SymbolText(position.symbol)
              .font(Tokens.Typography.headlineMono)
              .foregroundStyle(Palette.textPrimary)
              .fixedSize()
          }
          Label {
            Text(verbatim: position.stop.price.map { Money.price($0.value) } ?? Format.missing)
          } icon: {
            Image(systemName: StopState.levelSymbol)
          }
          .labelStyle(ControlLabelStyle())
          .font(Tokens.Typography.annotation)
          .foregroundStyle(stopText)
          .fixedSize()
          .accessibilityLabel(Text(stopLine))
          // Long press names the stop, as on the shield beside the symbol, instead of opening the row.
          .hint(stopLine)
        }
        .frame(minWidth: typeSize.stacksRows ? nil : Self.symbolColumn, alignment: .leading)
        // An old last bar (capture stopped, a quiet minute past the limit) shows muted with its
        // time, as on Positions, never as a live result.
        let current = marks.map(model.isCurrent) ?? false
        // The day's closes with the last price under them, as on the design; until the closes are
        // in, a skeleton line and price of the same size, so the card has its final height from
        // the first frame and the data fades in place (p-todayring).
        ViewThatFits(in: .horizontal) {
          VStack(spacing: Tokens.Space.xxs) {
            if let marks, marks.closes.count > 1 {
              // Drawn in once; each new price glides the line's end and its dot, which rings
              // while the price is current (mockup v116).
              LiveSparkline(values: marks.closes.map { NSDecimalNumber(decimal: $0).doubleValue }, live: current,
                scale: .small)
                .frame(width: Self.sparkWidth, height: Self.sparkHeight)
                .transition(.opacity)
              if current {
                Text(marks.priceText)
                  .font(Tokens.Typography.annotation)
                  .foregroundStyle(Palette.textQuaternary)
              }
            } else {
              SkeletonBlock(.block(height: Self.sparkHeight), width: Self.sparkWidth)
              // The live bid shows while the line still waits for its bars.
              if let marks, current {
                Text(marks.priceText)
                  .font(Tokens.Typography.annotation)
                  .foregroundStyle(Palette.textQuaternary)
              } else {
                Text(verbatim: Money.price(Self.samplePrice))
                  .font(Tokens.Typography.annotation)
                  .skeleton(true)
              }
=======
      Group {
        if typeSize.stacksRows {
          content(.stacked)
        } else {
          // The sparkline gives way first; in a column too narrow for the rest (a folded Duo in
          // landscape) the figures go under the symbol, and the card is never wider than its column.
          ViewThatFits(in: .horizontal) {
            content(.sparkline)
            content(.figures)
            HStack(spacing: Tokens.Space.s) {
              content(.stacked).frame(maxWidth: .infinity, alignment: .leading)
              chevron
>>>>>>> origin/main
            }
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, Tokens.Space.l)
      .padding(.vertical, Tokens.Space.m)
      .tickrCard(tint: tint)
      .animation(Tokens.Motion.standard, value: marks == nil)
    }
    .buttonStyle(.plain)
  }

  /// How the row is laid out: with the day's sparkline between the symbol and the figures, without it,
  /// or with the figures under the symbol, as at large text sizes.
  private enum Arrangement { case sparkline, figures, stacked }

  private func content(_ form: Arrangement) -> some View {
    let layout = form == .stacked
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.m))
      : AnyLayout(HStackLayout(spacing: form == .sparkline ? Tokens.Space.m : Tokens.Space.xs))
    return layout {
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        HStack(spacing: Tokens.Space.s) {
          StopGlyph(state: status.coverState(position), symbol: position.symbol, price: position.stop.price,
            said: said)
          SymbolText(position.symbol)
            .font(Tokens.Typography.headlineMono)
            .foregroundStyle(Palette.textPrimary)
            .fixedSize()
        }
        Label {
          Text(verbatim: position.stop.price.map { Money.price($0.value) } ?? Format.missing)
        } icon: {
          Image(systemName: StopState.levelSymbol)
        }
        .labelStyle(ControlLabelStyle())
        .font(Tokens.Typography.annotation)
        .foregroundStyle(stopText)
        .fixedSize()
        .accessibilityLabel(Text(stopLine))
        // Long press names the stop, as on the shield beside the symbol, instead of opening the row.
        .hint(stopLine)
      }
      .frame(minWidth: form == .sparkline ? Self.symbolColumn : nil, alignment: .leading)
      // An old last bar (capture stopped, a quiet minute past the limit) shows muted with its
      // time, as on Positions, never as a live result.
      let current = marks.map(model.isCurrent) ?? false
      // The day's closes with the last price under them, as on the design; until the closes are
      // in, a skeleton line and price of the same size, so the card has its final height from
      // the first frame and the data fades in place (p-todayring).
      if form == .sparkline {
        priceLine(current: current)
      } else if typeSize.stacksRows {
        // Under the symbol at large text sizes, where the card is as wide as it was; left out where
        // even it does not fit.
        ViewThatFits(in: .horizontal) {
          priceLine(current: current)
          Color.clear.frame(width: 0, height: 0)
        }
      }
      // Without the sparkline the figures take the room left themselves: a spacer has a gap on each side.
      if form != .figures { Spacer(minLength: 0) }
      VStack(alignment: form == .stacked ? .leading : .trailing, spacing: Tokens.Space.xxs) {
        if let marks {
          if current {
            SizedToFit { DeltaTag(marks.unrealized, text: Money.signedUSD(marks.unrealized)) }
              .transition(.opacity)
          } else {
            SizedToFit {
              Text(verbatim: Money.unbroken(Money.signedUSD(marks.unrealized)))
                .font(Tokens.Typography.calloutMono.weight(.semibold))
                .foregroundStyle(Palette.textQuaternary)
                .contentTransition(.numericText())
            }
            Text(L10n.Positions.asOf(Format.clock(marks.lastAt.addingTimeInterval(PositionMarks.barSeconds))))
              .font(Tokens.Typography.annotation)
              .foregroundStyle(Palette.warningText)
          }
        } else {
          // The result's skeleton, the size of a result, until the position has a price.
          DeltaTag(Self.samplePrice, text: Money.signedUSD(Self.samplePrice))
            .skeleton(true, .fill)
        }
        // Size, entry and fill time, as on the design: "10 sh @ 12.34", "since 10:42".
        Group {
          Text(L10n.Home.sharesAt(position.quantity.grouped, Money.price(position.entryPrice.value)))
          Text(L10n.Home.since(Format.time(position.openedAt.date)))
        }
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textTertiary)
      }
      // Each value on one line. Stacked, a value wraps instead of widening the card past the screen.
      .fixedSize(horizontal: form != .stacked, vertical: form == .stacked)
      .padding(.leading, form == .figures ? Tokens.Space.xs : 0)
      .frame(maxWidth: form == .figures ? .infinity : nil, alignment: .trailing)
      .layoutPriority(1)
      if form != .stacked { chevron }
    }
  }

  /// The day's closes as a sparkline over the last price, or their skeleton.
  private func priceLine(current: Bool) -> some View {
    VStack(spacing: Tokens.Space.xxs) {
      if let marks, marks.closes.count > 1 {
        // Drawn in once; each new price glides the line's end and its dot, which rings
        // while the price is current (mockup v116).
        LiveSparkline(values: marks.closes.map { NSDecimalNumber(decimal: $0).doubleValue }, live: current,
          scale: .small)
          .frame(width: Self.sparkWidth, height: Self.sparkHeight)
          .transition(.opacity)
        if current {
          Text(marks.priceText)
            .font(Tokens.Typography.annotation)
            .foregroundStyle(Palette.textQuaternary)
        }
      } else {
        SkeletonBlock(.block(height: Self.sparkHeight), width: Self.sparkWidth)
        // The live bid shows while the line still waits for its bars.
        if let marks, current {
          Text(marks.priceText)
            .font(Tokens.Typography.annotation)
            .foregroundStyle(Palette.textQuaternary)
        } else {
          Text(verbatim: Money.price(Self.samplePrice))
            .font(Tokens.Typography.annotation)
            .skeleton(true)
        }
      }
    }
  }

  /// The row opens the position.
  private var chevron: some View {
    Image(systemName: Symbols.next)
      .font(Tokens.Typography.annotationBold)
      .foregroundStyle(Palette.textQuaternary)
      .accessibilityHidden(true)
  }

  private var stopLine: LocalizedStringResource {
    // While the bot sells the position its stop is off on purpose: the line says the close.
    if closing { return CloseStepText.closing }
    switch position.stop.state {
    case .verified: return L10n.Home.stopVerified(position.stop.price.map { Money.price($0.value) } ?? Format.missing)
    case .pending: return L10n.Home.stopPending
    case .missing: return L10n.Home.noStop
    case .unknown: return L10n.Home.stopUnknown
    case .watched: return L10n.Home.stopWatched(position.stop.price.map { Money.price($0.value) } ?? Format.missing)
    }
  }
}

/// The day's events as the design's ticker strip: each event's tag in its tone and what happened,
/// newest first (a risk refusal counts as an event), on a sunken strip faded at both ends. It
/// scrolls at `Motion.tickerSpeed`, as on the Mac and iPad, and stands still while a finger holds
/// it: the scroll is ornament (docs/design-system.md, rule 5); its items change only on real
/// events. It scrolls only while `OrnamentGate` allows; otherwise, and under Reduce Motion, it holds
/// still and a finger scrolls it.
private struct EventStrip: View {
  /// Most events the strip carries.
  static let maxEvents = 12
  /// Corner radius of the strip, in points.
  static var radius: CGFloat { Tokens.Radius.large }

  @Environment(AppModel.self) private var model
  let events: [Board.Event]
  /// Whether the strip scrolls (`OrnamentGate`); still otherwise, and a finger scrolls it.
  var scrolls = false

  /// The same strip, scrolling when `on`.
  func moving(_ on: Bool) -> EventStrip {
    var strip = self
    strip.scrolls = on
    return strip
  }

  /// Today's events from the status and the day's refusals, newest first; nil when there are none.
  static func make(status: StatusV1, skipped: SkippedV1?) -> EventStrip? {
    guard let latest = Board.latestEvent(status, skipped: skipped) else { return nil }
    let rest = Board.events(status).filter { $0.id != latest.id }
    return EventStrip(events: Array(([latest] + rest).prefix(maxEvents)))
  }

  private var items: [TickerItem] {
    events.map { TickerItem(id: $0.id, tag: $0.tag.uppercased(), text: $0.text, tone: $0.tone.ticker) }
  }

  var body: some View {
    // A tap on an event opens Activity at it.
    Ticker(items, moving: scrolls) { id in
      if let event = events.first(where: { $0.id == id }) { model.showInActivity(event) }
    }
      // The first tag starts clear of the faded edge.
      .contentMargins(.horizontal, Tokens.Space.l, for: .scrollContent)
      .padding(.vertical, Tokens.Space.s)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(Palette.surfaceSunken, in: RoundedRectangle(cornerRadius: Self.radius, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: Self.radius, style: .continuous).strokeBorder(Palette.separator))
  }
}

/// When a looping ornament that reads as activity moves (Home's brand halo and ticker scroll): only
/// while the bot runs and the app shows the live day with a fresh status. Stopped, stale,
/// unreachable or on a recorded day it stands still, as with Reduce Motion (the macOS ornaments'
/// `OrnamentGate` rule).
enum OrnamentGate {
  static func moves(reduceMotion: Bool, current: Bool, botState: BotState?) -> Bool {
    !reduceMotion && current && botState == .running
  }
}

/// A recorded day's clean-day verdict from the bot's journal and reconciliation, as on the Mac: the
/// clean-day `Badge` (clean, or "Needs a look · N ›", which opens its causes), or a line saying
/// why the verdict is unknown.
private struct CleanLine: View {
  let clean: CleanDay

  var body: some View {
    switch clean.verdict {
    case .clean:
      // A short badge that never outgrows the column beside the ring, its reason under it
      // wrapping (the whole sentence in the badge pushed the page past the screen's edge).
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        Badge(L10n.Home.cleanBadge, color: Palette.profitText)
        caption(Text(L10n.Home.cleanNote))
      }
      .accessibilityElement(children: .combine)
    case .notClean:
      // The badge with the number of causes, the one way to them: a sheet of every cause in
      // plain words (`NeedsLookButton`).
      NeedsLookButton(clean)
    case .unknown:
      caption(Text(L10n.Home.cleanUnknown(ApiText.prose(clean.causeCodes, text: clean.cause) ?? Format.missing)))
    }
  }

  private func caption(_ text: Text) -> some View {
    text
      .font(Tokens.Typography.annotation)
      .foregroundStyle(Palette.textQuaternary)
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// Home's wordmark, unseen while the opening's flies to its place: one wordmark on screen at any
/// moment, the flying one handing over once it has landed (`LaunchHandoff`). It reads the hold
/// itself, so the change redraws only this view: read in Home's body, it changed the bar's items,
/// and the system faded the wordmark in over about 400 ms, under a flying one already gone.
private struct LaunchHeldWordmark: View {
  @Environment(\.launchMarkHeld) private var held
  let tone: BrandMark.Tone

  var body: some View {
    Wordmark(tone: tone)
      .opacity(held ? 0 : 1)
      .animation(nil, value: held)
  }
}

extension EnvironmentValues {
  /// Set while the opening's wordmark has not landed: Home's own stays unseen (`LaunchHeldWordmark`).
  @Entry var launchMarkHeld = false
}

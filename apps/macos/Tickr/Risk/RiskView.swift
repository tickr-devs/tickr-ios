import SwiftUI
import TickrDesign
import TickrKit

/// Risk & balance, as the design's board (MacRisk v134): three columns of cards. The room left of
/// the daily loss limit as a half gauge with whether entries are open, and the market's session;
/// the position slots, the configured limits with the last calculated size, and the broker check
/// with the safety stops; the broker account. Every card keeps its own height: the columns are independent, so a short
/// card is never stretched to a taller neighbour's column or to the window's bottom.
struct RiskView: View {
  /// Entrance order of the cards.
  private enum Order: Int {
    case lossRoom = 0, slots, limits, account, session, fences
  }

  /// Positions of the cards in the screen's `CardGrid`.
  private enum Slot: Int { case lossRoom = 0, session, slots, limits, fences, account }

  /// The design's three columns; a screen too narrow for three columns of the least width gets
  /// two. The same cards in both: a resize moves them and never makes them anew.
  static let arrangements: [CardArrangement] = [
    CardArrangement(minWidth: CardArrangement.columnsMinWidth(CardArrangement.wideColumns), rows: [
      columns([[.lossRoom, .session], [.slots, .limits, .fences], [.account]])
    ]),
    CardArrangement(minWidth: 0, rows: [
      columns([[.lossRoom, .session, .slots, .limits], [.account, .fences]])
    ]),
  ]

  private static func columns(_ stacks: [[Slot]]) -> CardRow {
    CardRow(columns: stacks.map { CardColumn(width: .share(1), cards: $0.map(\.rawValue)) })
  }

  var body: some View {
    ScrollView {
      CardGrid(arrangements: Self.arrangements, spacing: Tokens.Space.l) {
        lossRoom.hugging()
        session.hugging()
        slots.hugging()
        limits.hugging()
        fences.hugging()
        account.hugging()
      }
      .padding(Tokens.Space.l)
    }
    .scrollEdgeHints()
  }

  private var lossRoom: some View { LossRoomCard().rise(step: Order.lossRoom.rawValue) }
  private var slots: some View { SlotsCard().rise(step: Order.slots.rawValue) }
  private var limits: some View { LimitsCard().rise(step: Order.limits.rawValue) }
  private var account: some View { AccountCard().rise(step: Order.account.rawValue) }
  // The New York clock is this Mac's own: it stays while the link is down.
  private var session: some View { SessionCard().keepsContentOffline().rise(step: Order.session.rawValue) }
  private var fences: some View { ReconciliationCard().rise(step: Order.fences.rawValue) }
}

extension View {
  /// A card at its own height in a column: its texts never shrink to fit a proposed height.
  fileprivate func hugging() -> some View { fixedSize(horizontal: false, vertical: true) }
}

/// Whether the bot may open a position now: allowed; waiting for an ordinary reason that passes
/// on its own (calm); blocked for a reason the operator should look at; paused by the operator; or unknown,
/// since a silent bot's last status allows nothing now. Read by the loss card's pill.
enum RiskEntryGate: Hashable {
  case allowed, waiting, paused, blocked, unknown

  /// `stands`: the bot wrote the status lately; `rests`: it is off by its schedule, so an old
  /// status is expected and entries wait for the next start.
  init(_ status: StatusV1?, stands: Bool, rests: Bool) {
    guard let status else {
      self = .unknown
      return
    }
    if rests {
      self = .waiting
    } else if status.botState == .stopped || !status.tradingGate.open {
      self = .blocked
    } else if status.entryStop {
      self = .paused
    } else if let block = status.entryBlock {
      self = block.attention ? .blocked : stands ? .waiting : .unknown
    } else {
      self = stands ? .allowed : .unknown
    }
  }

  var tone: Tone {
    switch self {
    case .allowed: .accent
    case .waiting: .neutral
    case .paused, .blocked, .unknown: .warning
    }
  }

  /// The pill on the loss card ("ENTRIES OPEN").
  var entriesTitle: LocalizedStringResource {
    switch self {
    case .allowed: L10n.Risk.entriesOpen
    case .waiting: L10n.Risk.entriesWaiting
    case .paused: L10n.Risk.entriesPaused
    case .blocked: L10n.Risk.entriesBlocked
    case .unknown: L10n.Risk.entriesUnknown
    }
  }
}

/// A figure row of the design's mono list: the label, the value at the right.
private struct FigureRow: View {
  let label: PartsText
  let value: String
  var color: Color = Palette.textSecondary
  /// The value goes under the label where the two do not fit on one line: a value of several words
  /// would leave the label less than a word's width.
  var stacks = false

  init(_ label: LocalizedStringResource, value: String, color: Color = Palette.textSecondary, stacks: Bool = false) {
    self.label = PartsText(label)
    self.value = value
    self.color = color
    self.stacks = stacks
  }

  var body: some View {
    Group {
      if stacks {
        ViewThatFits(in: .horizontal) {
          line
          VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
            label
              .foregroundStyle(Palette.textTertiary)
            Text(verbatim: value)
              .foregroundStyle(color)
              .monospacedDigit()
              .frame(maxWidth: .infinity, alignment: .trailing)
          }
          .fixedSize(horizontal: false, vertical: true)
        }
      } else {
        line
      }
    }
    .font(Tokens.Typography.calloutMono)
    .accessibilityElement(children: .combine)
  }

  private var line: some View {
    HStack(spacing: Tokens.Space.s) {
      label
        .foregroundStyle(Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: Tokens.Space.s)
      Text(verbatim: value)
        .foregroundStyle(color)
        .monospacedDigit()
        .layoutPriority(1)
    }
  }
}

/// When an old status said the room left or the positions held, "at 15:03:09 ET", in amber when the bot should answer and
/// quiet when its silence is expected; nothing while the status stands.
struct RoomWrittenAt: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    if let age = model.statusAge { StatusAgeText(age: age, today: model.today) }
  }
}

/// The words of `StatusAge`; nothing while the status stands.
struct StatusAgeText: View {
  let age: StatusAge
  let today: WireDate

  var body: some View {
    if let words = age.words(today: today) {
      Text(words)
        .font(Tokens.Typography.captionMono)
        .foregroundStyle(age.warns ? Palette.warningText : Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}

/// How the room left reads against the daily loss limit, and with it the loss card's colours.
enum RoomLevel: Equatable {
  /// The bot said no room.
  case unknown
  /// The room of a status that no longer stands: it does not tell how near the limit is now.
  case old
  /// The limit is not read yet or its read failed: the room has nothing to be near to, so no alarm.
  case unmeasured
  case alarm, low, calm

  init(room: Decimal?, limit: Decimal?, current: Bool) {
    self = if room == nil {
      .unknown
    } else if !current {
      .old
    } else if let share = Self.share(room: room, limit: limit) {
      share < Tokens.Room.alarm ? .alarm : share < Tokens.Room.calm ? .low : .calm
    } else {
      .unmeasured
    }
  }

  /// The room as a share of the limit; nil while either is unknown.
  static func share(room: Decimal?, limit: Decimal?) -> Double? {
    guard let limit, let room else { return nil }
    return limit > 0 ? NSDecimalNumber(decimal: room / limit).doubleValue : 0
  }

  /// The gauge's arc: the accent while the room is calm, amber, then red near the limit.
  var color: Color {
    switch self {
    case .unknown: Palette.textQuaternary
    case .old, .unmeasured: Palette.textTertiary
    case .alarm: Palette.loss
    case .low: Palette.warning
    case .calm: Palette.accent
    }
  }

  /// The figure under the arc; without a limit it is a plain amount, as on the iPhone.
  var textColor: Color {
    switch self {
    case .unknown: Palette.textQuaternary
    case .old: Palette.textTertiary
    case .unmeasured: Palette.textPrimary
    case .alarm: Palette.lossText
    case .low: Palette.warningText
    case .calm: Palette.accentText
    }
  }
}

/// "Room left today", the design's half gauge with a needle: the room the bot reports after the
/// closed trades' net result (profits offset losses) and open reservations, against the limit; then
/// the day result, which also counts the open positions at their current price, so it is not the
/// figure the room comes from; then what losers lost and what open orders hold. How the room works is
/// in the header's "i".
private struct LossRoomCard: View {
  @Environment(AppModel.self) private var model

  private var limit: Decimal? { model.settings?.risk.maxDailyLossUsd.value }
  /// Today's result with the open positions at their current price, as Today shows it; nil while
  /// the bot's status or a price is unknown. The limit counts the live day only.
  private var result: Decimal? { model.todayTotal }
  /// The bot's own number; the app never computes a room the bot did not report.
  private var room: Decimal? { model.dailyRoom }
  /// Whether the status that says the room still stands.
  private var current: Bool { model.standingStatus != nil }

  private var level: RoomLevel { RoomLevel(room: room, limit: limit, current: current) }

  /// Symbol beside the title whose tooltip says how the room works.
  static let infoSymbol = "info.circle"

  var body: some View {
    Card(L10n.Risk.lossRoom, trailing: {
      // How the room works, on hover: profits, open orders, sizing down, the minimum room.
      Image(systemName: Self.infoSymbol)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
        .plainTip(L10n.Risk.lossRoomNote)
        .accessibilityLabel(Text(L10n.Risk.lossRoomNote))
      let gate = RiskEntryGate(model.status, stands: model.standingStatus != nil, rests: model.restsBySchedule)
      // Why entries wait or are blocked, in the bot's words, on hover; with no status of now, why
      // there is none.
      StatusPill(gate.entriesTitle, tone: gate.tone, live: gate == .allowed, event: gate)
        .plainTip(model.standingStatus.map { Self.gateCause($0) }
          ?? model.fetchError ?? model.response?.unavailableCauseText ?? model.headline.text)
    }, content: {
      // On its own line: beside the title it would take the pill's room in a narrow column.
      RoomWrittenAt()
      VStack(spacing: Tokens.Space.m) {
        VStack(spacing: Tokens.Space.xxs) {
          LossGauge(fraction: RoomLevel.share(room: room, limit: limit), color: level.color)
            .frame(width: LossGauge.width, height: LossGauge.height)
          Text(verbatim: room.map(Money.usd) ?? Format.missing)
            .font(Tokens.Typography.metric)
            .foregroundStyle(level.textColor)
            .monospacedDigit()
            .contentTransition(.numericText(value: room.map { NSDecimalNumber(decimal: $0).doubleValue } ?? 0))
            .animation(Tokens.Motion.quick, value: room)
            .fixedSize()
          Text(L10n.Risk.ofLimit(amount(model.settings?.risk.maxDailyLossUsd)))
            .font(Tokens.Typography.caption)
            .foregroundStyle(Palette.textQuaternary)
        }
        .frame(maxWidth: .infinity)
        .modifier(AlarmPulse(active: level == .alarm))
        VStack(spacing: Tokens.Space.xs) {
          FigureRow(L10n.Risk.resultToday, value: result.map(Money.signedUSD) ?? Format.missing,
            color: result.map(Palette.result) ?? Palette.textQuaternary)
          DayPartsLine(model.todayResultParts, waiting: model.todayWaitingParts)
            .frame(maxWidth: .infinity, alignment: .trailing)
          // A loss and a reservation in their colour only while they show more than "$0.00".
          let lossTone = model.status?.realizedLossTodayUsd.map { Tone.loss($0.value) } ?? .neutral
          let reservedTone = model.status?.openReservationsUsd.map { Tone.amount($0.value, .warning) } ?? .neutral
          FigureRow(L10n.Risk.realizedLoss, value: loss(model.status?.realizedLossTodayUsd), color: lossTone.text)
          FigureRow(model.status == nil ? L10n.Risk.reservationsUnknown : L10n.Risk.reservations(model.positions.count),
            value: amount(model.status?.openReservationsUsd),
            color: reservedTone.text)
        }
        if let note = RiskRoomText.roomNote(model.status) {
          Footnote(note, color: Palette.warningText)
        }
      }
    })
  }

  /// What keeps entries from opening: the operator stop, a closed gate, or the bot's block.
  private static func gateCause(_ status: StatusV1) -> String {
    if status.entryStop { return String(localized: BlockCode.entryStop.title) }
    if !status.tradingGate.open { return ApiText.gate(status.tradingGate) }
    return status.entryBlock.map(ApiText.entryBlock) ?? String(localized: L10n.Risk.entriesOpen)
  }

  /// A loss the bot reported, with its minus ("−$1.60"), or the missing mark.
  private func loss(_ value: DecimalString?) -> String {
    value.map { Money.signedUSD(-$0.value) } ?? Format.missing
  }

  /// An amount the bot reported ("$250.00"), or the missing mark when it did not.
  private func amount(_ value: DecimalString?) -> String {
    value.map { Money.usd($0.value) } ?? Format.missing
  }
}

/// The design's half gauge: a 180° track, the room left drawn from the left end, and a needle at
/// the room's position (none while the room or the limit is unknown). It moves only when the room changes.
struct LossGauge: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var drawn = false
  /// The room as a share of the limit; nil while either is unknown.
  let fraction: Double?
  let color: Color

  /// Size of the gauge, in points: the arc's diameter plus its stroke, and half that high.
  static let width: CGFloat = 200
  static let height: CGFloat = 108
  /// Width of the arc, in points.
  static let arcWidth: CGFloat = 14
  /// Width of the needle and size of its hub, in points.
  static let needleWidth: CGFloat = 3
  static let hub: CGFloat = 12

  /// Opacity of the needle and its hub: gone while the share is unknown, since a needle at the left end
  /// says that no room is left.
  nonisolated static func pointer(_ fraction: Double?) -> Double { fraction == nil ? 0 : 1 }

  private var shown: Double { drawn ? min(max(fraction ?? 0, 0), 1) : 0 }

  var body: some View {
    GaugeShape(share: 1, arcWidth: Self.arcWidth)
      .stroke(Palette.separator, style: StrokeStyle(lineWidth: Self.arcWidth, lineCap: .round))
      .overlay {
        GaugeShape(share: shown, arcWidth: Self.arcWidth)
          .stroke(color, style: StrokeStyle(lineWidth: Self.arcWidth, lineCap: .round))
          .opacity(shown > 0 ? 1 : 0)
      }
      .overlay {
        NeedleShape(share: shown, arcWidth: Self.arcWidth)
          .stroke(Palette.textPrimary, style: StrokeStyle(lineWidth: Self.needleWidth, lineCap: .round))
          .opacity(Self.pointer(fraction))
      }
      .overlay(alignment: .bottom) {
        Circle()
          .fill(Palette.textPrimary)
          .frame(width: Self.hub, height: Self.hub)
          .offset(y: Self.hub / 2 - Self.arcWidth / 2)
          .opacity(Self.pointer(fraction))
      }
      .animation(reduceMotion ? nil : Tokens.Motion.live, value: shown)
      .onAppear {
        withAnimation(reduceMotion ? nil : Tokens.Motion.fill) { drawn = true }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(L10n.Risk.roomLeft))
      .accessibilityValue(Text(verbatim: fraction?.formatted(.percent.precision(.fractionLength(0))) ?? Format.missing))
  }
}

/// Fixed geometry of the gauge's shapes (outside the view, so the shapes may read it anywhere).
private enum GaugeGeometry {
  /// The arc starts at nine o'clock and runs half a turn to three o'clock.
  static let leftDegrees: Double = 180
  static let halfTurnDegrees: Double = 180
  /// Needle length as a share of the arc's radius.
  static let needleShare: CGFloat = 0.78
}

/// The gauge's arc from the left end over `share` of the half circle, across the top.
private struct GaugeShape: Shape {
  var share: Double
  let arcWidth: CGFloat

  var animatableData: Double {
    get { share }
    set { share = newValue }
  }

  func path(in rect: CGRect) -> Path {
    let radius = (rect.width - arcWidth) / 2
    let center = CGPoint(x: rect.midX, y: rect.maxY - arcWidth / 2)
    var path = Path()
    path.addArc(center: center, radius: radius, startAngle: .degrees(GaugeGeometry.leftDegrees),
      endAngle: .degrees(GaugeGeometry.leftDegrees + GaugeGeometry.halfTurnDegrees * share), clockwise: false)
    return path
  }
}

/// The gauge's needle: from the hub towards the room's position on the arc.
private struct NeedleShape: Shape {
  var share: Double
  let arcWidth: CGFloat

  var animatableData: Double {
    get { share }
    set { share = newValue }
  }

  func path(in rect: CGRect) -> Path {
    let radius = (rect.width - arcWidth) / 2 * GaugeGeometry.needleShare
    let center = CGPoint(x: rect.midX, y: rect.maxY - arcWidth / 2)
    let angle = Double.pi * (1 - share)
    var path = Path()
    path.move(to: center)
    path.addLine(to: CGPoint(x: center.x + cos(angle) * radius, y: center.y - sin(angle) * radius))
    return path
  }
}

/// The design's fence groups: every kind of fence the bot can raise, under the name the operator
/// knows it by, so the card always lists each one with its state, not only the active ones.
private enum FenceGroup: CaseIterable, Identifiable {
  case foreign, quantity, orderStatus, protection, exits, brokerReads, session, watchdog, operatorStop

  var id: Self { self }

  var kinds: Set<FenceKind> {
    switch self {
    case .foreign: [.foreignPosition, .foreignOrder]
    case .quantity: [.quantityMismatch, .overProtected, .resurrected]
    case .orderStatus: [.unknownOrder, .orderMissing, .statusUnknown, .detailUnreadable, .cancelUnknown, .replaceUnresolved]
    case .protection: [.unprotected, .unprotectedTimeout, .stopRejected, .stopsRefused, .stopHeld, .watchBlind]
    case .exits: [.closing, .exitRefused, .exitNotFilled, .extendedExitSlow, .cancelFailed, .cancelNotSent]
    case .brokerReads: [.startupReconcile, .brokerReadFailed, .detailBudget]
    case .session: [.shuttingDown, .marketClosed, .heldOutsideSessions]
    case .watchdog: [.watchdogStarted]
    case .operatorStop: [.entryStop]
    }
  }

  var title: LocalizedStringResource {
    switch self {
    case .foreign: L10n.Risk.fenceForeign
    case .quantity: L10n.Risk.fenceQuantity
    case .orderStatus: L10n.Risk.fenceOrderStatus
    case .protection: L10n.Risk.fenceProtection
    case .exits: L10n.Risk.fenceExits
    case .brokerReads: L10n.Risk.fenceBrokerReads
    case .session: L10n.Risk.fenceSession
    case .watchdog: L10n.Risk.fenceWatchdog
    case .operatorStop: L10n.Risk.fenceOperator
    }
  }

  /// The group of a fence; nil for a kind this app does not know (listed on its own).
  static func of(_ fence: Fence) -> FenceGroup? {
    let name = String(fence.kind.prefix { $0 != Fence.keySeparator })
    guard let kind = ApiText.fenceKindCase(name) else { return nil }
    return allCases.first { $0.kinds.contains(kind) }
  }
}

/// Whether the broker's account matches the bot's records now.
enum BrokerVerdict: Equatable {
  case matches, mismatch, unknown

  /// `stands`: the account's read and the bot's status are both of now. A match in an old read may
  /// no longer hold; a mismatch stays one until a read says otherwise.
  init(matches: Bool, stands: Bool) {
    self = !matches ? .mismatch : stands ? .matches : .unknown
  }

  var title: LocalizedStringResource {
    switch self {
    case .matches: L10n.Risk.matches
    case .mismatch: L10n.Risk.mismatch
    case .unknown: L10n.Risk.entriesUnknown
    }
  }

  var color: Color {
    switch self {
    case .matches: Palette.profitText
    case .mismatch: Palette.lossText
    case .unknown: Palette.textQuaternary
    }
  }
}

/// What the app knows of the bot's next broker read.
enum NextBrokerRead: Equatable {
  /// Planned for this time, by a bot that answers.
  case at(Date)
  /// None is planned: the bot does not run.
  case none
  /// The bot is silent when it should answer: a time it once planned says nothing now.
  case silent
  /// The app's own read failed.
  case unread
  /// The first answers are still on their way.
  case reading

  /// `planned`: the time in the last GET /jobs; `answered`: both GET /status and GET /jobs answered once;
  /// `heard`: the bot's status still stands; `silent`: it does not though the bot should answer;
  /// `readFailed` and `jobsFailed`: the newest GET /status and GET /jobs.
  init(planned: Date?, answered: Bool, heard: Bool, silent: Bool, readFailed: Bool, jobsFailed: Bool) {
    if readFailed {
      self = .unread
    } else if silent {
      self = .silent
    } else if heard, let planned {
      self = .at(planned)
    } else {
      self = jobsFailed ? .unread : answered ? .none : .reading
    }
  }

  var time: Date? { if case .at(let time) = self { time } else { nil } }

  var title: LocalizedStringResource {
    switch self {
    case .at(let time): L10n.Risk.nextReadAt(Format.marketTime(time))
    case .none: L10n.Risk.nextReadUnknown
    case .silent: L10n.Risk.nextReadSilent
    case .unread: L10n.Risk.jobsUnavailable
    case .reading: L10n.Risk.jobsReading
    }
  }
}

/// "Broker check": whether the broker's positions and orders match the bot's records, big;
/// how many stops cover the positions and when the bot reads the broker next (GET /jobs); then the
/// safety stops (fences) in one line that opens to every kind with its state.
private struct ReconciliationCard: View {
  @Environment(AppModel.self) private var model

  /// The account's read and the bot's status are both of now: only then is a check passed.
  private var stands: Bool { model.account?.stale == false && botHeard }
  /// The bot's status is of now: its fences and stops come from it, not from the account's read.
  private var botHeard: Bool { model.standingStatus != nil }

  /// The bot's fences; nil while its status is unknown (never shown as "no fences").
  private var fences: [Fence]? { model.status?.fences }

  /// Size and stroke of the countdown ring, in points.
  static let ringSize: CGFloat = 76
  static let ringWidth: CGFloat = 7
  /// The ring starts at twelve o'clock.
  static let topDegrees: Double = -90
  /// Symbols of a passed and a failed check, and of the next read.
  static let checkSymbol = "checkmark"
  static let crossSymbol = "xmark"
  static let clockSymbol = "clock"

  var body: some View {
    Card(L10n.Risk.reconciliation, trailing: { badges }, content: {
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        HStack(alignment: .center, spacing: Tokens.Space.l) {
          countdown
          VStack(alignment: .leading, spacing: Tokens.Space.s) {
            checks
          }
        }
        if let fences {
          // The operator's own pause is no block: its row below says it.
          let active = fences.blocks.count
          FooterDetail(L10n.Risk.safetyStops,
            summary: String(localized: active == 0 ? L10n.Risk.noneActive : L10n.Common.fences(active)),
            summaryColor: active > 0 ? Palette.warningText : botHeard ? Palette.profitText : Palette.textQuaternary) {
            groups(fences)
          }
        } else {
          Footnote(L10n.Common.unavailable)
        }
      }
    })
    .task(id: model.endpoint) { await model.followJobs() }
    // Keyed on the account, not the read: a new read of the same account moves nothing.
    .animation(Tokens.Motion.standard, value: model.account?.state)
  }

  /// An old read says so in the header: its "All match" may no longer hold.
  @ViewBuilder private var badges: some View {
    if model.account?.stale == true {
      Badge(L10n.Risk.stale, color: Palette.warningText)
    }
  }

  /// The ring counts down to the bot's next broker read; it reads the clock each second, as the
  /// session clock does, and is still between ticks.
  private var countdown: some View {
    TimelineView(.periodic(from: .now, by: Tokens.Motion.clockTickSeconds)) { context in
      let left = secondsLeft(at: model.botTime(context.date))
      ZStack {
        Circle().stroke(Palette.surfaceSunken, lineWidth: Self.ringWidth)
        if let left, let interval, interval > 0 {
          Circle()
            .trim(from: 0, to: min(1, max(0, left / interval)))
            .stroke(Palette.info, style: StrokeStyle(lineWidth: Self.ringWidth, lineCap: .round))
            .rotationEffect(.degrees(Self.topDegrees))
        }
        Text(left.map { String(localized: L10n.Risk.seconds(Format.wholeSeconds(Decimal($0)))) } ?? Format.missing)
          .font(Tokens.Typography.chip)
          .foregroundStyle(left == nil ? Palette.textQuaternary : Palette.textPrimary)
          .monospacedDigit()
      }
      .frame(width: Self.ringSize, height: Self.ringSize)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(L10n.Risk.nextRead))
      .accessibilityValue(Text(verbatim: left.map { Format.wholeSeconds(Decimal($0)) } ?? Format.missing))
    }
  }

  private var interval: Double? {
    model.jobs.map { NSDecimalNumber(decimal: $0.reconcile.intervalSeconds.value).doubleValue }
  }

  private var nextRead: NextBrokerRead {
    NextBrokerRead(planned: model.jobs?.reconcile.nextAt?.date,
      answered: model.response != nil && model.jobs != nil, heard: botHeard, silent: model.botSilent,
      readFailed: model.fetchError != nil, jobsFailed: model.jobsError != nil)
  }

  /// Seconds to the next read; nil while none is known (`NextBrokerRead`).
  private func secondsLeft(at now: Date) -> Double? {
    guard let next = nextRead.time else { return nil }
    return max(0, next.timeIntervalSince(now).rounded())
  }

  private func symbol(_ verdict: BrokerVerdict) -> String {
    switch verdict {
    case .matches: Self.checkSymbol
    case .mismatch: Self.crossSymbol
    case .unknown: Self.clockSymbol
    }
  }

  @ViewBuilder private var checks: some View {
    if let response = model.account {
      let verdict = BrokerVerdict(matches: response.account.matchesRecords, stands: stands)
      // The verdict big, in its colour, then what it covers.
      HStack(spacing: Tokens.Space.s) {
        glyph(symbol(verdict), color: verdict.color)
        Text(verdict.title)
          .font(Tokens.Typography.figure)
          .foregroundStyle(verdict.color)
      }
      .accessibilityElement(children: .combine)
      Text(L10n.Risk.checkCovers)
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textTertiary)
      if let mismatch = response.account.mismatch.flatMap(ApiText.mismatch) {
        Text(verbatim: mismatch)
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.lossText)
          .fixedSize(horizontal: false, vertical: true)
      }
    } else {
      check(nil, Text(model.accountError == nil ? L10n.Risk.accountReading : L10n.Risk.accountUnavailable))
    }
    if let stops = model.status?.stopsCheck {
      let text = Text(L10n.Risk.stopsCover(stops.covered, stops.total))
      switch stops.mark {
      case .passed: check(botHeard ? true : nil, text)
      case .underWay: check(nil, text, waiting: Palette.warningText)
      case .failed: check(false, text)
      }
    }
    HStack(spacing: Tokens.Space.s) {
      glyph(Self.clockSymbol, color: Palette.infoText)
      Text(nextRead.title)
    }
    .font(Tokens.Typography.callout)
    .foregroundStyle(Palette.textTertiary)
  }

  /// A check row: a green tick, a red cross, or a clock while neither, grey unless `waiting` says
  /// something is under way.
  private func check(_ passed: Bool?, _ text: Text, waiting: Color = Palette.textQuaternary) -> some View {
    HStack(spacing: Tokens.Space.s) {
      switch passed {
      case true?: glyph(Self.checkSymbol, color: Palette.profitText)
      case false?: glyph(Self.crossSymbol, color: Palette.lossText)
      case nil: glyph(Self.clockSymbol, color: waiting)
      }
      text
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textSecondary)
    }
    .accessibilityElement(children: .combine)
  }

  /// The design's small tinted square around a symbol.
  private func glyph(_ symbol: String, color: Color) -> some View {
    Image(systemName: symbol)
      .font(Tokens.Typography.annotationBold)
      .foregroundStyle(color)
      .frame(width: Tokens.Size.glyphCompact, height: Tokens.Size.glyphCompact)
      .background(color.opacity(Tokens.Opacity.wash), in: .rect(cornerRadius: Tokens.Radius.small))
      .overlay {
        RoundedRectangle(cornerRadius: Tokens.Radius.small)
          .strokeBorder(color.opacity(Tokens.Opacity.border), lineWidth: Tokens.Stroke.thin)
      }
      .accessibilityHidden(true)
  }

  /// Every fence group with its state, then any fence of a kind this app does not know.
  private func groups(_ fences: [Fence]) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      ForEach(FenceGroup.allCases) { group in
        // The operator's own entry stop is a fence too, though the bot reports it apart.
        fenceRow(Text(group.title), active: fences.filter { FenceGroup.of($0) == group },
          extra: group == .operatorStop && model.status?.entryStop == true, switched: group == .operatorStop)
      }
      ForEach(fences.filter { FenceGroup.of($0) == nil }, id: \.self) { fence in
        fenceRow(Text(verbatim: ApiText.fence(fence)), active: [fence], extra: false)
      }
    }
    .animation(Tokens.Motion.standard, value: fences)
  }

  /// A fence group's row; a `switched` one (the operator's stop) reads on or off, grey when off; so does
  /// every calm row while the bot is silent.
  private func fenceRow(_ title: Text, active: [Fence], extra: Bool, switched: Bool = false) -> some View {
    let on = !active.isEmpty || extra
    let quiet = switched || !botHeard
    let calm = quiet ? Palette.textQuaternary : Palette.profit
    return HStack(spacing: Tokens.Space.s) {
      PulseDot(on ? Palette.warning : calm, size: Tokens.Size.dotSmall, pulsing: on, event: active)
      title
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textSecondary)
      Spacer(minLength: Tokens.Space.s)
      Group {
        if switched {
          Text(on ? L10n.Common.on : L10n.Common.off)
        } else if active.count > 1 {
          Text(L10n.Common.fences(active.count))
        } else if on {
          Text(L10n.Risk.fenceActive)
        } else {
          Text(L10n.Risk.fenceNone)
        }
      }
      .font(Tokens.Typography.annotation)
      .foregroundStyle(on ? Palette.warningText : quiet ? Palette.textQuaternary : Palette.profitText)
    }
    // What each active fence says, and since when, on hover: it often says what to do.
    .plainTip(active.map(detail).joined(separator: Format.lineSeparator))
    .accessibilityElement(children: .combine)
  }

  private func detail(_ fence: Fence) -> String {
    let title = model.status.map { Board.fenceTitle(fence, status: $0) } ?? ApiText.fence(fence)
    return [title, ApiText.fenceDetail(fence), String(localized: L10n.Risk.fenceSince(Format.marketTime(fence.since.date)))]
      .joined(separator: Format.itemSeparator)
  }
}

/// "Positions · 2 of 3": one tile per slot the config allows (`PositionSlots`); a working entry
/// holds one, as the engine counts it.
private struct SlotsCard: View {
  @Environment(AppModel.self) private var model

  /// The working entries, each holding a slot (one just cancelled no longer does).
  private var entries: [EntryRow] { model.entryRows.filter { $0.phase != .cancelled } }

  var body: some View {
    Card(model.status == nil ? L10n.Position.titleUnknown : L10n.Risk.slots(model.positions.count + entries.count,
      model.settings.map { String($0.risk.maxOpenPositions) } ?? Format.missing), trailing: {
      // When a silent bot's positions and stops were true, as at the room left.
      if !model.positions.isEmpty { RoomWrittenAt() }
    }, content: {
      if model.status == nil {
        // How many slots are taken is unknown then: no slot is drawn free.
        Footnote(L10n.Common.unavailable)
      } else if let risk = model.settings?.risk {
        PositionSlots(limit: risk.maxOpenPositions, positions: model.positions, entries: entries)
      } else {
        Footnote(model.settingsError == nil ? L10n.RiskRoom.reading : L10n.Risk.settingsUnavailable)
      }
    })
  }
}

/// The configured risk limits (config/bot.toml, read through GET /settings, read only), then how
/// the last size was calculated, the same block as on the iPhone (`EntrySizingSection`).
private struct LimitsCard: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    Card(L10n.Risk.limits, trailing: {
      Text(L10n.Risk.limitsSource)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
    }, content: {
      if let risk = model.settings?.risk {
        VStack(spacing: Tokens.Space.xs) {
          FigureRow(L10n.Risk.plannedLoss, value: Money.usd(risk.plannedLossUsd.value))
          FigureRow(L10n.Risk.notionalCap, value: Money.usd(risk.positionNotionalCapUsd.value))
          FigureRow(L10n.Risk.dailyLoss, value: Money.usd(risk.maxDailyLossUsd.value))
          FigureRow(L10n.Risk.openPositions, value: String(risk.maxOpenPositions))
          FigureRow(L10n.Risk.minRoom, value: Money.usd(risk.minDailyRoomUsd.value))
          FigureRow(L10n.Risk.quoteAge,
            value: String(localized: L10n.Risk.seconds(Format.secondsNumber(risk.maxQuoteAgeSeconds.value))))
        }
        // Nil while the day's latest size is unread: never "no entry". This screen is live only.
        if model.isLive, let watching = model.watching {
          Divider()
          EntrySizingSection(sizing: EntrySizing(size: watching.latestSize, configured: SizingLimits(
            plannedLossUsd: risk.plannedLossUsd.value, notionalCapUsd: risk.positionNotionalCapUsd.value,
            dailyRoomUsd: model.dailyRoom), text: .money))
        }
      } else {
        Footnote(model.settingsError == nil ? L10n.RiskRoom.reading : L10n.Risk.settingsUnavailable)
      }
    })
  }
}

/// One tile per position the config allows, as on the design: an open position's symbol, size,
/// entry and what it can lose at its stop, then the stop with its state (confirmed green, pending or
/// last seen by a silent bot amber, missing or unknown red), and one word, "Free", for each unused slot. More positions than
/// the limit (a broker mismatch) still show every one.
private struct PositionSlots: View {
  @Environment(AppModel.self) private var model
  let limit: Int
  let positions: [PositionRow]
  let entries: [EntryRow]

  /// Tiles in a row, as the design draws three slots across the card; fewer in a narrow one.
  static let columns = 3
  /// Least width of a tile, in points; it grows with the text. A longer stop line ("stop 1,234.50" and its
  /// mark) widens it further (`SlotGrid`).
  static let leastWidth: CGFloat = 104
  @ScaledMetric(relativeTo: .caption) private var least = Self.leastWidth
  /// Height of a tile, so free and taken tiles line up, in points.
  static let tileHeight: CGFloat = 74
  /// Symbol after a confirmed stop.
  static let confirmedSymbol = "checkmark"
  /// Symbol after a stop a silent bot last saw working.
  static let oldSymbol = "clock"

  private var free: Int { max(0, limit - positions.count - entries.count) }

  var body: some View {
    SlotGrid(most: Self.columns, least: least, spacing: Tokens.Space.s) {
      ForEach(positions) { row in
        taken(row)
      }
      ForEach(entries) { row in
        pending(row)
      }
      ForEach(0..<free, id: \.self) { _ in
        freeTile
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text(L10n.Risk.slots(positions.count + entries.count, String(limit))))
  }

  /// Colours of a stop state: its tone (`StopState.tone`): green verified, amber pending, red missing.
  private func colors(_ state: StopState) -> (frame: Color, text: Color) {
    (state.tone.fill, state.tone.text)
  }

  private func taken(_ row: PositionRow) -> some View {
    let state = model.stopTone(row.position)
    let old = row.position.stop.state.isProtected && model.standingStatus == nil
    let title = model.stopTitle(row.position)
    let colors = colors(state)
    return tile(frame: colors.frame) {
      SymbolText(row.position.symbol)
        .font(Tokens.Typography.bodyMono.bold())
        .foregroundStyle(Palette.textPrimary)
      PartsText(L10n.Risk.slotSize(Format.quantity(row.quantity), Format.price(row.entry),
        Risk.plannedLoss(entry: row.entry, stop: row.stop, quantity: row.quantity).map(Money.usd) ?? Format.missing))
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
      // Without a stop price the line says the state ("No stop"), never a bare dash.
      HStack(spacing: Tokens.Space.xxs) {
        if let stop = row.stop {
          Text(L10n.Risk.slotStop(Format.price(stop))).fixedSize()
        } else {
          Text(verbatim: title)
        }
        if state.isProtected {
          Image(systemName: Self.confirmedSymbol).accessibilityHidden(true)
        } else if old {
          Image(systemName: Self.oldSymbol).accessibilityHidden(true)
        }
      }
      .font(Tokens.Typography.annotationBold)
      .foregroundStyle(colors.text)
    }
    // The state in words too, not only in colour: read by VoiceOver and shown on hover.
    .plainTip(title)
    .accessibilityElement(children: .combine)
    .accessibilityValue(Text(verbatim: title))
  }

  /// A slot a working entry holds: its symbol and label, framed in the entry's colour.
  private func pending(_ row: EntryRow) -> some View {
    tile(frame: EntryLook.color(row.phase)) {
      HStack(spacing: Tokens.Space.xs) {
        EntryDot(row.phase)
        SymbolText(row.symbol)
          .font(Tokens.Typography.bodyMono.bold())
          .foregroundStyle(Palette.textPrimary)
      }
      EntryBadge(row)
    }
    .accessibilityElement(children: .combine)
  }

  private var freeTile: some View {
    tile(frame: Palette.separatorStrong) {
      Text(L10n.Risk.freeSlot)
        .font(Tokens.Typography.bodyMono.bold())
        .foregroundStyle(Palette.textQuaternary)
    }
    .accessibilityElement(children: .combine)
  }

  private func tile(frame: Color, @ViewBuilder content: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      content()
    }
    .padding(Tokens.Space.s)
    .frame(maxWidth: .infinity, minHeight: Self.tileHeight, alignment: .topLeading)
    .background(Palette.surfaceSunken, in: .rect(cornerRadius: Tokens.Radius.medium))
    .overlay {
      RoundedRectangle(cornerRadius: Tokens.Radius.medium)
        .strokeBorder(frame, lineWidth: Tokens.Stroke.thin)
    }
  }
}

/// The trading session in New York time, as the design's compact card: the clock with whether
/// the regular session is open and its hours (GET /jobs), then the last entry and flatten times.
private struct SessionCard: View {
  @Environment(AppModel.self) private var model

  /// Width of the clock's side, in points; the session's hours may take more.
  static let clockWidth: CGFloat = 132
  /// Least width of the times beside the clock, in points: narrower, they go under it.
  static let figuresMinWidth: CGFloat = 180

  /// Today's regular session, when the bot reported it for today.
  private var session: SessionTimesV1? {
    model.jobs?.session.flatMap { $0.day == model.today ? $0 : nil }
  }

  var body: some View {
    Card(L10n.Risk.market) {
      // The clock beside the times; in a narrow card the times go under the clock rather than
      // being squeezed into slivers.
      ViewThatFits(in: .horizontal) {
        HStack(alignment: .top, spacing: Tokens.Space.m) {
          // Wider where the hours are ("abierta · 09:30–16:00"), so they never run over the divider;
          // without them the cause wraps in the clock's width.
          clock.frame(minWidth: Self.clockWidth, maxWidth: session == nil ? Self.clockWidth : nil, alignment: .leading)
            .fixedSize(horizontal: session != nil, vertical: false)
          if let settings = model.settings?.session {
            figures(settings)
              .frame(minWidth: Self.figuresMinWidth)
              .padding(.leading, Tokens.Space.m)
              .overlay(alignment: .leading) {
                Rectangle().fill(Palette.separator).frame(width: Tokens.Stroke.thin)
              }
          }
        }
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          clock
          if let settings = model.settings?.session {
            figures(settings)
          }
        }
      }
    }
    .task(id: model.endpoint) { await model.followJobs() }
  }

  /// The New York time and whether the session is open.
  private var clock: some View {
    TimelineView(.periodic(from: .now, by: Tokens.Motion.clockTickSeconds)) { context in
      let now = model.botTime(context.date)
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.xs) {
          Text(verbatim: Format.marketTime(now))
            .font(Tokens.Typography.metric)
            .monospacedDigit()
            .foregroundStyle(Palette.textPrimary)
          Text(L10n.Risk.timeZone)
            .font(Tokens.Typography.annotation)
            .foregroundStyle(Palette.textQuaternary)
        }
        .fixedSize()
        hours(now)
      }
    }
  }

  /// When the bot's last entry of the day is and when it sells everything, and half days.
  private func figures(_ settings: SessionSettings) -> some View {
    VStack(spacing: Tokens.Space.xs) {
      if let session {
        FigureRow(L10n.Risk.lastEntry, value: Format.marketMinute(session.lastEntryAt.date), stacks: true)
        FigureRow(L10n.Risk.flatten, value: Format.marketMinute(session.flattenAt.date), stacks: true)
      }
      FigureRow(L10n.Risk.halfDays, value: String(localized: settings.halfDaysEnabled ? L10n.Common.on : L10n.Common.off))
    }
  }

  /// "● open · 09:30–16:00", "● closed · …", or nothing while the session times are unread.
  @ViewBuilder private func hours(_ now: Date) -> some View {
    if let session {
      let open = now >= session.regularOpen.date && now < session.regularClose.date
      let span = Format.marketMinute(session.regularOpen.date) + Self.dash + Format.marketMinute(session.regularClose.date)
      HStack(spacing: Tokens.Space.xs) {
        // One pulse as the session opens or closes, still in between.
        PulseDot(open ? Palette.accent : Palette.textQuaternary, size: Tokens.Size.dotSmall, event: open)
        Text(open ? L10n.Risk.sessionOpen(span) : L10n.Risk.sessionClosed(span))
      }
      .font(Tokens.Typography.annotation)
      .foregroundStyle(open ? Palette.accentText : Palette.textQuaternary)
      .fixedSize()
    } else if let cause = model.jobs?.sessionCauseText {
      Text(verbatim: cause)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
    }
  }

  /// Between the session's opening and closing times.
  static let dash = "\u{2013}"
}

/// The broker account at the bot's last read, as the design's list (MacRisk v134): the account kind
/// and the read's time, equity big, three balances, the other balances and the broker's positions
/// one click away, then the orders open at the broker (its stops) and today's fills. The broker is
/// the source of truth; whether it matches the bot's records is on the broker check. Balances are
/// display only: the bot's limits are its settings, never these numbers.
private struct AccountCard: View {
  @Environment(AppModel.self) private var model

  /// The design's equity figure: larger than the other balances.
  static let equityFont = Font.system(.title3, design: .monospaced, weight: .bold)

  var body: some View {
    // The account kind sits under the title, not beside it: beside it the title gets cut.
    Card(L10n.Risk.account, tint: tint, trailing: {
      if let account = model.account?.account {
        Text(verbatim: [account.accountLabel, String(localized: L10n.Risk.readAt(
          Format.marketTime((account.balanceReadAt ?? account.readAt).date)))].compactMap { $0 }
          .joined(separator: Format.itemSeparator))
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textQuaternary)
          .plainTip(L10n.Risk.accountKindHelp)
      }
    }, content: {
      if let response = model.account {
        content(response)
      } else if model.accountError != nil {
        ReadFailureNote(L10n.Risk.accountUnavailable, detail: nil, standsAlone: true)
      } else {
        Footnote(L10n.Risk.accountReading)
      }
    })
    // Keyed on the account, not the read: a new read of the same account moves nothing.
    .animation(Tokens.Motion.standard, value: model.account?.state)
  }

  private var tint: Color? {
    guard let response = model.account else { return nil }
    return response.account.matchesRecords && !response.stale ? nil : Palette.warning
  }

  private func content(_ response: AccountResponseV1) -> some View {
    let account = response.account
    return VStack(alignment: .leading, spacing: Tokens.Space.s) {
      if let b = account.balances {
        balance(L10n.Risk.equity, b.equityUsd, font: Self.equityFont)
        balance(L10n.Risk.cash, b.cashUsd, font: Self.figureFont)
        balance(L10n.Risk.buyingPower, b.buyingPowerUsd, font: Self.figureFont, color: Palette.accentText)
        balance(L10n.Risk.dayResult, b.dayPlUsd, font: Self.figureFont, signed: true)
      } else {
        balance(L10n.Risk.equity, nil, font: Self.equityFont)
        balance(L10n.Risk.buyingPower, nil, font: Self.figureFont)
        Footnote(L10n.Risk.balanceNote)
      }
      let unrealized = account.positions.compactMap { $0.unrealizedPlUsd?.value }
      // Links one under another, each with its hairline: no room between them.
      VStack(alignment: .leading, spacing: .zero) {
        if let more = account.balances.map(moreBalances) {
          FooterDetail(L10n.Risk.moreBalances, count: more.count, endsCard: false) {
            ForEach(more.indices, id: \.self) { FigureRow(more[$0].label, value: more[$0].value, color: more[$0].color) }
          }
        }
        FooterDetail(L10n.Risk.brokerPositions,
          summary: ([String(account.positions.count)] + (unrealized.isEmpty ? [] : [Money.signedUSD(unrealized.reduce(0, +))]))
            .joined(separator: Format.itemSeparator), endsCard: false) {
          if account.positions.isEmpty {
            empty
          }
          ForEach(account.positions, id: \.self) { positionRow($0) }
        }
      }
      SectionHeader(Text(L10n.Risk.brokerOrders)) { EmptyView() }
        .padding(.top, Tokens.Space.xs)
      if account.orders.isEmpty {
        empty
      }
      CappedList(account.orders, id: \.self, title: L10n.Risk.brokerOrders, order: .asSent,
        limit: Tokens.Lists.brokerRows, endsCard: false) { _, order in orderRow(order) }
      SectionHeader(Text(L10n.Risk.fillsToday)) { EmptyView() }
        .padding(.top, Tokens.Space.xs)
      if account.fills.isEmpty {
        // Not read yet is not none.
        nothing(account.fillsRead ? Text(L10n.Risk.none) : Text(verbatim: Format.missing))
      }
      // The latest fills, then "Show all N ›" on the card's bottom edge: the list grows all day.
      CappedList(account.fillsLatestFirst, id: \.self, title: L10n.Risk.fillsToday) { _, fill in fillRow(fill) }
    }
  }

  /// The balances behind "More balances ›": label, value and its colour.
  private func moreBalances(_ b: AccountBalances) -> [(label: LocalizedStringResource, value: String, color: Color)] {
    [
      (L10n.Risk.overnightBuyingPower, Money.usd(b.overnightBuyingPowerUsd.value), Palette.textSecondary),
      (L10n.Risk.positionsValue, Money.usd(b.positionsValueUsd.value), Palette.textSecondary),
      (L10n.Risk.unrealized, Money.signedUSD(b.unrealizedPlUsd.value), Palette.result(b.unrealizedPlUsd.value)),
      (L10n.Risk.dayTradesLeft, b.dayTradesLeft.map { String($0) } ?? String(localized: L10n.Risk.noLimit),
        Palette.textSecondary),
      (L10n.Risk.marginCalls, String(localized: L10n.Risk.marginValue(String(b.marginCalls),
        Money.usd(b.maintenanceMarginUsd.value))), b.marginCalls > 0 ? Palette.warningText : Palette.textSecondary),
    ]
  }

  /// A broker row's two halves on one line, or the second under the first where one line does not
  /// hold both whole. There the parts of a half that is wider than the card take more lines, each
  /// part whole (a time or "Stop loss" never breaks inside).
  private func brokerRow<Leading: View, Trailing: View>(
    @ViewBuilder _ leading: () -> Leading, @ViewBuilder trailing: () -> Trailing
  ) -> some View {
    let (leading, trailing) = (leading(), trailing())
    return ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Space.s) {
        leading
        Spacer()
        trailing
      }
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        ChipFlow(spacing: Tokens.Space.s) { leading }
        ChipFlow(spacing: Tokens.Space.s) { trailing }
          .frame(maxWidth: .infinity, alignment: .trailing)
      }
    }
    .font(Tokens.Typography.calloutMono)
  }

  /// A broker position: symbol, then quantity, average and last price, unrealized result.
  private func positionRow(_ position: AccountPositionV1) -> some View {
    brokerRow {
      SymbolText(position.symbol).fontWeight(.bold)
    } trailing: {
      Text(verbatim: position.quantity.grouped)
      Text(verbatim: position.avgPrice.map { Money.price($0.value) } ?? Format.missing)
        .foregroundStyle(Palette.textTertiary)
      Text(verbatim: position.lastPrice.map { Money.price($0.value) } ?? Format.missing)
      Text(verbatim: position.unrealizedPlUsd.map { Money.signedUSD($0.value) } ?? Format.missing)
        .foregroundStyle(position.unrealizedPlUsd.map { Palette.result($0.value) } ?? Palette.textQuaternary)
    }
  }

  /// An open order at the broker: symbol, side, type, quantity, then its price and status.
  private func orderRow(_ order: AccountOrderV1) -> some View {
    brokerRow {
      SymbolText(order.symbol).fontWeight(.bold)
      Text(verbatim: ApiText.orderSide(order.side))
      Text(verbatim: ApiText.orderType(order.type))
      Text(verbatim: order.quantity.grouped)
    } trailing: {
      if let price = order.stopPrice ?? order.limitPrice {
        Text(verbatim: Money.price(price.value))
      }
      Badge(verbatim: ApiText.orderStatus(order.status), color: Palette.profitText)
      if !order.ours {
        Badge(L10n.Risk.notOurs, color: Palette.warningText)
      }
    }
  }

  /// A fill: its time, symbol, side, type and quantity, then its price at its tick (two decimals
  /// from $1, four below; the exact fill stays in the records) and its fees.
  private func fillRow(_ fill: AccountFillV1) -> some View {
    brokerRow {
      Text(verbatim: Format.marketTime(fill.filledAt?.date))
        .foregroundStyle(Palette.textTertiary)
      SymbolText(fill.symbol).fontWeight(.bold)
      Text(verbatim: ApiText.orderSide(fill.side))
      Text(verbatim: ApiText.orderType(fill.type))
      Text(verbatim: fill.quantity.grouped)
    } trailing: {
      Text(verbatim: (fill.exactPrice ?? fill.price).map { Money.price($0.value) } ?? Format.missing)
      Text(verbatim: fill.feesUsd.map { Money.usd($0.value) } ?? Format.missing)
        .foregroundStyle(Palette.warningText)
      if !fill.ours {
        Badge(L10n.Risk.notOurs, color: Palette.warningText)
      }
    }
  }

  private var empty: some View { nothing(Text(L10n.Risk.none)) }

  private func nothing(_ words: Text) -> some View {
    words
      .font(Tokens.Typography.callout)
      .foregroundStyle(Palette.textQuaternary)
  }

  /// The other balance figures: one size below equity.
  static let figureFont = Tokens.Typography.bodyMono.bold()

  /// A balance row with a hairline below, as the design draws them. `signed`: a result, shown
  /// with its sign and coloured as a gain or a loss.
  private func balance(
    _ label: LocalizedStringResource, _ value: DecimalString?, font: Font, color: Color = Palette.textPrimary,
    signed: Bool = false
  ) -> some View {
    HStack(alignment: .firstTextBaseline) {
      Text(label)
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textTertiary)
      Spacer()
      Group {
        if let value {
          // Counts up as it appears and on to each new balance the broker reports.
          CountingText(NSDecimalNumber(decimal: value.value).doubleValue) {
            signed ? Money.signedUSD(Decimal($0)) : Money.usd(Decimal($0))
          }
        } else {
          Text(verbatim: Format.missing)
        }
      }
      .font(font)
      .foregroundStyle(value.map { signed ? Palette.result($0.value) : color } ?? Palette.textQuaternary)
    }
    .padding(.vertical, Tokens.Space.xxs)
    .overlay(alignment: .bottom) {
      Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.thin)
    }
  }
}

#if DEBUG
#Preview {
  RiskView()
    .environment(PreviewAPI.model())
    .frame(width: PreviewAPI.windowWidth, height: PreviewAPI.windowHeight)
}
#endif

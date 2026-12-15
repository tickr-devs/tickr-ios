import Foundation

// The iPhone Live Activity of a trading day (docs/api.md, "Live Activity"): the bot starts,
// updates and ends it by push; the app starts one itself only when it opens with none on the
// phone while the bot has one live (GET /live-activity), with the content the bot last pushed.
// One definition for the app (which reports the activity's push tokens) and the widget extension
// (which draws it). The
// ActivityKit conformance is in LiveActivity+ActivityKit.swift.

/// The activity's attributes: none. The bot's push names this type (`attributes-type`, config
/// `[live_activity] attributes_type`), so its name never changes.
public struct TickrActivityAttributes: Codable, Hashable, Sendable {
  public init() {}

  /// What the bot pushes as `content-state` (docs/api.md): snake_case keys, every key present.
  /// A state this app does not know fails to decode, so the activity keeps what it showed rather
  /// than guess.
  public struct ContentState: Codable, Hashable, Sendable {
    public let state: LiveActivityState
    /// The day's result as the apps show it, in cents.
    public let dayPnlCents: Int
    public let positions: [ActivityPosition]
    /// Unix seconds of the last broker read with every stop verified; nil before the first.
    public let stopsConfirmedAt: Int?
    /// Paused: the entry block's cause; alarm: the unprotected fence's reason code.
    public let reasonCode: String?
    /// Alarm: the first position whose stop is not verified.
    public let alarmSymbol: String?
    /// Unix seconds the bot wrote its last status the watchdog read fresh; nil from a bot that
    /// does not send it yet.
    public let statusAt: Int?
    /// The silent bot's footnote as the bot's watchdog decided it (`bot_silent` only, else nil):
    /// every stop at the broker in the regular session, or none there. Nil from an older bot.
    public let silentStopsSent: SilentStopsV1?
    /// Unix seconds the bot sent this push, and when its next push is due: the card counts down
    /// between them ("Refresh 0:13"). Nil from a bot that does not send them yet.
    public let pushedAt: Int?
    public let refreshAt: Int?
    /// Shown only, never pushed: iOS marked the activity stale (no push came before the stale date
    /// the bot sets), which Apple's coalescing of low-priority pushes causes as well as a silent
    /// server. The rows are as last pushed and the look is calm; only the bot's own `bot_silent`
    /// push is the alarm.
    public let waiting: Bool

    /// The activity's own reason codes (contract/codes.json `live_activity_reasons`): the bot has
    /// written no fresh status for longer than the watchdog's measure of a bot that is down, and
    /// the first answer after it.
    public static let botSilent = "bot_silent"
    public static let botAnswering = "bot_answering"

    enum CodingKeys: String, CodingKey {
      case state, positions
      case dayPnlCents = "day_pnl_cents"
      case stopsConfirmedAt = "stops_confirmed_at"
      case reasonCode = "reason_code"
      case alarmSymbol = "alarm_symbol"
      case statusAt = "status_at"
      case silentStopsSent = "silent_stops"
      case pushedAt = "pushed_at"
      case refreshAt = "refresh_at"
    }

    public init(
      state: LiveActivityState, dayPnlCents: Int, positions: [ActivityPosition], stopsConfirmedAt: Int?,
      reasonCode: String?, alarmSymbol: String?, statusAt: Int? = nil, silentStopsSent: SilentStopsV1? = nil,
      pushedAt: Int? = nil, refreshAt: Int? = nil, waiting: Bool = false
    ) {
      self.state = state
      self.dayPnlCents = dayPnlCents
      self.positions = positions
      self.stopsConfirmedAt = stopsConfirmedAt
      self.reasonCode = reasonCode
      self.alarmSymbol = alarmSymbol
      self.statusAt = statusAt
      self.silentStopsSent = silentStopsSent
      self.pushedAt = pushedAt
      self.refreshAt = refreshAt
      self.waiting = waiting
    }

    public init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      state = try c.decode(LiveActivityState.self, forKey: .state)
      dayPnlCents = try c.decode(Int.self, forKey: .dayPnlCents)
      positions = try c.decode([ActivityPosition].self, forKey: .positions)
      stopsConfirmedAt = try c.decodeNullable(Int.self, forKey: .stopsConfirmedAt)
      reasonCode = try c.decodeNullable(String.self, forKey: .reasonCode)
      alarmSymbol = try c.decodeNullable(String.self, forKey: .alarmSymbol)
      statusAt = try c.decodeIfPresent(Int.self, forKey: .statusAt)
      silentStopsSent = try c.decodeIfPresent(SilentStopsV1.self, forKey: .silentStopsSent)
      pushedAt = try c.decodeIfPresent(Int.self, forKey: .pushedAt)
      refreshAt = try c.decodeIfPresent(Int.self, forKey: .refreshAt)
      waiting = false
    }

    public func encode(to encoder: Encoder) throws {
      var c = encoder.container(keyedBy: CodingKeys.self)
      try c.encode(state, forKey: .state)
      try c.encode(dayPnlCents, forKey: .dayPnlCents)
      try c.encode(positions, forKey: .positions)
      try c.encodeNullable(stopsConfirmedAt, forKey: .stopsConfirmedAt)
      try c.encodeNullable(reasonCode, forKey: .reasonCode)
      try c.encodeNullable(alarmSymbol, forKey: .alarmSymbol)
      try c.encodeNullable(statusAt, forKey: .statusAt)
      try c.encodeNullable(silentStopsSent, forKey: .silentStopsSent)
      try c.encodeNullable(pushedAt, forKey: .pushedAt)
      try c.encodeNullable(refreshAt, forKey: .refreshAt)
    }

    /// The day's result in dollars.
    public var dayResult: Decimal { ActivityPosition.dollars(cents: dayPnlCents) }

    /// When the broker last confirmed every stop.
    public var stopsConfirmed: Date? {
      stopsConfirmedAt.map { Date(timeIntervalSince1970: TimeInterval($0)) }
    }

    /// When the bot last wrote a fresh status.
    public var statusTime: Date? {
      statusAt.map { Date(timeIntervalSince1970: TimeInterval($0)) }
    }

    /// The countdown to the bot's next push, from this push's time: nil without both times or
    /// when the next is not after this one.
    public var refreshWindow: ClosedRange<Date>? {
      guard let pushedAt, let refreshAt, refreshAt > pushedAt else { return nil }
      return Date(timeIntervalSince1970: TimeInterval(pushedAt))...Date(timeIntervalSince1970: TimeInterval(refreshAt))
    }

    /// The longest age the activity's counting timer shows, in seconds: 59:59, the most its fixed
    /// width holds. The timer holds there, so the activity must be stale by then.
    public static let maxAge: TimeInterval = 3599

    /// The latest stale date an activity showing this content may have: the moment its age would
    /// pass `maxAge`, after which a held timer would no longer be true. Nil without a status time
    /// (no age is shown). The bot's pushes set an earlier one of their own.
    public var latestStaleDate: Date? {
      statusTime.map { $0.addingTimeInterval(Self.maxAge) }
    }

    /// The content a card the person swiped away may start again with at `now`: the newest of
    /// `listed` (the content of each activity iOS lists, and whether it ended) and `stored` (the
    /// copy the phone kept). An ended activity's content never counts: the bot or the app ended
    /// it, and only a swipe skips the end. Nil when the newest is older than the card can show
    /// (`latestStaleDate`) or has no status time.
    public static func restorable(listed: [(ended: Bool, content: Self)], stored: Self?, at now: Date) -> Self? {
      let live = listed.filter { !$0.ended }.map(\.content) + [stored].compactMap { $0 }
      let newest = live.max { ($0.statusAt ?? .min) < ($1.statusAt ?? .min) }
      guard let newest, let stale = newest.latestStaleDate, stale > now else { return nil }
      return newest
    }

    /// Which of the activities iOS lists (`listed`: whether each ended, and its content) the
    /// phone keeps when it shows more than one: the live one with the newest push (`pushedAt`,
    /// else `statusAt`), the last listed on a tie. The bot pushes to one update token per phone,
    /// so only the newest is still updated; any other is frozen and goes. Nil when none is live.
    public static func keeper(of listed: [(ended: Bool, content: Self)]) -> Int? {
      var kept: Int?
      for index in listed.indices where !listed[index].ended {
        if let current = kept, listed[current].content.freshness > listed[index].content.freshness { continue }
        kept = index
      }
      return kept
    }

    /// When the bot last pushed this content, else when its status was written; the oldest
    /// possible without either.
    private var freshness: Int { pushedAt ?? statusAt ?? .min }

    /// The alarm of a bot that writes no fresh status: the rows are as last pushed.
    public var isSilent: Bool { state == .alarm && reasonCode == Self.botSilent }

    /// The first update after a silence, with the bot calm again.
    public var isAnswering: Bool { state == .open && reasonCode == Self.botAnswering }

    /// The content as shown: once iOS marked the activity stale, an open, paused or flat day
    /// waits for the next update with the rows as last pushed (`waiting`), never the silent bot's
    /// alarm, since a late push is not a silent bot; "bot working" shows on a fresh push only. An
    /// alarm keeps its look (it is the last thing the bot said).
    public func shown(stale: Bool) -> Self {
      guard stale, state != .alarm, !waiting else { return self }
      return Self(
        state: state, dayPnlCents: dayPnlCents, positions: positions, stopsConfirmedAt: stopsConfirmedAt,
        reasonCode: reasonCode, alarmSymbol: alarmSymbol, statusAt: statusAt, silentStopsSent: silentStopsSent,
        waiting: true)
    }

    /// Whether `position` needs a look: the alarm's position, one without a stop, or, while the
    /// bot is silent, one whose stop the broker had not confirmed (board PSilentFoot case c).
    public func unprotected(_ position: ActivityPosition) -> Bool {
      position.stop == nil || (isSilent && position.stopVerified != true)
        || (state == .alarm && position.symbol == alarmSymbol)
    }

    /// Every open position, most urgent first: the alarm's position, then the others that need
    /// a look, then the rest from the one nearest its stop (lowest `progress`; without one, last,
    /// in the bot's order).
    public var rankedPositions: [ActivityPosition] {
      let alarm = positions.filter { state == .alarm && $0.symbol == alarmSymbol }
      let others = positions.filter { unprotected($0) && !alarm.contains($0) }
      let rest = positions.filter { !unprotected($0) }.enumerated().sorted { lhs, rhs in
        switch (lhs.element.progress, rhs.element.progress) {
        case let (left?, right?) where left != right: left < right
        case (_?, nil): true
        case (nil, _?): false
        default: lhs.offset < rhs.offset
        }
      }.map(\.element)
      return alarm + others + rest
    }

    /// The rows the activity has room for (board PLiveText, rule R4): at most `limit` of
    /// `rankedPositions`, most urgent first.
    public func shownPositions(limit: Int) -> [ActivityPosition] {
      Array(rankedPositions.prefix(limit))
    }

    /// What the silent bot's footnote says (board PSilentFoot), as the bot's watchdog decided it
    /// (`silent_stops`): nil while the bot is not silent, or from an older bot that sends none.
    /// The app decides nothing by the clock.
    public var silentStops: SilentStopsV1? { isSilent ? silentStopsSent : nil }

    /// Why entries are paused, in the person's language: a cause this app does not know reads as
    /// "Other reason" (and goes to the diagnostics log); nil when the bot sent none.
    public var pauseReason: String? {
      reasonCode.map { ApiText.blockCause($0) ?? ApiText.otherReason($0) }
    }
  }
}

/// What the activity says about the bot: open with every stop verified, entries paused, a stop
/// not verified (the one alarm), or flat (no position open).
public enum LiveActivityState: String, FallbackDecodable, Codable, Sendable, CaseIterable {
  case open, paused, alarm, flat

  /// A value newer than the app reads as `alarm`.
  public static let fallback = Self.alarm
}

/// One open position on the activity. Prices are the bot's decimal strings; `target` is always
/// nil until the bot has a profit target. A decoded price is encoded again exactly as the bot
/// wrote it ("11.90"), so the content the app starts a card with is the bot's own; two positions
/// are equal when their values are, whatever the text.
public struct ActivityPosition: Codable, Hashable, Sendable {
  public let symbol: String
  /// The broker's last price; nil while its account read lacks it or is stale.
  public let last: Decimal?
  /// The stop's price; nil without a stop.
  public let stop: Decimal?
  public let target: Decimal?
  /// The broker's unrealized result, in cents; nil with `last`.
  public let unrealizedCents: Int?
  /// Whether the broker showed the stop working when the bot last read it; nil from a bot that
  /// does not send it, which never counts as working.
  public let stopVerified: Bool?
  /// Whether the bot itself watched the stop when it last read it (outside the regular session,
  /// where the broker takes no stop that acts); nil from a bot that does not send it.
  public let stopWatched: Bool?
  /// The prices' text as decoded (nil for one built in code, written as `Decimal` writes it).
  private var wire: [String: String] = [:]

  enum CodingKeys: String, CodingKey {
    case symbol, last, stop, target
    case unrealizedCents = "unrealized_cents"
    case stopVerified = "stop_verified"
    case stopWatched = "stop_watched"
  }

  public init(
    symbol: String, last: Decimal?, stop: Decimal?, target: Decimal?, unrealizedCents: Int?,
    stopVerified: Bool? = nil, stopWatched: Bool? = nil
  ) {
    self.symbol = symbol
    self.last = last
    self.stop = stop
    self.target = target
    self.unrealizedCents = unrealizedCents
    self.stopVerified = stopVerified
    self.stopWatched = stopWatched
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    symbol = try c.decode(String.self, forKey: .symbol)
    let prices: [(CodingKeys, DecimalString?)] = try [CodingKeys.last, .stop, .target].map {
      ($0, try c.decodeNullable(DecimalString.self, forKey: $0))
    }
    last = prices[0].1?.value
    stop = prices[1].1?.value
    target = prices[2].1?.value
    for (key, price) in prices {
      if let price { wire[key.stringValue] = price.text }
    }
    unrealizedCents = try c.decodeNullable(Int.self, forKey: .unrealizedCents)
    stopVerified = try c.decodeIfPresent(Bool.self, forKey: .stopVerified)
    stopWatched = try c.decodeIfPresent(Bool.self, forKey: .stopWatched)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(symbol, forKey: .symbol)
    for (key, price) in [(CodingKeys.last, last), (.stop, stop), (.target, target)] {
      try c.encodeNullable(price.map { wire[key.stringValue] ?? Self.text($0) }, forKey: key)
    }
    try c.encodeNullable(unrealizedCents, forKey: .unrealizedCents)
    try c.encodeIfPresent(stopVerified, forKey: .stopVerified)
    try c.encodeIfPresent(stopWatched, forKey: .stopWatched)
  }

  public static func == (lhs: Self, rhs: Self) -> Bool {
    lhs.symbol == rhs.symbol && lhs.last == rhs.last && lhs.stop == rhs.stop && lhs.target == rhs.target
      && lhs.unrealizedCents == rhs.unrealizedCents && lhs.stopVerified == rhs.stopVerified
      && lhs.stopWatched == rhs.stopWatched
  }

  public func hash(into hasher: inout Hasher) {
    hasher.combine(symbol)
    hasher.combine(last)
    hasher.combine(stop)
    hasher.combine(target)
    hasher.combine(unrealizedCents)
    hasher.combine(stopVerified)
    hasher.combine(stopWatched)
  }

  /// The unrealized result in dollars.
  public var unrealized: Decimal? { unrealizedCents.map(Self.dollars(cents:)) }

  /// Whether its row draws the bar from the stop to the target, which takes the place of the
  /// stop's price: a stop below a target.
  public var showsBar: Bool {
    guard let stop, let target else { return false }
    return target > stop
  }

  /// Where `last` sits between the stop (0) and the target (1), kept within the bar; nil without
  /// all three prices or with a target not above the stop.
  public var progress: Double? {
    guard let last, let stop, let target, target > stop else { return nil }
    let share = (last - stop) / (target - stop)
    return min(max(NSDecimalNumber(decimal: share).doubleValue, 0), 1)
  }

  /// Cents in a dollar.
  static let centsPerDollar: Decimal = 100

  static func dollars(cents: Int) -> Decimal { Decimal(cents) / centsPerDollar }

  /// A price as the bot writes it ("12.48"): Decimal's own text, the same in every locale.
  static func text(_ price: Decimal) -> String { price.description }
}

/// What the bot's watchdog says of the silent bot's stops (`silent_stops`): every position's stop
/// verified at the broker while the regular session is open, or not.
public enum SilentStopsV1: String, FallbackDecodable, Codable, Hashable, Sendable {
  case broker
  case noBroker = "none"

  /// A value newer than the app reads as `noBroker`.
  public static let fallback = Self.noBroker
}

/// GET /live-activity: the Live Activity the bot last pushed; `content` only while one is live.
public struct LiveActivityV1: Codable, Hashable, Sendable {
  public let active: Bool
  public let content: TickrActivityAttributes.ContentState?
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case active, content
    case apiVersion = "api_version"
  }

  public init(active: Bool, content: TickrActivityAttributes.ContentState?, apiVersion: Int) {
    self.active = active
    self.content = content
    self.apiVersion = apiVersion
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    active = try c.decode(Bool.self, forKey: .active)
    content = try c.decodeNullable(TickrActivityAttributes.ContentState.self, forKey: .content)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    if content != nil { try Self.requireKeys(in: c) }
  }

  /// The schema requires `status_at` and each position's `stop_verified`. The content state
  /// reads them leniently (a card pushed by an older bot has neither), so this document, which
  /// starts a card, is refused without them instead.
  private static func requireKeys(in c: KeyedDecodingContainer<CodingKeys>) throws {
    typealias State = TickrActivityAttributes.ContentState
    let content = try c.nestedContainer(keyedBy: State.CodingKeys.self, forKey: .content)
    _ = try content.decodeNullable(Int.self, forKey: .statusAt)
    var positions = try content.nestedUnkeyedContainer(forKey: .positions)
    while !positions.isAtEnd {
      let position = try positions.nestedContainer(keyedBy: ActivityPosition.CodingKeys.self)
      _ = try position.decode(Bool.self, forKey: .stopVerified)
    }
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(active, forKey: .active)
    try c.encodeNullable(content, forKey: .content)
    try c.encode(apiVersion, forKey: .apiVersion)
  }

  /// The content to start a card with: the bot's while one is live, else nil.
  public var shown: TickrActivityAttributes.ContentState? { active ? content : nil }
}

import Foundation

/// Open positions the bot is not watching, and why: nothing closes them at the session's end, so
/// the apps keep saying so.
public struct Unattended: Equatable, Sendable {
  public enum Reason: Equatable, Sendable {
    /// The bot reported itself stopped.
    case stopped
    /// The bot's status went stale: it may have crashed.
    case silent
    /// The bot reports a state this app does not know (a newer bot): it may not be trading, so
    /// the positions count as unattended until the app is updated.
    case unknown
  }

  public let reason: Reason
  public let count: Int

  public init(reason: Reason, count: Int) {
    self.reason = reason
    self.count = count
  }

  /// The positions of `response` with no running bot behind them: the bot reported itself stopped
  /// (stop-bot from any device, a graceful shutdown), its status went stale (a crash leaves the
  /// last status saying "running"), or its state is unknown to this app. A stop outranks the
  /// staleness every stopped bot's status soon has. nil while a fresh status shows it running, or
  /// it holds nothing.
  public static func make(_ response: StatusResponseV1?) -> Unattended? {
    guard let response, let status = response.status, !status.positions.isEmpty else { return nil }
    let count = status.positions.count
    if status.botState == .stopped { return Unattended(reason: .stopped, count: count) }
    if response.stale { return Unattended(reason: .silent, count: count) }
    if status.botState == .other { return Unattended(reason: .unknown, count: count) }
    return nil
  }
}

extension Headline {
  /// The headline of a bot that is down (iPhone, board PUnattended): with positions open, stopped,
  /// silent or in an unknown state, since when and how many; without them, stopped earlier today.
  /// nil when the status says otherwise, and where `make` speaks: a flat bot at rest by its
  /// schedule or stopped on an earlier day, and two alarms a calm "stopped" must not hide, a run
  /// that was due after the stop and did not start, and a position the stopped bot left without a
  /// verified stop.
  public static func botDown(response: StatusResponseV1?, run: BotRun?, now: Date) -> Headline? {
    guard let response, let status = response.status else { return nil }
    if status.botState == .stopped {
      guard !response.silent, status.positions.allSatisfy(status.isCovered) else { return nil }
    }
    let start = sinceText(status.downSince, now: now)
    guard let unattended = Unattended.make(response) else {
      guard status.positions.isEmpty, status.botState == .stopped, run?.calm != true,
        WireDate(newYorkDateOf: status.downSince) == WireDate(newYorkDateOf: now) else { return nil }
      // Entry orders a stopped bot left working are said in place of "no open position".
      let holds = status.workingEntries.isEmpty ? String(localized: L10n.unattendedNone) : detail(status)
      return Headline(text: String(localized: StopText.stopped), severity: .attention,
        detail: String(localized: L10n.headlineWithEntries(start, holds)), saysEntryBlock: true, botDown: true)
    }
    let open = String(localized: L10n.unattendedOpen(unattended.count))
    let sinceOpen = String(localized: L10n.headlineWithEntries(start, open))
    switch unattended.reason {
    case .stopped:
      return Headline(text: String(localized: StopText.stopped), severity: .attention, detail: sinceOpen,
        saysEntryBlock: true, botDown: true)
    case .silent:
      return Headline(text: String(localized: L10n.botNotAnswering), severity: .alarm, pulse: .stale,
        detail: sinceOpen, saysEntryBlock: true, botDown: true)
    case .unknown:
      return Headline(text: String(localized: L10n.unattendedUnknown), severity: .alarm, detail: open)
    }
  }

  /// "Since 10:48 ET", with the day when it is not today's.
  private static func sinceText(_ date: Date, now: Date) -> String {
    let time = ClockText.minutes(date)
    guard WireDate(newYorkDateOf: date) != WireDate(newYorkDateOf: now) else {
      return String(localized: L10n.unattendedSince(time))
    }
    return String(localized: L10n.unattendedSinceDay(WireDate.dayText(date), time))
  }
}

extension StatusResponseV1 {
  /// The bot stopped, went silent or has no status: the live prices and minutes come from its own
  /// stream, so none arrives, with or without a position open.
  public var pricesStand: Bool {
    guard let status else { return true }
    return stale || status.botState == .stopped
  }
}

extension StatusV1 {
  /// Since when a bot that is down is so: its stop step's start once it stopped, else when it
  /// wrote its last status.
  var downSince: Date {
    let stop = stopProgress.flatMap { $0.step == .stopped ? $0.since.date : nil }
    return botState == .stopped ? stop ?? writtenAt.date : writtenAt.date
  }
}

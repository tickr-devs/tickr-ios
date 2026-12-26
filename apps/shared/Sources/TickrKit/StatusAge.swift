import Foundation

/// How far the bot's last status can be trusted for a number that must be of now, such as the room
/// left today.
public enum StatusAge: Equatable, Sendable {
  /// The newest read brought a status that still stands.
  case current
  /// The status is old and that is expected: the bot is off by its schedule, or said it stopped.
  case resting(Date)
  /// The status is old though the bot should answer, or the newest read failed.
  case silent(Date)

  /// The age of `response`'s status; nil when it carries none. `offBySchedule`: the bot's run has it
  /// off or starting (`BotRun.calm`).
  public static func of(_ response: StatusResponseV1?, readFailed: Bool, offBySchedule: Bool) -> StatusAge? {
    guard let response, let written = response.status?.writtenAt.date else { return nil }
    if readFailed { return .silent(written) }
    guard response.stale else { return .current }
    return offBySchedule || response.restsStopped ? .resting(written) : .silent(written)
  }

  /// When a status that no longer stands was written; nil while it stands.
  public var writtenAt: Date? {
    switch self {
    case .current: nil
    case let .resting(date), let .silent(date): date
    }
  }

  /// The silence is not expected: the words about it take the warning colour.
  public var warns: Bool {
    if case .silent = self { true } else { false }
  }

  /// "at 15:03:09 ET", with the day when it was not written `today`; nil while the status stands.
  public func words(today: WireDate) -> LocalizedStringResource? {
    guard let writtenAt else { return nil }
    let time = ClockText.seconds(writtenAt)
    guard WireDate(newYorkDateOf: writtenAt) != today else { return L10n.statusWrittenAt(time) }
    return L10n.statusWrittenOn(WireDate.dayText(writtenAt), time)
  }
}

extension L10n {
  /// When an old status was written; argument: the New York time ("15:03:09").
  static func statusWrittenAt(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.status.writtenAt", defaultValue: "at \(time) ET", bundle: bundle)
  }
  /// The same on an earlier day; arguments: the day ("Thu Dec 24") and the New York time.
  static func statusWrittenOn(_ day: String, _ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.status.writtenOn", defaultValue: "\(day) at \(time) ET", bundle: bundle)
  }
}

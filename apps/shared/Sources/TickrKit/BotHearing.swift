import Foundation

/// What the app knows of the bot now, from its last status and the newest read.
public enum BotHearing: Equatable, Sendable {
  /// The newest read brought a current status.
  case current
  /// Nothing current is heard, and that is expected: the bot said it stopped, or is off by its schedule.
  case resting
  /// The bot should answer and does not.
  case silent
  /// The newest read failed, so the last status, though not old yet, may no longer hold.
  case linkLost

  /// Whether the age of the bot's last broker read says anything: a bot at rest reads no broker, and
  /// without a connection the app cannot know its reads.
  public var judgesReads: Bool { self == .current || self == .silent }

  /// Whether the last comparison with the broker still says all there is to say: a bot at rest compares
  /// nothing, so its last one holds, connected or not; a bot that should answer and is not heard may
  /// have found a difference since.
  public var holdsLastCheck: Bool { self == .current || self == .resting }
}

extension StatusResponseV1 {
  /// `readFailed`: the newest read failed; `offBySchedule`: the bot's run has it off or starting
  /// (`BotRun.calm`).
  public func hearing(readFailed: Bool, offBySchedule: Bool) -> BotHearing {
    if stale || readFailed, offBySchedule || restsStopped { return .resting }
    if silent { return .silent }
    return readFailed ? .linkLost : .current
  }
}

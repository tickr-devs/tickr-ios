import Foundation

/// What `restore` does with the bot's answer, once the app read `GET /live-activity`.
public enum LiveActivityRestoreStep: Equatable, Sendable {
  /// Start a card on the bot's channel; once it started, end the one started from kept content.
  case restart
  /// Bring the card started from kept content to the bot's answer (its content, or its end).
  case correct
  /// Start a card on the bot's answer: none started from kept content.
  case start
  /// Nothing to do.
  case none

  /// The step for the card started from kept content (`started`: nil when none was started,
  /// else the channel it asked for, itself nil when it asked for none), the bot's channel for this build's environment `bot`,
  /// whether the bot shows a card (`shown`), whether the app is in front (`front`, iOS starts a
  /// card only then) and whether the phone already shows one (`showing`). A card restarts only
  /// when the channel the bot pushes to is not the one it asked for: a channel iOS refused
  /// (the card fell back to its update token) is not asked for again.
  public static func after(started: String??, bot: String?, shown: Bool, front: Bool, showing: Bool) -> Self {
    if case .some(let requested) = started {
      return requested != bot && shown && front ? .restart : .correct
    }
    return shown && front && !showing ? .start : .none
  }
}

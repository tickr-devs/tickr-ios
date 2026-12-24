import Foundation
import Observation

/// A press that sent nothing and that the window's notice explains (button library, board
/// HoldRefuse): a hold held to its end whose commands' destination changed meanwhile (the demo day
/// and the bot) or was never set by its window, or a press a small card did not count. The card
/// shows the refusal itself; the notice says why.
public struct HoldRefusal: Identifiable, Equatable, Sendable {
  public enum Cause: Sendable, Equatable {
    /// The commands went elsewhere when the hold ended than when it began.
    case switched
    /// The card's window never set where its commands go: an app fault, never a guess.
    case unwired
    /// The press did not count, on a small card with no line of its own to say so.
    case missed(PressMiss)
  }

  public let id = UUID()
  public let cause: Cause

  public init(_ cause: Cause) {
    self.cause = cause
  }
}

/// Why a command's button did not count a press.
public enum PressMiss: Hashable, Sendable {
  /// The buttons had just moved, or another one had just been held there: a tap, or a hold.
  case movedTap, movedHold
  /// The button takes a short tap only (Leave open, right after the hold on Stop).
  case long
}

/// The latest press the window's notice explains (`Container.holdRefusals`): every card reports its
/// refused holds here, and a small card its presses that did not count, so a window that cannot say
/// it still has it said by the main window.
@MainActor
@Observable
public final class HoldRefusals {
  /// The refusal the notice shows; nil once it went.
  public private(set) var shown: HoldRefusal?

  public init() {}

  public func report(_ cause: HoldRefusal.Cause) {
    shown = HoldRefusal(cause)
  }

  /// The notice of `refusal` went (its time ran out, or it was dismissed); a newer one stays.
  public func dismiss(_ refusal: HoldRefusal) {
    if shown?.id == refusal.id { shown = nil }
  }
}

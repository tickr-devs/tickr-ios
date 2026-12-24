import Foundation
import Observation

/// A hold card held to its end that sent nothing (button library, board HoldRefuse): the
/// destination of its commands changed during the hold (the demo day and the bot), or its window
/// never said where they go. The card shows the refusal itself; the window's notice says why.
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

/// The latest refused hold, for the window's notice (`Container.holdRefusals`): every card
/// reports here, so a window that cannot say it still has it said by the main window.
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

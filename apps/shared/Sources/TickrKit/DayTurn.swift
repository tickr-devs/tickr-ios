import Foundation

/// The turn of the trading day in New York, on the bot's clock. No read tells of it: without a link
/// nothing is read, and the date the screens show moves on all the same.
public enum DayTurn {
  /// The least wait before the clock is looked at again, in seconds: a wait that ended just short of
  /// midnight is followed by a short one, not by none.
  static let leastWait: TimeInterval = 1

  /// Seconds from `now` to the next midnight in New York.
  static func wait(from now: Date) -> TimeInterval {
    let next = WireDate.newYork.startOfDay(for: WireDate(newYorkDateOf: now).adding(days: 1).noonInNewYork)
    return max(next.timeIntervalSince(now), leastWait)
  }

  /// Calls `turned` at once, for a day that turned while nothing ran, and after each midnight, until
  /// cancelled or `turned` says that nobody listens any more (nil). It answers with the bot's time.
  @MainActor
  public static func follow(_ turned: @MainActor () -> Date?) async {
    while !Task.isCancelled, let now = turned() {
      try? await Task.sleep(for: .seconds(wait(from: now)))
    }
  }
}

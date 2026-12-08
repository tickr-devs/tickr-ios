import Foundation

/// The bot's clock as the device follows it, from the times the bot stamps on what it serves. A
/// stamp is never later than the bot's clock when it arrives, and one held up on its way (a busy
/// socket, a document read from the socket's store a while after it came) is earlier still. So
/// the offset is the largest of the last `windowSeconds`' stamps: a late stamp never turns the
/// clock back, and a change of the device's own clock is taken within the window. Stamps of an
/// earlier connection (another bot, or a demo day on a clock of its own) are forgotten.
public struct BotClock: Sendable {
  /// How long a stamp counts, in seconds.
  public static let windowSeconds: TimeInterval = 60
  /// A change of the offset smaller than this (network delay) is not taken, in seconds, so views
  /// don't redraw for it.
  public static let toleranceSeconds: TimeInterval = 2

  private struct Stamp: Sendable {
    let at: Date
    let offset: TimeInterval
  }

  /// Seconds to add to the device's clock to read the bot's.
  public private(set) var offset: TimeInterval = 0
  private var stamps: [Stamp] = []
  private var source: Int?

  public init() {}

  /// Takes a stamp `servedAt` that arrived at `now` over connection `source`; true when the
  /// offset changed.
  @discardableResult
  public mutating func follow(servedAt: Date, now: Date, source: Int = .zero) -> Bool {
    if source != self.source {
      self.source = source
      stamps = []
    }
    stamps.append(Stamp(at: now, offset: servedAt.timeIntervalSince(now)))
    stamps.removeAll { now.timeIntervalSince($0.at) > Self.windowSeconds }
    guard let best = stamps.map(\.offset).max(), abs(best - offset) > Self.toleranceSeconds else { return false }
    offset = best
    return true
  }
}

import Foundation

/// The positions whose "Did you sell it by hand?" was answered "I did not sell it", kept by the
/// app model so the answer outlives the position's detail (another position selected and back).
/// An answer lasts only while the bot still reports that the broker holds none of that position:
/// once a status no longer says so it is forgotten, and a later disagreement asks again.
public struct HandSaleAnswers: Hashable, Sendable {
  private var kept: Set<String> = []

  public init() {}

  /// Whether `symbol`'s question was answered "I did not sell it".
  public func isKept(_ symbol: String) -> Bool { kept.contains(symbol) }

  /// Records or takes back the answer for `symbol`.
  public mutating func set(_ symbol: String, kept answer: Bool) {
    if answer { kept.insert(symbol) } else { kept.remove(symbol) }
  }

  /// Forgets every answer whose position `status` no longer reports as held by none at the broker.
  /// No status (the models drop it when the address changes or goes, or the bot wrote none) forgets
  /// them all: an answer belongs to the bot it was given to.
  public mutating func follow(_ status: StatusV1?) {
    guard let status else {
      kept = []
      return
    }
    kept = kept.filter { status.mismatch(of: $0)?.brokerHoldsNone == true }
  }
}

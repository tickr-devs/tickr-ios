import Foundation

/// A decision of the trading strategy marked on the candle it fell in: where it began watching a
/// symbol and where it said enter. A shadow strategy's decisions are left out; it never trades.
public struct ChartEvent: Hashable, Sendable, Identifiable {
  public enum Kind: Hashable, Sendable {
    /// The first WATCH of a run of them.
    case watch
    /// An ENTER the platform took.
    case enter
    /// An ENTER the platform refused.
    case refused
  }

  public let kind: Kind
  /// Start of the candle the decision fell in.
  public let candle: Date
  /// Where the mark sits: an ENTER that was filled at its entry price, any other at the close of
  /// that candle.
  public let price: Double

  public var id: ChartEvent { self }

  /// Marks for `decisions` as the bot serves them (oldest first) on `candles`. The strategy's own
  /// decisions that change something count (an IGNORE or HOLD between two WATCH bars, or a WATCH
  /// whose checks changed, does not start a new watch, as on the Mac's chart): a WATCH is marked
  /// where a watch starts, an ENTER where a run of the same admission starts; one candle carries
  /// at most one mark of each kind; a decision outside every candle is not marked.
  public static func make(_ decisions: [DecisionV1], candles: [Candle], fills: [EntryFill] = []) -> [ChartEvent] {
    make(decisions, candles: candles, drawn: candles, fills: fills)
  }

  /// The same marks on candles drawn back to back (`ChartSeries.gapless`): a decision is found in
  /// its real candle (`candles`) and marked at the drawn candle of the same index (`drawn`).
  /// `fills`: the symbol's entries, which give a taken ENTER its price.
  public static func make(_ decisions: [DecisionV1], candles: [Candle], drawn: [Candle], fills: [EntryFill] = [])
    -> [ChartEvent] {
    let strategy = decisions.filter { !$0.observer && ![.ignore, .hold, .other].contains($0.action) }
    var events: [ChartEvent] = []
    var previous: Kind?
    for (position, decision) in strategy.enumerated() {
      let kind = kind(decision)
      defer { previous = kind }
      // A WATCH, ENTER or refused ENTER right after one of its own kind continues it.
      guard let kind, kind != previous,
        let index = candles.firstIndex(where: { $0.start <= decision.at.date && decision.at.date < $0.end }),
        drawn.indices.contains(index)
      else { continue }
      let fill = kind == .enter ? EntryFill.price(ofEnterAt: position, in: strategy, fills: fills) : nil
      let event = ChartEvent(kind: kind, candle: drawn[index].start, price: fill ?? candles[index].close)
      if !events.contains(event) { events.append(event) }
    }
    return events
  }

  static func kind(_ decision: DecisionV1) -> Kind? {
    switch decision.action {
    case .watch: .watch
    case .enter:
      switch decision.admission {
      case .taken: .enter
      case .refused: .refused
      // Never evaluated (a shadow strategy's) or without an admission: nothing to claim on the chart.
      case .notEvaluated, .notApplicable: nil
      }
    case .ignore, .hold, .exit, .other: nil
    }
  }
}

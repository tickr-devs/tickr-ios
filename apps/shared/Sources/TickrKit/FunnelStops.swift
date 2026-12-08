import Foundation

/// The funnel's line on the day's stops (board PFunnelStops, variant A): how many trades were
/// bought, and a chip per kind of stop with its count, a problem's kind first. The chips always
/// sum to the trades bought; the first problem, when there is one, takes the headline's place.
/// Shared by the iPhone's Home funnel and the Overview's live flow on Mac and iPad.
public struct FunnelStops: Hashable, Sendable {
  /// A kind of stop as a chip shows it, in the order the chips stand: problems first, worst first,
  /// then the protected kinds.
  public enum Kind: Int, CaseIterable, Sendable, Comparable {
    /// The broker refused the stop.
    case refused
    /// Sent and not confirmed by the broker yet.
    case waiting
    /// The trade ended before the broker confirmed its stop.
    case closedUnconfirmed
    /// The bot's record of the stop could not be read.
    case unknown
    /// Confirmed working at the broker.
    case broker
    /// Watched by the bot, outside the hours the broker's stops act.
    case bot

    /// An open position's stop as the status reads it: a missing stop shows with the unknown ones.
    public init(_ state: StopState) {
      switch state {
      case .verified: self = .broker
      case .watched: self = .bot
      case .pending: self = .waiting
      case .missing, .unknown: self = .unknown
      }
    }

    public init(_ state: FlowStopState) {
      switch state {
      case .refused: self = .refused
      case .pending: self = .waiting
      case .neverVerified: self = .closedUnconfirmed
      case .unknown: self = .unknown
      case .verified: self = .broker
      case .watched: self = .bot
      }
    }

    /// True for a kind whose position is not protected.
    public var isProblem: Bool { self != .broker && self != .bot }

    public static func < (lhs: Kind, rhs: Kind) -> Bool { lhs.rawValue < rhs.rawValue }
  }

  /// One chip: a kind and how many of the day's trades have it.
  public struct Chip: Hashable, Sendable, Identifiable {
    public let kind: Kind
    public let count: Int
    public var id: Kind { kind }
  }

  /// The trades bought on the day (the flow's order stage); never fewer than the stops read.
  public let bought: Int
  /// The chips, problems first; empty before any buy.
  public let chips: [Chip]

  /// The day's stops, one per trade, against the order stage's count of trades bought; nil
  /// before any buy. A trade bought without a stop record counts as unknown, never as protected,
  /// so the chips still sum to the trades bought.
  public init?(stops: [FlowStopState], bought: Int?) {
    let total = max(bought ?? stops.count, stops.count)
    guard total > 0, !stops.isEmpty else { return nil }
    var counts = Dictionary(grouping: stops, by: Kind.init).mapValues(\.count)
    if total > stops.count { counts[.unknown, default: 0] += total - stops.count }
    self.bought = total
    chips = counts.keys.sorted().map { Chip(kind: $0, count: counts[$0] ?? 0) }
  }

  /// The open positions' stops as the status reads them, one chip per kind; nil with no position.
  public init?(open: [StopState]) {
    guard !open.isEmpty else { return nil }
    let counts = Dictionary(grouping: open, by: Kind.init).mapValues(\.count)
    bought = open.count
    chips = counts.keys.sorted().map { Chip(kind: $0, count: counts[$0] ?? 0) }
  }

  /// The worst problem of the day, when a stop does not protect its trade.
  public var problem: Chip? { chips.first { $0.kind.isProblem } }

  /// The headline: "9 bought · all protected", or the worst problem ("1 of 9 stops refused by
  /// the broker").
  public var headline: LocalizedStringResource {
    guard let problem else { return FunnelStopText.allProtected(bought) }
    switch problem.kind {
    case .refused: return FunnelStopText.refused(problem.count, of: bought)
    case .waiting: return FunnelStopText.waiting(problem.count, of: bought)
    case .closedUnconfirmed: return FunnelStopText.closedUnconfirmed(problem.count)
    case .unknown, .broker, .bot: return FunnelStopText.unknown(problem.count, of: bought)
    }
  }
}

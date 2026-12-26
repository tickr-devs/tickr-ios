import Foundation

/// The funnel's line on the day's buys and the stops that stand now: how many trades were bought,
/// and a chip per kind of stop of the open positions with its count, a problem's kind first. A
/// closed trade has no stop left, so it counts as bought and never as protected. The first
/// problem, when there is one, takes the headline's place.
/// Shared by the iPhone's Home funnel and the Overview's live flow on Mac and iPad.
public struct FunnelStops: Hashable, Sendable {
  /// A kind of stop as a chip shows it, in the order the chips stand: problems first, worst first,
  /// then the protected kinds.
  public enum Kind: Int, CaseIterable, Sendable, Comparable {
    /// The broker refused the stop.
    case refused
    /// The position has no stop at all.
    case missing
    /// Sent and not confirmed by the broker yet.
    case waiting
    /// The bot's record of the stop could not be read.
    case unknown
    /// Confirmed working at the broker.
    case broker
    /// Watched by the bot, outside the hours the broker's stops act.
    case bot

    /// An open position's stop as the status reads it.
    public init(_ state: StopState) {
      switch state {
      case .verified: self = .broker
      case .watched: self = .bot
      case .pending: self = .waiting
      case .missing: self = .missing
      case .unknown: self = .unknown
      }
    }

    /// True for a kind whose position is not protected.
    public var isProblem: Bool { self != .broker && self != .bot }

    public static func < (lhs: Kind, rhs: Kind) -> Bool { lhs.rawValue < rhs.rawValue }
  }

  /// One chip: a kind and how many of the open positions have it.
  public struct Chip: Hashable, Sendable, Identifiable {
    public let kind: Kind
    public let count: Int
    public var id: Kind { kind }
  }

  /// The trades bought on the day (the flow's order stage); never fewer than the positions open.
  public let bought: Int
  /// The open positions; nil where nothing is said of them: a recorded day, a status not read, or
  /// a position the bot is selling (its stop is off on purpose).
  public let open: Int?
  /// The open positions' stops, problems first; empty with no open position.
  public let chips: [Chip]

  /// `status`: the bot's status today, nil on a recorded day or before it is read. A position the
  /// status shows without a stop reads as refused where the flow says the broker refused it. Nil
  /// before any buy.
  public init?(status: StatusV1?, flow: FlowV1?, bought: Int?) {
    let held = status?.positions ?? []
    let settled = held.filter { status?.isClosing($0.symbol) == false }
    let refused = Set((flow?.stops ?? []).filter { $0.closedAt == nil && $0.state == .refused }.map(\.symbol))
    let kinds = settled.map { position -> Kind in
      let state = status?.coverState(position) ?? position.stop.state
      return state == .missing && refused.contains(position.symbol) ? .refused : Kind(state)
    }
    let known = status != nil && settled.count == held.count
    self.init(kinds, bought: bought, known: known)
  }

  /// `kinds`: one per open position; `known`: they are every open position.
  init?(_ kinds: [Kind], bought: Int?, known: Bool = true) {
    let total = max(bought ?? 0, kinds.count)
    guard total > 0 else { return nil }
    let counts = Dictionary(grouping: kinds) { $0 }.mapValues(\.count)
    self.bought = total
    open = known ? kinds.count : nil
    chips = counts.keys.sorted().map { Chip(kind: $0, count: counts[$0] ?? 0) }
  }

  /// The same buys with one position open, once for each kind its stop can be: the lines between
  /// which its stop's changes and its sale move.
  public var withOneOpen: [FunnelStops] { Kind.allCases.compactMap { FunnelStops([$0], bought: bought) } }

  /// The worst problem, when an open position's stop does not protect it.
  public var problem: Chip? { chips.first { $0.kind.isProblem } }

  /// The headline: "11 bought · 1 open, protected", "8 bought · none open now", "8 bought" where
  /// nothing is said of the open ones, or the worst problem ("1 of 3 stops refused by the broker").
  public var headline: LocalizedStringResource {
    guard let problem else {
      return switch open {
      case nil: FunnelStopText.bought(bought)
      case 0?: FunnelStopText.noneOpen(bought)
      case let open?: FunnelStopText.openProtected(bought, open: open)
      }
    }
    let total = chips.map(\.count).reduce(0, +)
    return switch problem.kind {
    case .refused: FunnelStopText.refused(problem.count, of: total)
    case .waiting: FunnelStopText.waiting(problem.count, of: total)
    case .missing, .unknown, .broker, .bot: FunnelStopText.unknown(problem.count, of: total)
    }
  }
}

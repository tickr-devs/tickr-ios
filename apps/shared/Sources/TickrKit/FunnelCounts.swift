import Foundation

/// The funnel's figures that explain each other, shared by both apps: how many symbols reached a
/// stage, how many of them it dropped and how many still wait there. From the quote on they add
/// up: a stage's count less its dropped and its waiting is the next stage's count.
public struct FunnelCounts: Sendable {
  private let flow: FlowV1?
  private let symbols: SymbolsV1?

  public init(flow: FlowV1?, symbols: SymbolsV1?) {
    self.flow = flow
    self.symbols = symbols
  }

  /// How many symbols reached `stage`. The screeners and the universe count as GET /flow does, and
  /// so does every stage while the symbols are not read; the later ones as the Symbols screen's
  /// tabs. Nil until read.
  public func count(_ stage: SymbolStage) -> Int? {
    let ofFlow = FlowStage(rawValue: stage.rawValue).flatMap { here in flow?.stages.first { $0.stage == here } }
    let distinct = stage == .order ? ofFlow?.symbols.count : ofFlow?.count
    if stage == .screeners || stage == .universe { return distinct }
    return symbols?.stages.first { $0.stage == stage }?.count ?? distinct
  }

  /// How many symbols got no further than `stage` because it dropped them; nil when none.
  public func dropped(_ stage: SymbolStage) -> Int? {
    ended(at: stage) { $0.state == .dropped }
  }

  /// How many symbols stand at the model or the risk check with nothing decided yet; nil when none
  /// and at every other stage.
  public func waiting(_ stage: SymbolStage) -> Int? {
    guard stage == .strategy || stage == .risk else { return nil }
    return ended(at: stage) { $0.state != .dropped }
  }

  /// The day's buys where one symbol was bought more than once, so they outnumber the symbols; nil
  /// otherwise.
  public var repeatedBuys: Int? {
    guard let order = flow?.stages.first(where: { $0.stage == .order }), order.count > order.symbols.count
    else { return nil }
    return order.count
  }

  /// What stands beside a stage's count: "−7 · 5 wait", "8 buys"; nil when nothing does.
  public func note(_ stage: SymbolStage) -> String? {
    let parts = [
      dropped(stage).map { L10n.funnelDropped($0) },
      waiting(stage).map { L10n.funnelWaiting($0) },
      stage == .order ? repeatedBuys.map { L10n.funnelBuys($0) } : nil,
    ].compactMap { $0 }.map { String(localized: $0) }
    return parts.isEmpty ? nil : parts.joined(separator: Self.separator)
  }

  /// The shortest note, for the room a stage without one keeps.
  public static var sampleNote: String { String(localized: L10n.funnelDropped(0)) }

  static let separator = " · "

  private func ended(at stage: SymbolStage, where matches: (SymbolRowV1) -> Bool) -> Int? {
    let count = (symbols?.rows ?? []).filter { $0.furthest == stage && matches($0) }.count
    return count > 0 ? count : nil
  }
}

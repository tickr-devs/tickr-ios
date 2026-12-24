import Foundation

/// The funnel's figures that explain each other, shared by both apps: how many symbols reached a
/// stage, how many of them it dropped and how many still wait there. From the quote to the stop they
/// add up: a stage's count less its dropped and its waiting is the next stage's count.
public struct FunnelCounts: Sendable {
  private let flow: FlowV1?
  private let symbols: SymbolsV1?
  private let marks: [FlowMark]

  /// `marks`: the live flow's symbols, whose left-out ones stand in while the symbols are not read.
  public init(flow: FlowV1?, symbols: SymbolsV1?, marks: [FlowMark] = []) {
    self.flow = flow
    self.symbols = symbols
    self.marks = marks
  }

  /// How many symbols reached `stage`. The screeners and the universe count as GET /flow does, and
  /// so does every stage while the symbols are not read; the later ones as the Symbols screen's
  /// tabs. Nil until read.
  public func count(_ stage: SymbolStage) -> Int? {
    let ofFlow = FlowStage(rawValue: stage.rawValue).flatMap { here in flow?.stages.first { $0.stage == here } }
    // These two count trades there, so a symbol bought twice counts twice.
    let distinct = stage == .order || stage == .stop ? ofFlow?.symbols.count : ofFlow?.count
    if stage == .screeners || stage == .universe { return distinct }
    return symbols?.stages.first { $0.stage == stage }?.count ?? distinct
  }

  /// How many symbols got no further than `stage` because it dropped them; nil when none.
  public func dropped(_ stage: SymbolStage) -> Int? {
    guard Self.noted.contains(stage) else { return nil }
    // Counted without their reasons (`leftOut`): a card asks on every draw, and putting why into
    // words for every left-out symbol only to count them kept the main thread busy.
    let count = symbols.map { $0.rows.count { SymbolsBoard.dropped($0, stage) } } ?? leftOutMarks(stage).count
    return count > 0 ? count : nil
  }

  /// The symbols `dropped` counts, each with why where it was recorded; none at a stage without a
  /// note. Every reason is put into words here: ask only to show them.
  public func leftOut(_ stage: SymbolStage) -> [(symbol: String, why: String?)] {
    guard Self.noted.contains(stage) else { return [] }
    guard let symbols else { return leftOutMarks(stage).map { ($0.id, $0.note) } }
    return symbols.rows.filter { SymbolsBoard.dropped($0, stage) }.map { ($0.symbol, SymbolsBoard.reason($0)) }
  }

  /// The live flow's left-out symbols of `stage`, which stand in while the symbols are not read.
  private func leftOutMarks(_ stage: SymbolStage) -> [FlowMark] {
    marks.filter { $0.refused && $0.stage.rawValue == stage.rawValue }
  }

  /// How many symbols got no further than `stage` without being dropped by it: not checked or not
  /// decided yet. Nil when none, and at the stages whose next count these figures do not explain.
  public func waiting(_ stage: SymbolStage) -> Int? {
    guard Self.explained.contains(stage) else { return nil }
    let count = (symbols?.rows ?? []).filter { $0.furthest == stage && !SymbolsBoard.dropped($0, stage) }.count
    return count > 0 ? count : nil
  }

  /// The stages with a note beside their count. The screeners list every symbol, and the stops have a
  /// line of their own (`FunnelStops`), so neither names a dropped one.
  static let noted: Set<SymbolStage> = explained.union([.universe])

  /// The stages whose figures lead to the next one's count. The first two count as GET /flow does,
  /// and nothing follows the stop.
  static let explained: Set<SymbolStage> = [.quote, .bars, .strategy, .risk, .order]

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
}

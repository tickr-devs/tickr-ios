import Foundation

/// How many signals each refusal cause refused, most first; for "why signals were refused".
public struct RefusalCount: Hashable, Sendable, Identifiable {
  /// The latest refusal's cause; nil for refusals the bot recorded without one.
  public let cause: RefusalCause?
  /// The signals this cause refused, oldest first; never empty.
  public let signals: [SkippedSignalV1]

  public var id: String { cause?.code ?? String() }
  public var count: Int { signals.count }

  /// Refused `signals` counted by cause code (each signal once, not merged into runs), the most
  /// frequent first and ties by code; a refusal without a recorded cause is counted under nil,
  /// never dropped; signals that were not refused are left out.
  public static func make(_ signals: [SkippedSignalV1]) -> [RefusalCount] {
    Dictionary(grouping: signals.filter { $0.admission == .refused }, by: SkippedGroup.code)
      .values.map { refused in RefusalCount(cause: refused.last.flatMap(cause), signals: refused) }
      .sorted { $0.count != $1.count ? $0.count > $1.count : $0.id < $1.id }
  }

  /// The signal's cause: the structured refusal when the record has one, as the grouped rows do.
  private static func cause(_ signal: SkippedSignalV1) -> RefusalCause? {
    let text = signal.refusal.map { $0.code + RefusalCause.separator + $0.message } ?? signal.refusalCause
    return text.map { RefusalCause($0, refusal: signal.refusal) }
  }

  /// "22 blocked by 5 rules": the day's refused entries and how many rules refused them; nil on a
  /// day without one.
  public static func tally(_ signals: [SkippedSignalV1]) -> LocalizedStringResource? {
    let counts = make(signals)
    guard !counts.isEmpty else { return nil }
    return L10n.refusedTally(counts.reduce(0) { $0 + $1.count }, rules: counts.count)
  }

  /// Every symbol the cause refused, the most often first and ties by name.
  public var symbols: [RefusedSymbol] {
    Dictionary(grouping: signals, by: \.symbol)
      .map { symbol, refused in
        RefusedSymbol(symbol: symbol, first: refused[0].decidedAt, last: refused[refused.count - 1].decidedAt,
          count: refused.count)
      }
      .sorted { $0.count != $1.count ? $0.count > $1.count : $0.symbol < $1.symbol }
  }

  /// The rule's value over all it refused: the limit with the farthest value past it ("Limit 2%, up
  /// to 3.1%", with "today" for the running day), or the latest refusal's sentence where it is the
  /// same for any symbol ("20 open, limit 20"). Nil for a rule without a value, and when the bot
  /// did not send it or its limit as a number.
  public func value(today: Bool) -> String? {
    guard let cause, let code = cause.known else { return nil }
    guard let span = code.span else { return code.saysTheSameOfAnySymbol ? cause.phrase : nil }
    let measured = signals.compactMap { $0.refusal?.params[span.value.rawValue] }
      .compactMap { text in ReasonParam.number(text).map { (text, $0) } }
    guard let limit = cause.params[span.limit.rawValue].flatMap(span.unit.text),
      let worst = measured.max(by: { $0.1 < $1.1 }).flatMap({ span.unit.text($0.0) }) else { return nil }
    return String(localized: L10n.refusedRuleSpan(span, limit: limit, worst: worst, today: today))
  }
}

/// One symbol a rule refused that day, with the New York times it covers.
public struct RefusedSymbol: Hashable, Sendable, Identifiable {
  public let symbol: String
  public let first: Date
  public let last: Date
  public let count: Int

  public var id: String { symbol }

  /// "10:38–10:52", or "10:38" where all fall in one minute.
  public var times: String {
    let from = FlowBoard.newYorkMinute(first)
    let to = FlowBoard.newYorkMinute(last)
    return from == to ? from : from + Self.range + to
  }

  /// "×5".
  public var repeats: LocalizedStringResource { L10n.refusedRuleRepeats(count) }

  /// Between the first and the last time.
  static let range = "\u{2013}"
}

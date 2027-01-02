import Foundation

// The chat with the AI that looks for better rules (GET /backtest/ai and the routes below it).
extension APIClient {
  /// API paths and body keys of the chat.
  static let backtestAiPath = "/backtest/ai"
  static let backtestAiStopPath = "/backtest/ai/stop"
  static let backtestQuestionField = "question"

  /// The chat with the AI.
  public func backtestAi() async throws -> BacktestAiV1 {
    try await perform(request(path: Self.backtestAiPath, body: nil), expect: Self.ok)
  }

  /// Ask the AI. Accepted (202) means the question is in the chat; its answer grows there.
  public func askBacktestAi(_ question: BacktestQuestion) async throws -> BacktestAiV1 {
    var fields: [String: Any] = [Self.backtestQuestionField: question.text,
      Self.backtestRulesField: Self.wire(question.rules), Self.fromQuery: question.first.text,
      Self.toQuery: question.last.text]
    if let stock = question.stock {
      fields[Self.backtestDayField] = stock.day.text
      fields[Self.symbolQuery] = stock.symbol
    }
    return try await perform(request(path: Self.backtestAiPath, body: Self.body(fields)), expect: Self.accepted)
  }

  /// End the answer being written; what it has so far stays.
  public func stopBacktestAi() async throws -> BacktestAiV1 {
    try await perform(request(path: Self.backtestAiStopPath, body: Self.body([:])), expect: Self.ok)
  }

  /// Start a new chat: the questions and answers so far go, on every device.
  public func newBacktestChat() async throws -> BacktestAiV1 {
    try await perform(request(path: Self.backtestAiPath, method: Self.delete, body: nil), expect: Self.ok)
  }
}

/// A question to the AI with what is on the screen: the rules, the days and, on a chart, the stock.
public struct BacktestQuestion: Hashable, Sendable {
  public struct Stock: Hashable, Sendable {
    public let symbol: String
    public let day: WireDate

    public init(symbol: String, day: WireDate) {
      self.symbol = symbol
      self.day = day
    }
  }

  public let text: String
  public let rules: [BacktestRuleV1]
  public let first: WireDate
  public let last: WireDate
  public let stock: Stock?

  public init(text: String, rules: [BacktestRuleV1], first: WireDate, last: WireDate, stock: Stock? = nil) {
    self.text = text
    self.rules = rules
    self.first = first
    self.last = last
    self.stock = stock
  }
}

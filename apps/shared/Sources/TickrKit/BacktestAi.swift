import Foundation

// Swift mirror of GET /backtest/ai: the chat with the AI that looks for better rules.

/// Where an answer is. A finished one with a cause was ended early by a limit.
public enum BacktestAnswerState: String, FallbackDecodable {
  case working, done, stopped, failed

  /// A value newer than the app reads as `failed`.
  public static let fallback = Self.failed
}

/// What the AI did while it answered.
public enum BacktestAiStep: String, KnownDecodable {
  case tryRules = "try_rules"
  case seeTrades = "see_trades"
  case seeStock = "see_stock"
  case proposeRules = "propose_rules"
}

/// What the days the AI never saw say of its rules.
public enum BacktestVerdict: String, FallbackDecodable {
  case noBuys = "no_buys"
  case loses
  /// In plus only through the best trades.
  case lucky
  /// In plus, below the rules on the screen.
  case worse
  case better
  case other

  /// A verdict newer than the app.
  public static let fallback = Self.other
}

/// What the AI did. `count`: variants calculated so far, 0 for the other steps.
public struct BacktestAnswerStepV1: Codable, Hashable, Sendable {
  public let step: BacktestAiStep
  public let count: Int
  public let done: Bool
}

/// The result of a set of rules over some days, in short.
public struct BacktestBriefV1: Codable, Hashable, Sendable {
  public let days: Int
  public let buys: Int
  public let netUsd: DecimalString
  public let withoutBestUsd: DecimalString

  enum CodingKeys: String, CodingKey {
    case days, buys
    case netUsd = "net_usd"
    case withoutBestUsd = "without_best_usd"
  }
}

/// Rules the AI proposes. `worked`: on the days it worked with, `fresh`: on the last days of the
/// period, which it never sees; each beside the rules that were on the screen.
public struct BacktestProposalV1: Codable, Hashable, Sendable {
  public let title: String
  public let about: String
  /// Nil when they no longer fit the bot's limits, or one is newer than the app.
  public let rules: [BacktestRuleV1]?
  /// Variants calculated before it: the best of many looks better than it is.
  public let tried: Int
  public let worked: BacktestBriefV1
  public let workedNow: BacktestBriefV1
  public let fresh: BacktestBriefV1
  public let freshNow: BacktestBriefV1
  public let verdict: BacktestVerdict

  enum CodingKeys: String, CodingKey {
    case title, about, rules, tried, worked, fresh, verdict
    case workedNow = "worked_now"
    case freshNow = "fresh_now"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    title = try c.decode(String.self, forKey: .title)
    about = try c.decode(String.self, forKey: .about)
    rules = try c.decodeKnown([BacktestRuleV1].self, forKey: .rules)
    tried = try c.decode(Int.self, forKey: .tried)
    worked = try c.decode(BacktestBriefV1.self, forKey: .worked)
    workedNow = try c.decode(BacktestBriefV1.self, forKey: .workedNow)
    fresh = try c.decode(BacktestBriefV1.self, forKey: .fresh)
    freshNow = try c.decode(BacktestBriefV1.self, forKey: .freshNow)
    verdict = try c.decode(BacktestVerdict.self, forKey: .verdict)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(title, forKey: .title)
    try c.encode(about, forKey: .about)
    try c.encodeNullable(rules, forKey: .rules)
    try c.encode(tried, forKey: .tried)
    try c.encode(worked, forKey: .worked)
    try c.encode(workedNow, forKey: .workedNow)
    try c.encode(fresh, forKey: .fresh)
    try c.encode(freshNow, forKey: .freshNow)
    try c.encode(verdict, forKey: .verdict)
  }
}

/// One question and its answer so far. `rules`: those on the screen when it was asked.
public struct BacktestAnswerV1: Codable, Hashable, Sendable {
  public let id: String
  public let askedAt: WireTime
  public let question: String
  /// Nil when they no longer fit the bot's limits, or one is newer than the app.
  public let rules: [BacktestRuleV1]?
  public let state: BacktestAnswerState
  public let cause: String?
  public let text: String
  /// Without the steps newer than the app.
  public let steps: [BacktestAnswerStepV1]
  public let proposals: [BacktestProposalV1]
  public let causeCodes: [ReasonV1]

  enum CodingKeys: String, CodingKey {
    case id, question, rules, state, cause, text, steps, proposals
    case askedAt = "asked_at"
    case causeCodes = "cause_codes"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decode(String.self, forKey: .id)
    askedAt = try c.decode(WireTime.self, forKey: .askedAt)
    question = try c.decode(String.self, forKey: .question)
    rules = try c.decodeKnown([BacktestRuleV1].self, forKey: .rules)
    state = try c.decode(BacktestAnswerState.self, forKey: .state)
    cause = try c.decodeNullable(String.self, forKey: .cause)
    text = try c.decode(String.self, forKey: .text)
    steps = try c.decodeEachKnown(BacktestAnswerStepV1.self, forKey: .steps)
    proposals = try c.decode([BacktestProposalV1].self, forKey: .proposals)
    causeCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .causeCodes) ?? []
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(id, forKey: .id)
    try c.encode(askedAt, forKey: .askedAt)
    try c.encode(question, forKey: .question)
    try c.encodeNullable(rules, forKey: .rules)
    try c.encode(state, forKey: .state)
    try c.encodeNullable(cause, forKey: .cause)
    try c.encode(text, forKey: .text)
    try c.encode(steps, forKey: .steps)
    try c.encode(proposals, forKey: .proposals)
    try c.encode(causeCodes, forKey: .causeCodes)
  }
}

/// GET /backtest/ai: the chat with the AI, one for all devices, oldest first. The AI works with
/// the first `workedPercent` of the days of a question and needs `minDays` of them to try rules.
public struct BacktestAiV1: Codable, Hashable, Sendable {
  /// Why no question is answered now; nil when one would be.
  public let cause: String?
  /// A new chat can be started, which is also the way out of one that cannot be read.
  public let renewable: Bool
  public let answers: [BacktestAnswerV1]
  public let questionCharacters: Int
  public let workedPercent: Int
  public let minDays: Int
  public let apiVersion: Int
  public let causeCodes: [ReasonV1]

  enum CodingKeys: String, CodingKey {
    case cause, renewable, answers
    case questionCharacters = "question_characters"
    case workedPercent = "worked_percent"
    case minDays = "min_days"
    case apiVersion = "api_version"
    case causeCodes = "cause_codes"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    cause = try c.decodeNullable(String.self, forKey: .cause)
    renewable = try c.decode(Bool.self, forKey: .renewable)
    answers = try c.decode([BacktestAnswerV1].self, forKey: .answers)
    questionCharacters = try c.decode(Int.self, forKey: .questionCharacters)
    workedPercent = try c.decode(Int.self, forKey: .workedPercent)
    minDays = try c.decode(Int.self, forKey: .minDays)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    causeCodes = try c.decodeIfPresent([ReasonV1].self, forKey: .causeCodes) ?? []
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encodeNullable(cause, forKey: .cause)
    try c.encode(renewable, forKey: .renewable)
    try c.encode(answers, forKey: .answers)
    try c.encode(questionCharacters, forKey: .questionCharacters)
    try c.encode(workedPercent, forKey: .workedPercent)
    try c.encode(minDays, forKey: .minDays)
    try c.encode(apiVersion, forKey: .apiVersion)
    try c.encode(causeCodes, forKey: .causeCodes)
  }
}

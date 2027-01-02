import Foundation
import Observation

/// The chat with the AI beside the Backtest: one for the app, and on the server one for all devices.
/// A question carries the rules, the days and the stock on the screen; the answer grows on the
/// server and is read until it is finished. Rules it proposes open in the Backtest as a saved set.
@MainActor
@Observable
public final class BacktestChat {
  /// Seconds between two reads of an answer being written.
  static let answerSeconds = 1.0

  public let backtest: BacktestModel
  public let dictation: Dictation
  /// The panel or the sheet is open.
  public var shown = false
  /// The message being written; dictation writes here too.
  public var draft = ""
  public private(set) var chat: BacktestAiV1?
  /// Why the chat could not be read.
  public private(set) var failure: String?
  /// Why the last question was not sent, or the answer not stopped.
  public private(set) var refusal: String?
  public private(set) var sending = false
  /// Proposed rules being saved and opened, and why that failed.
  public private(set) var opening: BacktestProposalV1?
  public private(set) var openFailure: String?

  @ObservationIgnored private let pause: @Sendable (Double) async throws -> Void
  @ObservationIgnored private var source: URL?

  public init(
    backtest: BacktestModel, dictation: Dictation,
    pause: @escaping @Sendable (Double) async throws -> Void = { try await Task.sleep(for: .seconds($0)) }
  ) {
    self.backtest = backtest
    self.dictation = dictation
    self.pause = pause
  }

  public var answers: [BacktestAnswerV1] { chat?.answers ?? [] }
  public var answering: Bool { answers.last?.state == .working }

  /// Characters of the message over the bot's limit, counted as the bot counts them.
  public var overLimit: Int { max(.zero, draft.unicodeScalars.count - (chat?.questionCharacters ?? .max)) }

  /// The bot would take a question now.
  public var takesQuestions: Bool {
    chat != nil && chat?.cause == nil && !answering && !sending && backtest.rules != nil && backtest.first != nil
  }

  /// The stock whose chart is on the screen.
  public var stock: BacktestQuestion.Stock? {
    guard backtest.part == .day, let symbol = backtest.symbol, let day = backtest.day else { return nil }
    return .init(symbol: symbol, day: day)
  }

  // MARK: Reading

  /// Reads the chat, and goes on while an answer is being written. Runs until then or until cancelled.
  public func read() async {
    if source != backtest.source {
      source = backtest.source
      (chat, failure, refusal, openFailure) = (nil, nil, nil, nil)
    }
    repeat {
      await readOnce()
      guard answering else { return }
      do { try await pause(Self.answerSeconds) } catch { return }
    } while !Task.isCancelled
  }

  private func readOnce() async {
    guard let api = backtest.api, let source else { return }
    do {
      let read = try await api().backtestAi()
      guard source == backtest.source, !Task.isCancelled else { return }
      chat = read
      failure = nil
    } catch {
      guard source == backtest.source, !ErrorText.keepsShown(chat, after: error) else { return }
      failure = ErrorText.describe(error) ?? failure
    }
  }

  // MARK: Asking

  /// Sends `suggestion`, or the message written; it stays in the field when it was not taken.
  public func ask(_ suggestion: String? = nil) async {
    await dictation.finish()
    let text = (suggestion ?? draft).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty, takesQuestions, suggestion != nil || overLimit == .zero,
      let rules = backtest.rules, let first = backtest.first, let last = backtest.last else { return }
    sending = true
    defer { sending = false }
    let question = BacktestQuestion(text: text, rules: rules.rules, first: first, last: last, stock: stock)
    if await send({ try await $0.askBacktestAi(question) }), suggestion == nil { draft = "" }
  }

  /// Ends the answer being written.
  public func stop() async { await send { try await $0.stopBacktestAi() } }

  /// Deletes this chat on every device and starts an empty one.
  public func startNew() async { await send { try await $0.newBacktestChat() } }

  @discardableResult
  private func send(_ call: (APIClient) async throws -> BacktestAiV1) async -> Bool {
    guard let api = backtest.api, let source else { return false }
    do {
      let read = try await call(api())
      guard source == backtest.source else { return false }
      chat = read
      refusal = nil
      return true
    } catch {
      guard source == backtest.source else { return false }
      refusal = ErrorText.describe(error) ?? refusal
      return false
    }
  }

  // MARK: Proposed rules

  /// Shows the result of proposed rules: in the set that already holds them, or in a new one. True
  /// once it is on the screen.
  public func open(_ proposal: BacktestProposalV1) async -> Bool {
    guard opening == nil, let rules = proposal.rules.map(BacktestRules.init) else { return false }
    opening = proposal
    defer { opening = nil }
    openFailure = nil
    // A change on screen is saved first: it can be in the very set that holds the rules.
    guard await backtest.keep() else {
      openFailure = backtest.saveFailure
      return false
    }
    if let kept = kept(rules) {
      backtest.choose(set: kept.id)
    } else if await !backtest.add(title: proposal.title, about: proposal.about, fromAi: true, rules: rules) {
      openFailure = backtest.saveFailure
      return false
    }
    backtest.part = .result
    return true
  }

  /// The set that holds `rules`.
  private func kept(_ rules: BacktestRules) -> BacktestSetV1? {
    backtest.sets.first { $0.rules.map { BacktestRules($0).matches(rules) } ?? false }
  }
}

/// A rule proposed with another value than the one on the screen; nil stands for a rule that is off.
public struct BacktestRuleChange: Hashable, Sendable {
  public let limit: BacktestLimitV1
  public let was: String?
  public let now: String?

  /// What `new` changes in `old`, in the order of the bot's rules.
  public static func list(
    from old: BacktestRules, to new: BacktestRules, limits: [BacktestLimitV1]
  ) -> [BacktestRuleChange] {
    limits.compactMap { limit in
      let was = old.value(limit), now = new.value(limit)
      let same = was == now || was.flatMap(BacktestRules.number).map { $0 == now.flatMap(BacktestRules.number) } ?? false
      return same ? nil : BacktestRuleChange(limit: limit, was: was, now: now)
    }
  }
}

import Foundation
import Testing
@testable import TickrKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A bot whose AI finishes an answer after a number of reads.
private actor PretendAI: APITransport {
  private var answers: [[String: Any]] = []
  private var sets: [[String: Any]]
  private var readsToGo = 0
  private(set) var asked: [String] = []
  private(set) var questions: [[String: String]] = []
  private var refuses = false
  private var savesRefused = false
  private var cause: String?

  init() throws { sets = try Self.json("backtest-v1.json")["sets"] as? [[String: Any]] ?? [] }

  static func json(_ name: String) throws -> [String: Any] {
    try #require(try JSONSerialization.jsonObject(with: fixture(name)) as? [String: Any])
  }

  var saved: [String] { sets.compactMap { $0["title"] as? String } }
  func finishes(after reads: Int) { readsToGo = reads }
  func refuse(_ on: Bool) { refuses = on }
  func refuseSaves() { savesRefused = true }
  func say(_ cause: String?) { self.cause = cause }

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url), method = request.httpMethod ?? "GET"
    let body = try request.httpBody.map { try JSONSerialization.jsonObject(with: $0) } as? [String: Any] ?? [:]
    asked.append("\(method) \(url.path)")
    let (status, found) = try answer(method, url.path, body)
    return (try JSONSerialization.data(withJSONObject: found), try #require(HTTPURLResponse(url: url,
      statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])))
  }

  private func chat(_ method: String, _ path: String, _ body: [String: Any]) throws -> (Int, [String: Any]) {
    if refuses { return (409, ["error": "backtest_refused", "cause": "no", "api_version": 1]) }
    var found = try Self.json("backtest-ai-v1.json")
    let known = found["answers"] as? [[String: Any]] ?? []
    if method == "DELETE" {
      answers = []
    } else if path.hasSuffix("stop") {
      answers[answers.count - 1]["state"] = "stopped"
    } else if method == "POST" {
      questions.append(body.compactMapValues { $0 as? String })
      answers.append(known[1].merging(["question": body["question"] ?? ""]) { $1 })
    } else if readsToGo > 0 {
      readsToGo -= 1
    } else if !answers.isEmpty {
      answers[answers.count - 1] = known[0]
    }
    found["answers"] = answers
    found["cause"] = cause ?? NSNull()
    return (method == "POST" && !path.hasSuffix("stop") ? 202 : 200, found)
  }

  private func answer(_ method: String, _ path: String, _ body: [String: Any]) throws -> (Int, [String: Any]) {
    switch path {
    case "/backtest/ai", "/backtest/ai/stop": return try chat(method, path, body)
    case "/backtest/run": return (method == "POST" ? 202 : 200, try Self.json("backtest-run-v1.json"))
    case "/backtest/trades": return (200, try Self.json("backtest-trades-v1.json"))
    case "/backtest/day": return (200, try Self.json("backtest-day-v1.json"))
    case "/backtest/stock": return (200, try Self.json("backtest-stock-v1.json"))
    default:
      if path == "/backtest/sets", savesRefused {
        return (409, ["error": "conflict", "cause": "no", "api_version": 1])
      }
      if path == "/backtest/sets" {
        sets.append(["id": "new\(sets.count)", "title": body["title"] ?? "", "about": body["about"] ?? "",
          "built_in": false, "from_ai": body["from_ai"] ?? false, "rules": body["rules"] ?? [],
          "saved_at": "2024-01-06T00:00:01.000Z"])
      }
      var found = try Self.json("backtest-v1.json")
      found["sets"] = sets
      return (200, found)
    }
  }
}

/// Says the phrases it is given; the last ones only once it is stopped.
private actor PretendEar: SpeechListener {
  let found: [Locale]
  let phrases: [SpokenPhrase]
  let last: [SpokenPhrase]
  let refusal: SpeechRefusal?
  private var open: AsyncThrowingStream<SpokenPhrase, any Error>.Continuation?
  private(set) var heard: Locale?

  init(_ phrases: [SpokenPhrase] = [], last: [SpokenPhrase] = [], refusal: SpeechRefusal? = nil,
    found: [String] = ["en_US", "es_ES", "ru_RU"]) {
    (self.phrases, self.last, self.refusal) = (phrases, last, refusal)
    self.found = found.map(Locale.init(identifier:))
  }

  func languages() async -> [Locale] { found }

  func listen(in language: Locale) async throws -> AsyncThrowingStream<SpokenPhrase, any Error> {
    if let refusal { throw refusal }
    heard = language
    let (stream, open) = AsyncThrowingStream.makeStream(of: SpokenPhrase.self, throwing: (any Error).self)
    self.open = open
    phrases.forEach { open.yield($0) }
    return stream
  }

  func stop() async {
    last.forEach { open?.yield($0) }
    open?.finish()
    open = nil
  }
}

@MainActor
@Suite struct BacktestChatTests {
  private let bot: PretendAI
  private let chat: BacktestChat

  init() async throws {
    let bot = try PretendAI()
    self.bot = bot
    let backtest = BacktestModel(width: .narrow) { _ in await Task.yield() }
    chat = BacktestChat(backtest: backtest, dictation: Dictation(listener: nil)) { _ in await Task.yield() }
    let url = try #require(URL(string: "http://bot.test"))
    await backtest.open(url) { APIClient(baseURL: url, transport: bot) }
    await chat.read()
  }

  @Test func anAnswerIsReadUntilItIsFinished() async {
    await bot.finishes(after: 2)
    chat.draft = "  Try a wider stop \n"
    await chat.ask()
    #expect(chat.draft.isEmpty && chat.answering && !chat.takesQuestions)
    await chat.read()
    #expect(chat.answers.map(\.state) == [.done] && chat.takesQuestions)
    #expect(await bot.questions.first?["question"] == "Try a wider stop")
  }

  @Test func aRefusedQuestionStaysInTheField() async {
    await bot.refuse(true)
    chat.draft = "Why?"
    await chat.ask()
    #expect(chat.draft == "Why?" && chat.refusal != nil && !chat.sending)
  }

  @Test func nothingIsAskedWhileTheAICannotAnswerOrPastTheLimit() async {
    chat.draft = String(repeating: "a", count: 100_000)
    #expect(chat.overLimit > 0)
    await chat.ask()
    await bot.say("off")
    await chat.read()
    chat.draft = "Why?"
    await chat.ask()
    #expect(await bot.questions.isEmpty && !chat.takesQuestions)
  }

  @Test func theStockGoesAlongOnlyWhileItsChartIsOnTheScreen() async {
    chat.backtest.choose(symbol: "ABCD")
    #expect(chat.stock?.symbol == "ABCD")
    chat.backtest.part = .rules
    #expect(chat.stock == nil)
  }

  @Test func stoppingAndStartingAnew() async {
    await bot.finishes(after: 100)
    await chat.ask("Why?")
    await chat.stop()
    #expect(chat.answers.map(\.state) == [.stopped])
    await chat.startNew()
    #expect(chat.answers.isEmpty)
  }

  @Test func proposedRulesWaitForTheChangeOnScreen() async throws {
    await chat.ask("Why?")
    await chat.read()
    let proposal = try #require(chat.answers.first?.proposals.first)
    let backtest = chat.backtest, limits = backtest.catalog?.limits ?? []
    await bot.refuseSaves()
    backtest.change(try #require(backtest.rules).stepped(try #require(limits.first), by: 1, limits: limits))
    #expect(await !chat.open(proposal))
    #expect(chat.openFailure != nil && chat.opening == nil && backtest.part == .day)
  }

  @Test func proposedRulesAreSavedOnceAndShown() async throws {
    await chat.ask("Why?")
    await chat.read()
    let proposal = try #require(chat.answers.first?.proposals.first)
    #expect(await chat.open(proposal))
    #expect(chat.backtest.set?.title == proposal.title && chat.backtest.set?.fromAi == true)
    #expect(chat.backtest.part == .result)
    let saved = await bot.saved.count
    #expect(await chat.open(proposal))
    #expect(await bot.saved.count == saved)
  }

  @Test func onlyTheRulesThatDifferAreListed() async throws {
    await chat.ask("Why?")
    await chat.read()
    let answer = try #require(chat.answers.first), limits = try #require(chat.backtest.catalog).limits
    let old = BacktestRules(try #require(answer.rules)), new = BacktestRules(try #require(answer.proposals.first?.rules))
    let changes = BacktestRuleChange.list(from: old, to: new, limits: limits)
    #expect(changes.map(\.limit.rule) == ["stop_percent"] && changes.first?.was == "5" && changes.first?.now == "3")
    #expect(BacktestRuleChange.list(from: old, to: old, limits: limits).isEmpty)
  }
}

@MainActor
@Suite struct DictationTests {
  private func dictation(_ ear: PretendEar?, preferred: [String] = ["en-US"]) async throws -> Dictation {
    let store = try #require(UserDefaults(suiteName: UUID().uuidString))
    let dictation = Dictation(listener: ear, store: store, preferred: preferred)
    await dictation.prepare()
    return dictation
  }

  /// Dictates after `before` and returns everything written.
  private func write(_ dictation: Dictation, after before: String, until count: Int) async -> [String] {
    var written: [String] = []
    dictation.start(after: before) { written.append($0) }
    while written.count < count { await Task.yield() }
    await dictation.finish()
    return written
  }

  @Test func laterPhrasesReplaceOnlyTheWordsNotYetFinal() async throws {
    let ear = PretendEar([.init("try a", isFinal: false), .init("Try a wider", isFinal: true), .init("stop", isFinal: false)],
      last: [.init("stop please.", isFinal: true)])
    let dictation = try await dictation(ear)
    let written = await write(dictation, after: "Hi.", until: 3)
    #expect(written == ["Hi. try a", "Hi. Try a wider", "Hi. Try a wider stop", "Hi. Try a wider stop please."])
    #expect(dictation.state == .off)
  }

  @Test func thePersonsLanguagesComeFirstAndTheChosenOneIsKept() async throws {
    let ear = PretendEar([.init("ok", isFinal: true)])
    let dictation = try await dictation(ear, preferred: ["ru-UA", "en-GB"])
    #expect(dictation.languages.map(\.identifier) == ["ru_RU", "en_US", "es_ES"] && dictation.language?.identifier == "ru_RU")
    dictation.choose(try #require(dictation.languages.last))
    _ = await write(dictation, after: "", until: 1)
    #expect(await ear.heard?.identifier == "es_ES")
  }

  @Test func aLanguageWithoutACountryIsItsLargestOne() async throws {
    let ear = PretendEar([], found: ["en_ZA", "es_ES", "en_US", "es_419"])
    #expect(try await dictation(ear, preferred: ["en"]).language?.identifier == "en_US")
    #expect(try await dictation(ear, preferred: ["es"]).language?.identifier == "es_ES")
  }

  @Test func aRefusedMicrophoneIsSaid() async throws {
    let dictation = try await dictation(PretendEar(refusal: .microphone))
    dictation.start(after: "") { _ in }
    await dictation.finish()
    #expect(dictation.refusal == .microphone && dictation.state == .off)
  }

  @Test func withoutASystemThatListensNothingIsOffered() async throws {
    let dictation = try await dictation(nil)
    dictation.start(after: "") { _ in }
    #expect(!dictation.isOffered && dictation.state == .off)
  }
}

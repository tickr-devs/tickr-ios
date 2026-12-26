import Foundation
import Synchronization
import Testing
@testable import Tickr
import TickrDesign
import TickrKit

import enum TickrScreens.SignInDevice

/// The bot's API that answers the status and the settings and loses the answer of all else: commands
/// and their receipts too. With a `refusal` status it refuses every command with it instead.
private final class LosingBot: APITransport {
  static let keyHeader = "idempotency-key"
  static let okStatus = 200
  let answers: [String: Data]
  /// The idempotency key of each command sent.
  let keys = Mutex<[String?]>([])
  /// The link goes down as the next command is sent; then nothing gets an answer.
  let link = Mutex((dropsAtSend: false, down: false))

  /// The HTTP status every command is refused with; nil loses their answers.
  let refusal: Int?
  let refusalBody: Data
  /// How a request without an answer fails.
  let lostAs: URLError.Code

  init(
    status: String = "status-response-v1.json", botState: BotState? = nil, refusal: Int? = nil,
    lostAs: URLError.Code = .networkConnectionLost
  ) throws {
    self.refusal = refusal
    self.lostAs = lostAs
    refusalBody = try Data(contentsOf: fixturesDir.appending(path: "error-v1.json"))
    var response = try fixtureObject(status)
    if let botState {
      var shown = try #require(response["status"] as? [String: Any])
      shown["bot_state"] = botState.rawValue
      response["status"] = shown
    }
    answers = [
      "/status": try JSONSerialization.data(withJSONObject: response),
      "/settings": try Data(contentsOf: fixturesDir.appending(path: "settings-v1.json")),
    ]
  }

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    if request.httpMethod == "POST" {
      keys.withLock { $0.append(request.value(forHTTPHeaderField: Self.keyHeader)) }
      link.withLock { $0.down = $0.down || $0.dropsAtSend }
    }
    let down = link.withLock { $0.down }
    let refusal = request.httpMethod == "POST" ? self.refusal : nil
    guard !down, let body = refusal == nil ? answers[url.path()] : refusalBody else { throw URLError(lostAs) }
    let response = try #require(HTTPURLResponse(url: url, statusCode: refusal ?? Self.okStatus, httpVersion: "HTTP/1.1",
      headerFields: ["Content-Type": "application/json"]))
    return (body, response)
  }
}

/// The idempotency keys the iPhone screens' model shares with the Mac screens' one (`CommandKeyStore`).
@MainActor
@Suite(.container) struct CommandKeysTests {
  private let bot: LosingBot
  private let address: URL

  init() throws {
    let bot = try LosingBot()
    Container.shared.apiClient.register { APIClient(baseURL: $0.baseURL, token: $0.token, transport: bot) }
    self.bot = bot
    address = try #require(URL(string: "http://bot.test"))
  }

  /// A model that has just turned to the bot: its settings are not read yet.
  private func joined() -> AppModel {
    let model = AppModel()
    model.connection = Connection(address: address)
    return model
  }

  @Test("Each status read names its own address to the key store, so a model that joins it later keeps the keys")
  func readNamesItsAddress() async throws {
    let model = joined()
    let store = Container.shared.commandKeys()
    store.use(try #require(URL(string: "http://other.test")))
    await model.refresh()
    #expect(store.server == address)
  }

  @Test("A lost send pressed again after another model joined the bot goes out under its first key")
  func lostKeyOutlivesAJoin() async {
    let before = joined()
    await before.refresh()
    await before.send(.entryStop(on: true))
    let after = joined()
    await after.refresh()
    await after.send(.entryStop(on: true))
    let keys = bot.keys.withLock { $0 }.compactMap { $0 }
    #expect(keys.count == 2 && Set(keys).count == 1)
  }

  @Test("A send lost with the link rests every command and Start at the first failed read, until a read answers",
    arguments: [true, false])
  func lostSendRestsCommands(start: Bool) async throws {
    let bot = try LosingBot(botState: .stopped)
    Container.shared.apiClient.register { APIClient(baseURL: $0.baseURL, token: $0.token, transport: bot) }
    let model = joined()
    await model.refresh()
    #expect(model.canCommand && model.canStartBot)
    bot.link.withLock { $0.dropsAtSend = true }
    if start { await model.startBot() } else { await model.send(.flattenSymbol("ABCD")) }
    #expect(bot.keys.withLock { $0.count } == 1)
    #expect(model.fetchError == nil, "one failed read shows nothing yet")
    #expect(!model.canCommand && !model.canStartBot && model.linkRest == .noLink)
    bot.link.withLock { $0 = (dropsAtSend: false, down: false) }
    await model.refresh()
    #expect(model.canCommand && model.canStartBot && !model.linkLost)
  }
}

/// What Start's card says when the send brought no start.
@MainActor
@Suite(.container) struct StartNotDoneTests {
  @Test("A Start whose answer was lost says its outcome is not known; only a refused one says it was not sent",
    arguments: [nil, 409, 503])
  func outcome(refusal: Int?) async throws {
    let bot = try LosingBot(botState: .stopped, refusal: refusal)
    Container.shared.apiClient.register { APIClient(baseURL: $0.baseURL, token: $0.token, transport: bot) }
    let model = AppModel()
    model.connection = Connection(address: try #require(URL(string: "http://bot.test")))
    await model.refresh()
    await model.startBot()
    #expect(bot.keys.withLock { $0.count } == 1)
    let note = try #require(model.desk.note(.start))
    let title = String(localized: L10n.Control.startBot)
    let unknown = String(localized: L10n.Notice.outcomeNotKnown(title))
    #expect((note == unknown) == (refusal == nil))
    #expect(note.hasPrefix(String(localized: L10n.Notice.failed(title, String()))) == (refusal != nil))
  }
}

/// A press while the device has no network, and one whose answer was lost: a short line under the card.
@MainActor
@Suite(.container) struct LostLinkLineTests {
  static let pause = OperatorCommand.entryStop(on: true)

  private func model(_ bot: LosingBot) async throws -> AppModel {
    Container.shared.apiClient.register { APIClient(baseURL: $0.baseURL, token: $0.token, transport: bot) }
    let model = AppModel()
    model.connection = Connection(address: try #require(URL(string: "http://bot.test")))
    await model.refresh()
    return model
  }

  private var notSent: String {
    String(localized: CommandCardText.notSentOffline(SignInDevice.current.connectionDevice))
  }

  @Test("Without a network the command was not sent, whether the read before it or the send found that out",
    arguments: [true, false])
  func offline(downBefore: Bool) async throws {
    let bot = try LosingBot(lostAs: .notConnectedToInternet)
    let model = try await model(bot)
    if downBefore { bot.link.withLock { $0.down = true } }
    await model.send(Self.pause)
    #expect(model.desk.note(.command(Self.pause)) == notSent)
    #expect(bot.keys.withLock { $0.isEmpty } == downBefore)
    #expect(Container.shared.commandKeys().keys.unknown.isEmpty, "nothing is left to find out")
  }

  @Test("Start says the same")
  func start() async throws {
    let model = try await model(LosingBot(botState: .stopped, lostAs: .notConnectedToInternet))
    await model.startBot()
    #expect(model.desk.note(.start) == notSent)
  }

  @Test("A lost answer is being checked, and the notice where no card stands names the command")
  func lost() async throws {
    let model = try await model(LosingBot())
    await model.send(Self.pause)
    #expect(model.desk.note(.command(Self.pause)) == String(localized: CommandCardText.checkingSend))
    let named = CommandCardText.named(Board.commandTitle(for: Self.pause), CommandCardText.checkingSend)
    #expect(model.notice?.text == String(localized: named))
  }
}

/// The owner closes Face ID or the passcode after a hold: nothing is sent, and the card says so.
@MainActor
@Suite(.container) struct OwnerDeclinedTests {
  private func model(_ bot: LosingBot) throws -> AppModel {
    Container.shared.apiClient.register { APIClient(baseURL: $0.baseURL, token: $0.token, transport: bot) }
    let model = AppModel()
    model.connection = Connection(address: try #require(URL(string: "http://bot.test")))
    return model
  }

  @Test("A command the owner did not confirm is said under its card and never sent")
  func command() async throws {
    let bot = try LosingBot()
    let model = try model(bot)
    await model.refresh()
    let resume = OperatorCommand.entryStop(on: false)
    await model.send(resume, confirmOwner: { .declined })
    let said = String(localized: L10n.Notice.ownerDeclined(Board.commandTitle(for: resume)))
    #expect(model.desk.note(.command(resume)) == said)
    #expect(bot.keys.withLock { $0 }.isEmpty)
  }

  @Test("So is Start")
  func start() async throws {
    let bot = try LosingBot(status: "status-response-v1.operator-stopped.json")
    let model = try model(bot)
    await model.refresh()
    await model.startBot(confirmOwner: { .declined })
    #expect(model.desk.note(.start) == String(localized: L10n.Notice.ownerDeclined(String(localized: L10n.Control.startBot))))
    #expect(bot.keys.withLock { $0 }.isEmpty)
  }
}

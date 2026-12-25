import Foundation
import Synchronization
import Testing
@testable import Tickr
import TickrKit

/// The bot's API that answers the status and the settings and loses the answer of all else: commands
/// and their receipts too.
private final class LosingBot: APITransport {
  static let keyHeader = "idempotency-key"
  static let okStatus = 200
  let answers: [String: Data]
  /// The idempotency key of each command sent.
  let keys = Mutex<[String?]>([])
  /// The link goes down as the next command is sent; then nothing gets an answer.
  let link = Mutex((dropsAtSend: false, down: false))

  init(status: String = "status-response-v1.json", botState: BotState? = nil) throws {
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
    guard !down, let body = answers[url.path()] else { throw URLError(.networkConnectionLost) }
    let response = try #require(HTTPURLResponse(url: url, statusCode: Self.okStatus, httpVersion: "HTTP/1.1",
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

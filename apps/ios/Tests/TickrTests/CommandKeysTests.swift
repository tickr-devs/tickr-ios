import FactoryTesting
import Foundation
import Testing
@testable import Tickr
import TickrKit

/// A network that reaches nothing.
private struct NoNetwork: APITransport {
  func response(to request: URLRequest) async throws -> (Data, URLResponse) { throw URLError(.notConnectedToInternet) }
}

/// The idempotency keys the iPhone screens' model shares with the Mac screens' one (`CommandKeyStore`).
@MainActor
@Suite(.container) struct CommandKeysTests {
  @Test("Each status read names its own address to the key store, so a model that joins it later keeps the keys")
  func readNamesItsAddress() async throws {
    Container.shared.apiClient.register { APIClient(baseURL: $0.baseURL, token: $0.token, transport: NoNetwork()) }
    let address = try #require(URL(string: "http://bot.test"))
    let model = AppModel()
    model.connection = Connection(address: address)
    let store = Container.shared.commandKeys()
    store.use(try #require(URL(string: "http://other.test")))
    await model.refresh()
    #expect(store.server == address)
  }
}

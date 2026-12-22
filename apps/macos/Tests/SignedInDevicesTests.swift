import FactoryTesting
import Foundation
import Testing
import TickrKit
@testable import TickrScreens

/// The list of signed-in devices: read, signed out once, and read again whatever the answer.
@MainActor
@Suite(.container) struct SignedInDevicesTests {
  /// Answers reads with the recorded list and a DELETE with `status`, and keeps what was asked.
  private actor Bot: APITransport {
    let list: Data
    let status: Int
    private(set) var asked: [String] = []

    init(list: Data, status: Int) {
      self.list = list
      self.status = status
    }

    func response(to request: URLRequest) async throws -> (Data, URLResponse) {
      let url = try #require(request.url)
      let ends = request.httpMethod == "DELETE"
      asked.append((ends ? "DELETE " : "GET ") + url.path() + (url.query().map { "?" + $0 } ?? ""))
      let code = ends ? status : 200
      let refusal = Data(#"{"error":"conflict","cause":"refused","api_version":1}"#.utf8)
      let body = !ends ? list : status == 204 ? Data() : refusal
      return (body, try #require(HTTPURLResponse(url: url, statusCode: code, httpVersion: nil, headerFields: nil)))
    }
  }

  private func recorded() throws -> Data {
    try Data(contentsOf: fixturesDir.appendingPathComponent("devices-v1.json"))
  }

  private func client(_ bot: Bot) -> APIClient { APIClient(transport: bot) }

  @Test func thisDeviceStandsApartFromTheOthers() async throws {
    let bot = Bot(list: try recorded(), status: 204)
    let list = SignedInDevices()
    #expect(!list.exists)
    await list.read(client(bot))
    #expect(list.this?.family == .iPhone)
    #expect(list.others?.count == 3)
    #expect(list.count == 4)
  }

  @Test func aSignOutIsSentOnceAndTheListReadAgain() async throws {
    let bot = Bot(list: try recorded(), status: 204)
    let list = SignedInDevices()
    await list.signOut(.device("abc"), client(bot))
    await list.signOut(.others, client(bot))
    #expect(await bot.asked == ["DELETE /devices?id=abc", "GET /devices", "DELETE /devices?others=1", "GET /devices"])
    #expect(list.failed == nil && list.signingOut == nil)
  }

  @Test func aRefusedSignOutIsSaidAndNotSentAgain() async throws {
    let bot = Bot(list: try recorded(), status: 409)
    let list = SignedInDevices()
    await list.signOut(.others, client(bot))
    #expect(list.failed == .others)
    #expect(await bot.asked == ["DELETE /devices?others=1", "GET /devices"])
    #expect(list.others?.count == 3)
  }
}

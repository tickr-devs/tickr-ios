import FactoryTesting
import Foundation
import Testing
import TickrKit
@testable import TickrScreens

/// The list of signed-in devices: read, signed out once, and read again whatever the answer.
@MainActor
@Suite(.container) struct SignedInDevicesTests {
  /// Answers reads with the recorded list, or with `reads` while it is a refusal, and a DELETE with
  /// `status`; keeps what was asked.
  private actor Bot: APITransport {
    let list: Data
    let status: Int
    private var reads: (status: Int, error: String)?
    private(set) var asked: [String] = []

    init(list: Data, status: Int) {
      self.list = list
      self.status = status
    }

    /// What a read answers from now on: a refusal, or the list again (nil).
    func answerReads(_ refusal: (status: Int, error: String)?) { reads = refusal }

    func response(to request: URLRequest) async throws -> (Data, URLResponse) {
      let url = try #require(request.url)
      let ends = request.httpMethod == "DELETE"
      asked.append((ends ? "DELETE " : "GET ") + url.path() + (url.query().map { "?" + $0 } ?? ""))
      let code = ends ? status : reads?.status ?? 200
      let error = ends ? "conflict" : reads?.error ?? ""
      let refusal = Data(#"{"error":"\#(error)","cause":"refused","api_version":1}"#.utf8)
      let body = code == 200 ? list : code == 204 ? Data() : refusal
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

  @Test func aBotWithoutTheListHasNone() async throws {
    let bot = Bot(list: try recorded(), status: 204)
    let list = SignedInDevices()
    await bot.answerReads((404, "not_found"))
    await list.read(client(bot))
    #expect(list.notServed && !list.exists && list.count == nil && list.error == nil)
    await bot.answerReads(nil)
    await list.read(client(bot))
    #expect(!list.notServed && list.count == 4)
    await bot.answerReads((404, "not_found"))
    await list.read(client(bot))
    #expect(list.notServed && !list.exists && list.this == nil, "a list the bot took away is gone")
  }

  @Test func aFailedReadIsSaidAndKeepsTheList() async throws {
    let bot = Bot(list: try recorded(), status: 204)
    let list = SignedInDevices()
    await list.read(client(bot))
    await bot.answerReads((503, "unavailable"))
    await list.read(client(bot))
    #expect(list.error != nil && list.exists && list.count == 4 && !list.notServed)
    await bot.answerReads(nil)
    await list.read(client(bot))
    #expect(list.error == nil && list.count == 4)
  }

  /// Answers with the recorded list, noting at each read whether a list stood on the screen then.
  private actor Watcher: APITransport {
    let list: Data
    let stands: @MainActor @Sendable () -> Bool
    private(set) var stood: [Bool] = []

    init(list: Data, stands: @escaping @MainActor @Sendable () -> Bool) {
      self.list = list
      self.stands = stands
    }

    func response(to request: URLRequest) async throws -> (Data, URLResponse) {
      stood.append(await stands())
      let url = try #require(request.url)
      return (list, try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)))
    }
  }

  /// Follows the list as a screen does, until its next read answered.
  private func show(_ list: SignedInDevices, _ client: APIClient) async {
    let before = list.readAt
    let screen = Task { await list.follow(client) }
    while list.readAt == before || list.readAt == nil { await Task.yield() }
    screen.cancel()
    await screen.value
  }

  @Test func aScreenShownAgainKeepsTheListUntilItsReadAnswers() async throws {
    let list = SignedInDevices()
    let bot = Watcher(list: try recorded()) { list.exists }
    await show(list, APIClient(transport: bot))
    await show(list, APIClient(transport: bot))
    #expect(await bot.stood == [false, true])
    let elsewhere = try #require(URL(string: "http://127.0.0.1:1"))
    await show(list, APIClient(baseURL: elsewhere, transport: bot))
    #expect(await bot.stood == [false, true, false], "another address is another account's list")
  }

  @Test func aListIsNotShownPastItsSignIn() async throws {
    let name = UUID().uuidString
    let defaults = try #require(UserDefaults(suiteName: name))
    defer { defaults.removePersistentDomain(forName: name) }
    let signIn = SignInState(signedIn: true, defaults: defaults)
    Container.shared.signInState.register { signIn }
    let list = SignedInDevices()
    let bot = Watcher(list: try recorded()) { list.exists }
    await show(list, APIClient(transport: bot))
    signIn.signedOut()
    await show(list, APIClient(transport: bot))
    #expect(await bot.stood == [false, false])
  }
}

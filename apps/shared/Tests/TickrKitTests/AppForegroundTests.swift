import FactoryTesting
import Foundation
import Testing
@testable import TickrKit

/// Reads cut by a suspension and reads on a connection that died while the app was away
/// (`AppForeground`, `APIClient.perform` and `APIClient.answer`).
@Suite(.container) struct AppForegroundTests {
  private func client(_ transport: ScriptedTransport) -> APIClient {
    APIClient(baseURL: BotAddress.url, token: "t", transport: transport)
  }

  /// The answer `status()` gets for a body that is no status: proof that the read was answered.
  private func isUnreadable(_ error: any Error) -> Bool {
    if case .unreadable = error as? APIError { return true }
    return false
  }

  /// Returns once a read waits for the app to come back.
  private func waiting(_ foreground: AppForeground) async {
    while foreground.waiters == .zero { await Task.yield() }
  }

  private func isUnreachable(_ error: any Error) -> Bool {
    if case .unreachable = error as? APIError { return true }
    return false
  }

  @Test func readCutInTheBackgroundWaitsAndIsSentAgainInFront() async {
    let foreground = Container.shared.appForeground()
    let transport = ScriptedTransport([.failure(.networkConnectionLost), .http(APIClient.ok, "{}")])
    transport.whileSending { foreground.wentToBackground() }
    let client = client(transport)
    let read = Task { try await client.status() }
    await waiting(foreground)
    #expect(transport.sent.count == 1)
    foreground.cameToFront()
    await #expect(performing: { try await read.value }, throws: isUnreadable)
    #expect(transport.sent.count == 2)
  }

  @Test func readSentAgainCarriesATokenTakenAnew() async throws {
    let foreground = Container.shared.appForeground()
    let clock = TestClock()
    let renewals = ScriptedTransport([.http(APIClient.ok, sessionJSON("a2", "r2"))])
    let bot = BotSession(keychain: Keychain(items: MemoryKeychain()), transport: renewals, keys: MemoryKeys(), now: { clock.now })
    await bot.signedIn(try signedInAnswer("a1", "r1"))
    let reads = ScriptedTransport([.failure(.networkConnectionLost), .http(APIClient.ok, "{}")])
    reads.whileSending {
      foreground.wentToBackground()
      // Away for longer than the access token lives.
      clock.advance(900)
    }
    let client = APIClient(baseURL: BotAddress.url, session: bot, transport: reads)
    let read = Task { try await client.status() }
    await waiting(foreground)
    foreground.cameToFront()
    await #expect(performing: { try await read.value }, throws: isUnreadable)
    #expect(reads.sent.map { $0.value(forHTTPHeaderField: "Authorization") } == ["Bearer a1", "Bearer a2"])
    #expect(renewals.sent.count == 1)
  }

  @Test func readFailedInTheForegroundIsNotSentAgain() async {
    let transport = ScriptedTransport([.failure(.networkConnectionLost), .http(APIClient.ok, "{}")])
    await #expect(performing: { try await client(transport).status() }, throws: isUnreachable)
    #expect(transport.sent.count == 1)
  }

  @Test func commandCutInTheBackgroundIsNeverSentAgain() async {
    let foreground = Container.shared.appForeground()
    let transport = ScriptedTransport([.failure(.networkConnectionLost), .http(APIClient.ok, "{}")])
    transport.whileSending {
      foreground.wentToBackground()
      foreground.cameToFront()
    }
    await #expect(performing: { try await client(transport).startBot() }, throws: isUnreachable)
    #expect(transport.sent.count == 1)
  }

  @Test func readThatLeftNoByteIsSentOnceMore() async {
    let transport = ScriptedTransport([.unsent(.networkConnectionLost), .http(APIClient.ok, "{}")])
    await #expect(performing: { try await client(transport).status() }, throws: isUnreadable)
    #expect(transport.sent.count == 2)
  }

  @Test func readUnsentTwiceFailsAsUnreachable() async {
    let transport = ScriptedTransport([.unsent(.networkConnectionLost), .unsent(.networkConnectionLost)])
    await #expect(performing: { try await client(transport).status() }, throws: isUnreachable)
    #expect(transport.sent.count == 2)
  }

  @Test func readWithNoNetworkIsNotSentAgain() async {
    let transport = ScriptedTransport([.unsent(.notConnectedToInternet), .http(APIClient.ok, "{}")])
    await #expect(throws: APIError.self) { try await client(transport).status() }
    #expect(transport.sent.count == 1)
  }

  @Test func commandThatLeftNoByteIsNeverSentAgain() async {
    let transport = ScriptedTransport([.unsent(.networkConnectionLost), .http(APIClient.ok, "{}")])
    await #expect(throws: (any Error).self) { try await client(transport).startBot() }
    #expect(transport.sent.count == 1)
  }

  @Test func waitForTheFrontEndsWhenTheAppComesBack() async throws {
    let foreground = AppForeground()
    foreground.wentToBackground()
    let wait = Task { try await foreground.inFront() }
    await waiting(foreground)
    foreground.cameToFront()
    try await wait.value
    #expect(foreground.waiters == .zero)
  }

  @Test func waitForTheFrontEndsWhenItsTaskIsCancelled() async {
    let foreground = AppForeground()
    foreground.wentToBackground()
    let wait = Task { try await foreground.inFront() }
    await waiting(foreground)
    wait.cancel()
    await #expect(throws: CancellationError.self) { try await wait.value }
    #expect(foreground.waiters == .zero)
  }

  @Test func inFrontTheWaitEndsAtOnce() async throws {
    let foreground = AppForeground()
    try await foreground.inFront()
    #expect(foreground.waiters == .zero)
  }
}

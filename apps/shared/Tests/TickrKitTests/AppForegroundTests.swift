import FactoryTesting
import Foundation
import Testing
@testable import TickrKit

/// Reads cut by a suspension and reads on a connection that died while the app was away
/// (`AppForeground`, `APIClient.answer`).
@Suite(.container) struct AppForegroundTests {
  private func client(_ transport: ScriptedTransport) -> APIClient {
    APIClient(baseURL: BotAddress.url, token: "t", transport: transport)
  }

  /// The answer `status()` gets for a body that is no status: proof that the read was answered.
  private func isUnreadable(_ error: any Error) -> Bool {
    if case .unreadable = error as? APIError { return true }
    return false
  }

  private func isUnreachable(_ error: any Error) -> Bool {
    if case .unreachable = error as? APIError { return true }
    return false
  }

  @Test func readCutInTheBackgroundIsSentAgainInFront() async {
    let foreground = Container.shared.appForeground()
    let transport = ScriptedTransport([.failure(.networkConnectionLost), .http(APIClient.ok, "{}")])
    transport.whileSending {
      foreground.wentToBackground()
      Task { foreground.cameToFront() }
    }
    await #expect(performing: { try await client(transport).status() }, throws: isUnreadable)
    #expect(transport.sent.count == 2)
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
    let waiting = Task { try await foreground.inFront() }
    foreground.cameToFront()
    try await waiting.value
    #expect(foreground.leftSince(.zero))
  }

  @Test func waitForTheFrontEndsWhenItsTaskIsCancelled() async {
    let foreground = AppForeground()
    foreground.wentToBackground()
    let waiting = Task { try await foreground.inFront() }
    waiting.cancel()
    await #expect(throws: CancellationError.self) { try await waiting.value }
  }
}

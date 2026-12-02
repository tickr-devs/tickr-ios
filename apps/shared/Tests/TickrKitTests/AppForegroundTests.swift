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

  @Test func readCutWhileTheAppLeftIsCancelled() async {
    let transport = ScriptedTransport([.failure(.networkConnectionLost)])
    transport.whileSending { Container.shared.appForeground().left() }
    await #expect(throws: CancellationError.self) { try await client(transport).status() }
  }

  @Test func readFailedInTheForegroundStaysAFailure() async {
    let transport = ScriptedTransport([.failure(.networkConnectionLost)])
    await #expect {
      try await client(transport).status()
    } throws: { error in
      if case .unreachable = error as? APIError { return true }
      return false
    }
  }

  @Test func readThatLeftNoByteIsSentOnceMore() async {
    let transport = ScriptedTransport([.unsent(.networkConnectionLost), .http(APIClient.ok, "{}")])
    await #expect {
      try await client(transport).status()
    } throws: { error in
      if case .unreadable = error as? APIError { return true }
      return false
    }
    #expect(transport.sent.count == 2)
  }

  @Test func readUnsentTwiceFailsAsUnsent() async {
    let transport = ScriptedTransport([.unsent(.networkConnectionLost), .unsent(.networkConnectionLost)])
    await #expect {
      try await client(transport).status()
    } throws: { error in
      if case .unreachable = error as? APIError { return true }
      return false
    }
    #expect(transport.sent.count == 2)
  }

  @Test func commandIsNeverSentAgain() async {
    let transport = ScriptedTransport([.unsent(.networkConnectionLost), .http(APIClient.ok, "{}")])
    await #expect(throws: (any Error).self) { try await client(transport).startBot() }
    #expect(transport.sent.count == 1)
  }
}

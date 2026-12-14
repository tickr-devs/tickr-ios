import Foundation
import Testing
@testable import TickrKit

@Suite("A position the bot is selling is no missing-stop alarm")
struct CloseCoverTests {
  @Test func aSellingCloseCoversItsMissingStop() throws {
    let response = try Wire.decoder().decode(StatusResponseV1.self,
      from: fixture("status-response-v1.close-selling.json"))
    let status = try #require(response.status)
    let position = try #require(status.positions.first)
    #expect(position.stop.state == .missing)
    #expect(status.isClosing("ABCD"))
    #expect(status.isCovered(position))
    #expect(status.coverState(position) == .pending)
    let headline = Headline.make(response: response, readFailed: false)
    #expect(headline.severity == .attention)
    #expect(headline.text == String(localized: L10n.headlineClosing("ABCD")))
    // The ticker's stop event says the close, amber, not a red missing stop.
    let open = String(localized: L10n.tagOpen)
    let stop = try #require(Board.events(status).first { $0.text.hasPrefix("ABCD ") && $0.tag != open })
    #expect(stop.tone == .amber)
    #expect(stop.tag == String(localized: CloseStepText.closing))
  }

  @Test func aStuckCloseIsNotClosing() throws {
    let response = try Wire.decoder().decode(StatusResponseV1.self,
      from: fixture("status-response-v1.close-refused.json"))
    let status = try #require(response.status)
    #expect(!status.isClosing("ABCD"))
    let position = try #require(status.positions.first)
    #expect(status.coverState(position) == position.stop.state)
  }
}

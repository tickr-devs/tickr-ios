import Foundation
import Testing
@testable import TickrKit

@Suite struct HeadlineTests {
  func response(_ name: String) throws -> StatusResponseV1 {
    try Wire.decoder().decode(StatusResponseV1.self, from: fixture(name))
  }

  @Test("An open, protected position is calm, and the headline says what the bot holds, not the refusal")
  func ordinaryBlockIsCalm() throws {
    let headline = Headline.make(response: try response("status-response-v1.json"), readFailed: false)
    #expect(headline.severity == .ok)
    #expect(headline.text == "Holding 1 position")
    #expect(headline.detail == "stop verified")
  }

  @Test func blockNeedingTheOperatorIsAttention() throws {
    let calm = try fixture("status-response-v1.json")
    let text = try #require(String(data: calm, encoding: .utf8))
      .replacingOccurrences(of: "\"attention\": false", with: "\"attention\": true")
    let response = try Wire.decoder().decode(StatusResponseV1.self, from: Data(text.utf8))
    #expect(response.status?.entryBlock?.attention == true)
    let headline = Headline.make(response: response, readFailed: false)
    #expect(headline.severity == .attention)
    #expect(headline.detail == "1 open · 1 protected")
  }

  @Test func allowedIsOK() throws {
    let headline = Headline.make(response: try response("status-response-v1.minimal.json"), readFailed: false)
    #expect(headline == Headline(text: "Entries allowed.", severity: .ok, detail: "No open position"))
  }

  @Test(arguments: ["status-response-v1.stale.json", "status-response-v1.unavailable.json"])
  func staleAndUnavailableAreAlarms(name: String) throws {
    #expect(Headline.make(response: try response(name), readFailed: false).severity == .alarm)
  }

  @Test func failedReadWinsOverOldResponse() throws {
    let headline = Headline.make(response: try response("status-response-v1.minimal.json"), readFailed: true)
    #expect(headline.severity == .alarm)
    #expect(headline.text == String(localized: L10n.headlineNoConnection))
  }

  @Test("A failed read's headline is plain words: no address, port or system error in it")
  func failedReadHeadlineHasNoTechnicalDetail() {
    let headline = Headline.make(response: nil, readFailed: true)
    #expect(headline.text == "Can't reach the bot. Entry status unknown.")
  }

  /// A stale status read again is older but no new state: its pulse key stays, though its text
  /// counts the age.
  @Test func staleStatusReadAgainKeepsItsPulse() throws {
    let older = try #require(String(data: try fixture("status-response-v1.stale.json"), encoding: .utf8))
      .replacingOccurrences(of: "\"age_seconds\": \"42.500\"", with: "\"age_seconds\": \"43.500\"")
    let first = Headline.make(response: try response("status-response-v1.stale.json"), readFailed: false)
    let second = Headline.make(
      response: try Wire.decoder().decode(StatusResponseV1.self, from: Data(older.utf8)), readFailed: false)
    #expect(first.text != second.text)
    #expect(first.pulse == .stale)
    #expect(second.pulse == first.pulse)
  }

  @Test func freshHeadlinePulsesOnItsText() throws {
    let headline = Headline.make(response: try response("status-response-v1.minimal.json"), readFailed: false)
    #expect(headline.pulse == .text(headline.text))
  }
}

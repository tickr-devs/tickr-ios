import Foundation
import Testing
@testable import TickrKit

@Suite("How a row says a position's stop while the bot answers and while it is silent")
struct StopSaidTests {
  @Test("A silent bot's working stop is amber with the time of its last check, never verified")
  func aSilentBotsStopIsNotVerified() throws {
    let status = try Wire.decoder().decode(StatusV1.self, from: fixture("status-v1.example.json"))
    let position = try #require(status.positions.first { $0.stop.state == .verified })
    let read = try #require(status.freshness.lastBrokerReadAt?.date)
    #expect(status.stopSaid(position, current: true)
      == StatusV1.StopSaid(state: .verified, title: String(localized: L10n.stateVerified)))
    #expect(status.stopSaid(position, current: false)
      == StatusV1.StopSaid(state: .pending, title: String(localized: L10n.stateChecked(ClockText.seconds(read)))))
  }

  @Test("What the chart says of the held position's stop follows the same rule")
  func theChartsHolding() throws {
    let status = try Wire.decoder().decode(StatusV1.self, from: fixture("status-v1.example.json"))
    let position = try #require(status.positions.first { $0.stop.state == .verified })
    for current in [true, false] {
      let holding = ChartHolding(position, in: status, current: current)
      let said = status.stopSaid(position, current: current)
      #expect(holding.coverState == said.state)
      #expect(holding.coverTitle == said.title)
      // The line at the stop's price stays a working stop's.
      #expect(holding.isProtected)
    }
  }

  @Test("Without a time of the last check a silent bot's stop is still amber, its time a dash")
  func noTimeOfTheLastCheck() throws {
    let sample = try #require(String(data: fixture("status-v1.example.json"), encoding: .utf8))
    let unread = sample.replacingOccurrences(
      of: #""last_broker_read_at": "[^"]*""#, with: #""last_broker_read_at": null"#, options: .regularExpression)
    let status = try Wire.decoder().decode(StatusV1.self, from: Data(unread.utf8))
    #expect(status.freshness.lastBrokerReadAt == nil)
    let position = try #require(status.positions.first { $0.stop.state == .verified })
    #expect(status.stopSaid(position, current: false)
      == StatusV1.StopSaid(state: .pending, title: String(localized: L10n.stateChecked(ApiText.missing))))
  }

  @Test("A stop the bot watches itself is amber under its own name once the read fails, with no broker's time")
  func watchedStop() throws {
    let response = try Wire.decoder().decode(StatusResponseV1.self, from: fixture("status-response-v1.watched-stop.json"))
    let status = try #require(response.status)
    let position = try #require(status.positions.first { $0.stop.state == .watched })
    let name = String(localized: L10n.stateWatched)
    #expect(status.stopSaid(position, current: true) == StatusV1.StopSaid(state: .watched, title: name))
    #expect(status.stopSaid(position, current: false) == StatusV1.StopSaid(state: .pending, title: name))
  }

  @Test("An unknown stop is said the same by a silent bot's last status")
  func unknownStop() throws {
    let sample = try #require(String(data: fixture("status-v1.example.json"), encoding: .utf8))
    let status = try Wire.decoder().decode(StatusV1.self, from: Data(
      sample.replacingOccurrences(of: #""state": "verified""#, with: #""state": "unknown""#).utf8))
    let position = try #require(status.positions.first { $0.stop.state == .unknown })
    #expect(status.stopSaid(position, current: false) == status.stopSaid(position, current: true))
    #expect(status.stopSaid(position, current: false).state == .unknown)
  }

  @Test("A sale and a missing stop are said the same by a silent bot's last status")
  func aSilentBotKeepsItsAlarms() throws {
    let closing = try #require(try CloseCoverTests().served(fences: ["closing:t1"]).status)
    let sold = try #require(closing.positions.first)
    #expect(closing.stopSaid(sold, current: false) == closing.stopSaid(sold, current: true))
    let bare = try #require(try CloseCoverTests().served(fences: ["closing:t1", "stop-rejected:t1"]).status)
    let open = try #require(bare.positions.first)
    #expect(bare.stopSaid(open, current: false)
      == StatusV1.StopSaid(state: .missing, title: String(localized: L10n.stateMissing)))
  }
}

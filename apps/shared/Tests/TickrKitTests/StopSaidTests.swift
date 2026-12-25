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

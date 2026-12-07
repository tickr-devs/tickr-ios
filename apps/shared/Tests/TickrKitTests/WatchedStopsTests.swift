import Foundation
import Testing
@testable import TickrKit

/// A stop the bot watches itself protects only while the bot runs (`StatusResponseV1.shown`).
@Suite struct WatchedStopsTests {
  func response(stale: Bool, botState: BotState = .running) throws -> StatusResponseV1 {
    let text = try #require(String(data: try fixture("status-response-v1.watched-stop.json"), encoding: .utf8))
    let edited = text.replacingOccurrences(of: #""stale": false"#, with: #""stale": \#(stale)"#)
      .replacingOccurrences(of: #""bot_state": "running""#, with: #""bot_state": "\#(botState.rawValue)""#)
    return try Wire.decoder().decode(StatusResponseV1.self, from: Data(edited.utf8))
  }

  @Test("A fresh status keeps the bot's watched stop as protection")
  func fresh() throws {
    let shown = try response(stale: false).shown
    #expect(shown.status?.positions.map(\.stop.state) == [.watched])
    #expect(shown.status?.positions.allSatisfy(\.stop.state.isProtected) == true)
  }

  @Test("A stale status shows the watched stop as missing, everything else as read")
  func stale() throws {
    let read = try response(stale: true)
    #expect(read.stale)
    let shown = read.shown
    #expect(shown.status?.positions.map(\.stop.state) == [.missing])
    #expect(shown.status?.positions.map(\.stop.price) == read.status?.positions.map(\.stop.price))
    #expect(shown.status?.position?.stop.state != .watched)
    #expect(shown.servedAt == read.servedAt && shown.stale)
  }

  @Test("A bot that is not running shows the watched stop as missing", arguments: [BotState.starting, .stopping, .stopped])
  func notRunning(_ state: BotState) throws {
    let read = try response(stale: false, botState: state)
    #expect(read.status?.botState == state)
    let shown = read.shown
    #expect(shown.status?.positions.map(\.stop.state) == [.missing])
    #expect(shown.status?.positions.map(\.stop.price) == read.status?.positions.map(\.stop.price))
    #expect(shown.status?.positions.contains(where: \.stop.state.isProtected) == false)
  }

  @Test("The holding headline does not call the bot's own stop verified")
  func holdingHeadline() throws {
    let headline = Headline.make(response: try response(stale: false).shown, readFailed: false)
    #expect(headline.detail == "watched by the bot")
  }
}

import Foundation
import Testing
@testable import TickrKit

/// The Live Activity keys the bot added after version 1 shipped: who watches each stop and the
/// silent bot's footnote, read as sent and nil from an older bot.
@Suite struct LiveActivityWireTests {
  @Test func theWatchedStopAndTheSilentFootnoteAreReadAsTheBotSentThem() throws {
    let document = try Wire.decoder().decode(LiveActivityV1.self, from: fixture("live-activity-v1.silent-watched.json"))
    let content = try #require(document.content)
    #expect(content.silentStopsSent == .noBroker)
    #expect(content.positions.map(\.stopWatched) == [true])
    let calm = try Wire.decoder().decode(LiveActivityV1.self, from: fixture("live-activity-v1.json"))
    #expect(calm.content?.silentStopsSent == nil)
    #expect(calm.content?.positions.map(\.stopWatched) == [false])
    let older = #"{"symbol":"A","last":"1","stop":"0.9","target":null,"unrealized_cents":5,"stop_verified":true}"#
    #expect(try JSONDecoder().decode(ActivityPosition.self, from: Data(older.utf8)).stopWatched == nil)
  }

  @Test func aCardTheAppStartsListensOnTheLiveCardsChannelOfItsEnvironment() throws {
    let live = try Wire.decoder().decode(LiveActivityV1.self, from: fixture("live-activity-v1.json"))
    #expect(live.channel(for: .development) == "dHN0LXNyY2gtY2hubA==")
    #expect(live.channel(for: .production) == nil)
    #expect(live.channel(for: nil) == nil)
    let none = try Wire.decoder().decode(LiveActivityV1.self, from: fixture("live-activity-v1.none.json"))
    #expect(none.channels.isEmpty && none.channel(for: .development) == nil)
    let older = #"{"active":false,"content":null,"api_version":1}"#
    #expect(try Wire.decoder().decode(LiveActivityV1.self, from: Data(older.utf8)).channels.isEmpty)
  }
}

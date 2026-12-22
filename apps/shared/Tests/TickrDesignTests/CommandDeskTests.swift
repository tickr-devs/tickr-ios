import FactoryTesting
import Foundation
import Testing
@testable import TickrDesign
import TickrKit

/// What the bot's cards show for the bot's state and the commands on their way.
@MainActor
@Suite(.container) struct CommandDeskTests {
  private func response(_ state: String, stale: Bool = false) throws -> StatusResponseV1 {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../tests/api/fixtures/status-response-v1.json").standardizedFileURL
    var json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    var status = try #require(json["status"] as? [String: Any])
    status["bot_state"] = state
    json["status"] = status
    json["stale"] = stale
    return try JSONDecoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: json))
  }

  @Test("A stopped bot shows Start, never a dead Pause; a stopping or starting one its progress")
  func cards() throws {
    let desk = CommandDesk()
    func cards(_ state: String, canStart: Bool = false) throws -> CommandDesk.Cards {
      try desk.cards(response(state), sending: nil, starting: false, canStart: canStart)
    }
    #expect(try cards("running") == .entriesAndStop)
    #expect(try cards("stopping") == .stop)
    #expect(try cards("starting") == .start)
    #expect(try cards("stopped", canStart: true) == .start)
    #expect(try cards("stopped") == .none)
    #expect(try desk.stop(sending: nil, response("stopping")).phase == .loading)
    #expect(try desk.stop(sending: nil, response("stopping", stale: true)).phase == .ready, "a stale status proves nothing")
  }

  @Test("What went wrong stays under its card until the next press")
  func notes() {
    let desk = CommandDesk()
    let press = CommandPress.command(.entryStop(on: true))
    desk.failed(press, "cause")
    #expect(desk.note(press) == "cause" && desk.note(.start) == nil)
    desk.pressed()
    #expect(desk.note(press) == nil)
  }

  @Test("While the owner is asked the card says so, not that it waits for the bot")
  func asking() {
    let desk = CommandDesk()
    let press = CommandPress.command(.entryStop(on: false))
    desk.asking = press
    #expect(desk.phase(press, sending: true) == .loading)
    #expect(desk.line(press).key == ButtonText.confirming.key)
    #expect(desk.line(.start).key == ButtonText.waiting.key)
    desk.asking = nil
    #expect(desk.line(press).key == ButtonText.waiting.key)
    #expect(desk.phase(press, sending: false) == .ready)
  }

  @Test("A card tells its outcome only while it is on screen")
  func onScreen() {
    let desk = CommandDesk()
    desk.appeared(.start)
    desk.appeared(.start)
    desk.disappeared(.start)
    #expect(desk.shows(.start))
    desk.disappeared(.start)
    #expect(!desk.shows(.start))
  }
}

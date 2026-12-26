import Foundation
import Testing
@testable import TickrKit

@Suite("When the bot's last told state is not known to hold")
struct UnheardBotTests {
  private func response(stale: Bool, state: String) throws -> StatusResponseV1 {
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("status-response-v1.stale.json"))
      as? [String: Any])
    var status = try #require(object["status"] as? [String: Any])
    status["bot_state"] = state
    object["status"] = status
    object["stale"] = stale
    return try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: object))
  }

  @Test("A running bot is heard only by a fresh status that the newest read brought")
  func running() throws {
    #expect(try !response(stale: false, state: "running").unheard(readFailed: false))
    #expect(try response(stale: true, state: "running").unheard(readFailed: false))
    #expect(try response(stale: false, state: "running").unheard(readFailed: true))
  }

  @Test("A bot that said it stopped stays stopped without a connection")
  func stopped() throws {
    #expect(try !response(stale: false, state: "stopped").unheard(readFailed: true))
  }
}

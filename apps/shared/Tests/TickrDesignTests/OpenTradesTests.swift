import Foundation
import Testing
@testable import TickrDesign
import TickrKit

/// Which trade a close card sells.
@MainActor
@Suite struct OpenTradesTests {
  /// The bot's example status with `positions` in place of its own.
  private func response(_ positions: ([String: Any]) -> [[String: Any]]) throws -> StatusResponseV1 {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../tests/api/fixtures/status-response-v1.json").standardizedFileURL
    var json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    var status = try #require(json["status"] as? [String: Any])
    let first = try #require((status["positions"] as? [[String: Any]])?.first)
    status["positions"] = positions(first)
    json["status"] = status
    json["stale"] = false
    return try JSONDecoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: json))
  }

  /// The bot sold the position and bought its symbol again.
  private func bought() throws -> StatusResponseV1 {
    try response { [$0.merging(["opened_at": "2030-01-02T15:00:00.000Z"]) { $1 }] }
  }

  /// The close card's trade with `shown` on screen, after `desk` read `response`.
  private func card(_ desk: CommandDesk, _ response: StatusResponseV1, of shown: String) -> String {
    desk.read(response)
    return desk.tradeID(desk.close(of: shown, sending: nil, response))
  }

  @Test("The same symbol bought again between two reads gets another close card")
  func boughtBetweenReads() throws {
    let desk = CommandDesk()
    let open = try response { [$0] }
    let symbol = try #require(open.status?.positions.first?.symbol)
    let first = card(desk, open, of: symbol)
    #expect(card(desk, open, of: symbol) == first)
    #expect(try card(desk, bought(), of: symbol) != first)
  }

  @Test("A sold position keeps its card while that shows done; bought again it gets another")
  func soldThenBought() throws {
    let desk = CommandDesk()
    let open = try response { [$0] }
    let symbol = try #require(open.status?.positions.first?.symbol)
    let first = card(desk, open, of: symbol)
    desk.finish(.command(.flattenSymbol(symbol)))
    #expect(try card(desk, response { _ in [] }, of: "NEXT") == first)
    #expect(try card(desk, bought(), of: symbol) != first)
  }
}

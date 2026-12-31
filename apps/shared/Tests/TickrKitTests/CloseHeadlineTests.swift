import Foundation
import Testing
@testable import TickrKit

@Suite("The headline of closes under way")
struct CloseHeadlineTests {
  @Test("The headline names every close under way or waiting: two by name, from three on their number", arguments: [
    (["ABCD"], "selling", "Closing ABCD"),
    (["ABCD", "EFGH"], "cancelling_stop", "Closing ABCD and EFGH"),
    (["ABCD", "EFGH", "IJKL"], "selling", "Closing 3 positions"),
    (["ABCD"], "stop_unconfirmed", "ABCD: the close is waiting"),
    (["ABCD", "EFGH"], "stop_unconfirmed", "ABCD and EFGH: the closes are waiting"),
    (["ABCD", "EFGH", "IJKL"], "stop_unconfirmed", "3 closes are waiting"),
  ])
  func everyCloseIsNamed(symbols: [String], step: String, says: String) throws {
    let headline = try headline(symbols.map { ($0, "0") }, step: step)
    #expect(headline.text == says)
    #expect(headline.severity == .attention)
  }

  @Test("The line under waiting closes says when any of them sold a part", arguments: [
    ("0", "0", "Nothing is sold yet. Look in the broker app."), ("0", "4", "Nothing more is sold. Look in the broker app."),
    ("4", "0", "Nothing more is sold. Look in the broker app."),
  ])
  func partSold(first: String, second: String, says: String) throws {
    #expect(try headline([("ABCD", first), ("EFGH", second)], step: "stop_unconfirmed").detail == says)
  }

  /// The headline with a close at `step` of each symbol, which has sold so many shares.
  private func headline(_ closes: [(symbol: String, sold: String)], step: String) throws -> Headline {
    let waits = step == "stop_unconfirmed"
    let response = try CloseCoverTests().served(fences: []) { status in
      let position = (status["positions"] as? [[String: Any]])?.first ?? [:]
      let stop: [String: Any] = ["state": waits ? "unknown" : "missing", "price": NSNull(), "client_order_id": NSNull()]
      status["positions"] = closes.map { position.merging(["symbol": $0.symbol, "stop": stop]) { _, new in new } }
      status["closes"] = closes.map {
        ["symbol": $0.symbol, "step": step, "sold_quantity": $0.sold,
          "since": waits ? "2026-11-16T15:00:00.000Z" as Any : NSNull()] as [String: Any]
      }
    }
    return Headline.make(response: response, readFailed: false)
  }
}

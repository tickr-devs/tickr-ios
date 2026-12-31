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
    let response = try CloseCoverTests().served(fences: []) { status in
      let position = (status["positions"] as? [[String: Any]])?.first ?? [:]
      let stop: [String: Any] = ["state": step == "stop_unconfirmed" ? "unknown" : "missing",
        "price": NSNull(), "client_order_id": NSNull()]
      status["positions"] = symbols.map { position.merging(["symbol": $0, "stop": stop]) { _, new in new } }
      status["closes"] = symbols.map {
        ["symbol": $0, "step": step, "sold_quantity": "0",
          "since": step == "stop_unconfirmed" ? "2026-11-16T15:00:00.000Z" as Any : NSNull()] as [String: Any]
      }
    }
    let headline = Headline.make(response: response, readFailed: false)
    #expect(headline.text == says)
    #expect(headline.severity == .attention)
  }
}

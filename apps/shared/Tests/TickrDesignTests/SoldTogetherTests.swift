import Foundation
import Testing
@testable import TickrDesign
import TickrKit

@Suite("The notice of sales that belong together names every one and their sum")
struct SoldTogetherTests {
  /// The sample's status with `open` positions, `closes` of them under way at a step, and the trades
  /// `sold`, each with its result.
  private func status(open: [String], closes: [String: String], sold: [String: String] = [:]) throws -> StatusV1 {
    let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../../tests/api/fixtures/status-response-v1.json").standardizedFileURL
    var json = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    var status = try #require(json["status"] as? [String: Any])
    let position = try #require((status["positions"] as? [[String: Any]])?.first)
    let trade = try #require((status["trades_today"] as? [[String: Any]])?.first)
    status["positions"] = open.map { position.merging(["symbol": $0]) { $1 } }
    status["closes"] = closes.map {
      ["symbol": $0.key, "step": $0.value, "sold_quantity": "0", "since": NSNull()] as [String: Any]
    }
    status["trades_today"] = sold.map {
      trade.merging(["symbol": $0.key, "result_gross_usd": $0.value, "exit_price": "29.09"]) { $1 }
    }
    json["status"] = status
    let data = try JSONSerialization.data(withJSONObject: json)
    return try #require(try JSONDecoder().decode(StatusResponseV1.self, from: data).status)
  }

  private func title(_ trades: [Trade], pastDay: Bool = false) -> String? {
    SoldWords(trades, pastDay: pastDay).map { String(localized: $0.title) }
  }

  @Test("Close all that ends over two reads: the last notice names both sales and their sum")
  func oneByOne() throws {
    var group = SoldTogether()
    let both = try status(open: ["MVLD", "QRTZ"], closes: ["MVLD": "selling", "QRTZ": "selling"])
    let one = try status(open: ["QRTZ"], closes: ["QRTZ": "selling"], sold: ["MVLD": "155.42"])
    let none = try status(open: [], closes: [:], sold: ["MVLD": "155.42", "QRTZ": "47.75"])
    #expect(group.read(previous: nil, fresh: both).isEmpty)
    let first = group.read(previous: both, fresh: one)
    #expect(title(first) == "MVLD sold at 29.09 · \(Money.unbroken("+$155.42"))")
    #expect(SoldWords(first, pastDay: false)?.detail == nil)
    #expect(group.read(previous: one, fresh: one).isEmpty, "said once")
    let all = group.read(previous: one, fresh: none)
    #expect(title(all) == "2 positions closed · \(Money.unbroken("+$203.17"))")
    #expect(title(all, pastDay: true) == "Today: 2 positions closed · \(Money.unbroken("+$203.17"))")
    #expect(SoldWords(all, pastDay: false)?.detail
      == "MVLD \(Money.unbroken("+$155.42")) · QRTZ \(Money.unbroken("+$47.75"))")
    #expect(group.read(previous: none, fresh: none).isEmpty)
  }

  @Test("A sale after the others ended, or beside a stuck close, is a notice of its own", arguments: [
    [:], ["KLMN": "refused"],
  ])
  func apart(left: [String: String]) throws {
    var group = SoldTogether()
    let open = Array(left.keys)
    let first = try status(open: open + ["MVLD"], closes: left.merging(["MVLD": "selling"]) { $1 })
    let between = try status(open: open + ["QRTZ"], closes: left, sold: ["MVLD": "155.42"])
    let second = try status(open: open + ["QRTZ"], closes: left.merging(["QRTZ": "selling"]) { $1 },
      sold: ["MVLD": "155.42"])
    let end = try status(open: open, closes: left, sold: ["MVLD": "155.42", "QRTZ": "-47.75"])
    #expect(group.read(previous: first, fresh: between).map(\.symbol) == ["MVLD"])
    #expect(group.read(previous: between, fresh: second).isEmpty)
    #expect(group.read(previous: second, fresh: end).map(\.symbol) == ["QRTZ"])
  }

  @Test("A sale of the bot read before is never summed with those of the next one")
  func anotherBot() throws {
    var group = SoldTogether()
    let both = try status(open: ["MVLD", "QRTZ"], closes: ["MVLD": "selling", "QRTZ": "selling"])
    let one = try status(open: ["QRTZ"], closes: ["QRTZ": "selling"], sold: ["MVLD": "155.42"])
    #expect(group.read(previous: both, fresh: one).map(\.symbol) == ["MVLD"])
    group.forget()
    let next = try status(open: ["KLMN"], closes: ["KLMN": "selling"])
    #expect(group.read(previous: nil, fresh: next).isEmpty)
    let end = try status(open: [], closes: [:], sold: ["KLMN": "12.50"])
    #expect(group.read(previous: next, fresh: end).map(\.symbol) == ["KLMN"])
  }

  @Test("No sale, no words") func nothing() { #expect(title([]) == nil) }
}

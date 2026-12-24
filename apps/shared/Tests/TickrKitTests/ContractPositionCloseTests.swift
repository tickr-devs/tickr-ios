import Foundation
import Testing
@testable import TickrKit

@Suite("Contract: the step of each position close under way or stuck")
struct ContractPositionCloseTests {
  @Test func aSellingCloseDecodes() throws {
    let response = try Wire.decoder().decode(StatusResponseV1.self,
      from: fixture("status-response-v1.close-selling.json"))
    let status = try #require(response.status)
    let close = try #require(status.close(of: "ABCD"))
    #expect(close.step == .selling)
    #expect(close.soldQuantity.text == "4")
    #expect(close.since == nil)
    #expect(!close.step.stuck)
  }

  @Test func aRefusedCloseSaysSinceWhen() throws {
    let response = try Wire.decoder().decode(StatusResponseV1.self,
      from: fixture("status-response-v1.close-refused.json"))
    let close = try #require(response.status?.close(of: "ABCD"))
    #expect(close.step == .refused)
    #expect(close.since != nil)
    #expect(close.step.stuck)
  }

  @Test func noCloseListsNone() throws {
    let response = try Wire.decoder().decode(StatusResponseV1.self, from: fixture("status-response-v1.json"))
    #expect(response.status?.closes.isEmpty == true)
    #expect(response.status?.close(of: "ABCD") == nil)
  }

  @Test func aNewerStepReadsAsStuck() throws {
    let step = try Wire.decoder().decode(CloseStep.self, from: Data("\"later_step\"".utf8))
    #expect(step == .notFilled)
    #expect(step.stuck)
  }

  @Test func theServedFormRoundTrips() throws {
    let data = try fixture("status-response-v1.close-selling.json")
    let response = try Wire.decoder().decode(StatusResponseV1.self, from: data)
    let again = try Wire.decoder().decode(StatusResponseV1.self, from: Wire.encoder().encode(response))
    #expect(again.status?.closes == response.status?.closes)
  }
}

@Suite("The size of a close that works")
struct PositionCloseSizeTests {
  @Test("A position holding 6 after 4 were sold is a close of 10")
  func heldAndSold() throws {
    let status = try #require(try Wire.decoder().decode(StatusResponseV1.self,
      from: fixture("status-response-v1.close-selling.json")).status)
    let close = try #require(status.closes.first)
    let position = try #require(status.positions.first { $0.symbol == close.symbol })
    #expect(position.quantity.value == 6)
    #expect(close.soldQuantity.value == 4)
    #expect(close.shares(held: position.quantity.value) == 10)
  }
}

@Suite("A close that sold everything is said once")
struct PositionCloseFinishedTests {
  @Test func aPositionGoneAfterItsCloseNamesItsTrade() throws {
    let selling = try #require(try Wire.decoder().decode(StatusResponseV1.self,
      from: fixture("status-response-v1.close-selling.json")).status)
    var sold = try #require(try Wire.decoder().decode(StatusResponseV1.self,
      from: fixture("status-response-v1.json")).status)
    sold.positions = []
    sold.position = nil
    // The sample's trade of the day is WXYZ, not the closed ABCD: nothing to say for ABCD.
    #expect(PositionCloseV1.finished(previous: selling, fresh: sold).isEmpty)
    #expect(PositionCloseV1.finished(previous: nil, fresh: sold).isEmpty)
  }

  @Test func aPositionStillListedIsNotFinished() throws {
    let selling = try #require(try Wire.decoder().decode(StatusResponseV1.self,
      from: fixture("status-response-v1.close-selling.json")).status)
    #expect(PositionCloseV1.finished(previous: selling, fresh: selling).isEmpty)
  }

  /// The exact result of the sample's trade of the day.
  static let exactResult = "\"result_exact_usd\": \"-1.67\""

  @Test func anEarlierTradeOfTheSymbolIsNotThisSale() throws {
    /// The sample's status, its trade of the day (WXYZ) named `symbol` instead.
    func status(_ name: String, tradeOf symbol: String, exact: Bool = true) throws -> StatusV1 {
      var text = try #require(String(bytes: fixture(name), encoding: .utf8))
      text = text.replacingOccurrences(of: "WXYZ", with: symbol)
      if !exact { text = text.replacingOccurrences(of: Self.exactResult, with: "\"result_exact_usd\": null") }
      return try #require(try Wire.decoder().decode(StatusResponseV1.self, from: Data(text.utf8)).status)
    }
    var sold = try status("status-response-v1.json", tradeOf: "ABCD")
    sold.positions = []
    sold.position = nil
    let traded = try status("status-response-v1.close-selling.json", tradeOf: "ABCD")
    #expect(PositionCloseV1.finished(previous: traded, fresh: sold).isEmpty, "it was listed before the sale ended")
    let inexact = try status("status-response-v1.close-selling.json", tradeOf: "ABCD", exact: false)
    try #require(inexact.tradesToday != sold.tradesToday)
    #expect(PositionCloseV1.finished(previous: inexact, fresh: sold).isEmpty, "its exact result came later")
    let untraded = try status("status-response-v1.close-selling.json", tradeOf: "WXYZ")
    #expect(PositionCloseV1.finished(previous: untraded, fresh: sold) == sold.tradesToday)
  }
}

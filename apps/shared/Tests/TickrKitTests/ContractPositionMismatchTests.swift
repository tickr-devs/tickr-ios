import Foundation
import Testing
@testable import TickrKit

@Suite("Contract: the positions the broker disagrees on")
struct ContractPositionMismatchTests {
  @Test func aPositionSoldByHandSaysTheBrokerHoldsNone() throws {
    let response = try Wire.decoder().decode(StatusResponseV1.self,
      from: fixture("status-response-v1.sold-by-hand.json"))
    let mismatch = try #require(response.status?.mismatch(of: "ABCD"))
    #expect(mismatch.quantity.text == "10")
    #expect(mismatch.brokerQuantity.text == "0")
    #expect(mismatch.brokerHoldsNone)
  }

  @Test func aStatusWithoutMismatchesListsNone() throws {
    let response = try Wire.decoder().decode(StatusResponseV1.self, from: fixture("status-response-v1.json"))
    #expect(response.status?.mismatches.isEmpty == true)
    #expect(response.status?.mismatch(of: "ABCD") == nil)
  }

  @Test func theServedFormRoundTrips() throws {
    let data = try fixture("status-response-v1.sold-by-hand.json")
    let decoded = try Wire.decoder().decode(StatusResponseV1.self, from: data)
    let again = try Wire.decoder().decode(StatusResponseV1.self, from: Wire.encoder().encode(decoded))
    #expect(again.status?.mismatches == decoded.status?.mismatches)
  }
}

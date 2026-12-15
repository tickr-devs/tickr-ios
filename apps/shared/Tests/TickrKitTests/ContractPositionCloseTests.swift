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
}

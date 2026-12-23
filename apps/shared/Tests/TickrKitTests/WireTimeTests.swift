import Foundation
import Testing
@testable import TickrKit

@Suite("Wire times") struct WireTimeTests {
  @Test("A wire time is the moment it names, to the millisecond", arguments: [
    ("2026-11-14T18:44:39.123Z", 1_794_681_879.123), ("2028-02-29T00:00:00.000Z", 1_835_395_200.0),
    ("2026-12-31T23:59:59.999Z", 1_798_761_599.999),
  ])
  func reads(_ text: String, _ seconds: Double) throws {
    let time = try WireTime(text)
    #expect(abs(time.date.timeIntervalSince1970 - seconds) < 0.0005)
    #expect(time.text == text)
  }

  @Test("A time in another form, or with a clock no day has, is refused", arguments: [
    "2026-11-14T18:44:39Z", "2026-11-14 18:44:39.123Z", "2026-11-14T18:44:39.123+00:00", "2026-13-01T10:00:00.000Z",
    "2026-11-14T24:00:00.000Z", "2026-11-14T10:60:00.000Z", "2026-11-14T10:00:60.000Z", "",
  ])
  func refuses(_ text: String) {
    #expect(throws: ContractError.self) { try WireTime(text) }
  }
}

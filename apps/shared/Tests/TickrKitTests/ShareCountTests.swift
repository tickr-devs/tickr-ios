import Testing
@testable import TickrKit

@Suite struct ShareCountTests {
  @Test("A share count is grouped and exact, never rounded or padded", arguments: [
    ("0", "0"), ("120", "120"), ("12500", "12,500"), ("1250000", "1,250,000"), ("1.25", "1.25"), ("1.5", "1.5"),
    ("1.2345", "1.2345"), ("0.123456789", "0.123456789"), ("12500.125", "12,500.125"),
  ])
  func grouped(wire: String, shown: String) throws {
    #expect(try DecimalString(wire).grouped == shown)
  }
}

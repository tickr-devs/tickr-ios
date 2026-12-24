import Testing
@testable import TickrKit

@Suite struct ShareCountTests {
  @Test("A share count is grouped and exact", arguments: [("120", "120"), ("12500", "12,500"), ("1.25", "1.25")])
  func grouped(wire: String, shown: String) throws {
    #expect(try DecimalString(wire).grouped == shown)
  }
}

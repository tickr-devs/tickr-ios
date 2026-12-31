import Testing
import TickrKit
@testable import TickrScreens

@Suite struct ShareCountFormatTests {
  @Test("The Mac shows a share count by the shared rule", arguments: ["12500", "1.2345", "12500.125"])
  func sameRule(wire: String) throws {
    let count = try DecimalString(wire)
    #expect(Format.quantity(count.value) == count.grouped)
  }
}

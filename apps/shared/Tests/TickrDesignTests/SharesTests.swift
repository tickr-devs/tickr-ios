import Foundation
import Testing
@testable import TickrDesign
import TickrKit

@Suite struct SharesTests {
  @Test("A card's share count is the one exact rule below a million, then short", arguments: [
    ("1.5", "1.5"), ("12500.125", "12,500.125"), ("999999", "999,999"), ("5690000", "5.6M"),
  ])
  func oneRule(wire: String, shown: String) throws {
    let count = try DecimalString(wire)
    #expect(Shares.text(count.value) == shown)
    #expect(count.value >= Shares.millionsFrom || Shares.text(count.value) == count.grouped)
  }
}

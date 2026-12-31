import Foundation
import Testing
@testable import TickrKit

@Suite("The line under Close all")
struct CloseAllLineTests {
  @Test("The sign for about stays with its sum when the line wraps")
  func aboutStaysWithTheSum() {
    #expect(String(localized: CommandCardText.closeAllLine("$5,390.00")).hasSuffix("≈\u{00A0}$5,390.00"))
  }
}

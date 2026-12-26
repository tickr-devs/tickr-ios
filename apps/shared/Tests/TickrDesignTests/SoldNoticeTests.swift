import Foundation
import Testing
@testable import TickrDesign
import TickrKit

@Suite("The words that carry a sum keep it whole when they wrap")
struct SoldNoticeTests {
  @Test("The sale notice says the price and the result, the result in one piece", arguments: [false, true])
  func soldNotice(pastDay: Bool) {
    let text = String(localized: CloseStepText.soldNotice("NVRA", at: 4.12, result: 8, pastDay: pastDay))
    #expect(text.contains(Money.unbroken("+$8.00")))
    #expect(text.replacing(Money.joiner, with: "").hasSuffix("NVRA sold at 4.12 · +$8.00"))
  }

  @Test("The sign for about stays with its sum under Close all")
  func closeAllLine() {
    #expect(String(localized: CommandCardText.closeAllLine("$5,390.00")).hasSuffix("≈\u{00A0}$5,390.00"))
  }
}

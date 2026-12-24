import Foundation
import Testing
@testable import TickrDesign
@testable import TickrKit

@Suite struct BrokerKeyPanelTests {
  private func row(_ state: BrokerKeyCard.State, trades: Bool) -> BrokerKeyCard.Row {
    BrokerKeyCard.Row(id: BrokerKeyCard.Row.ID(environment: "e", kind: .current), realMoney: false, last4: nil,
      checkedAt: nil, state: state, trades: trades)
  }

  @Test("A refused key is red everywhere, a missing one only where the bot trades")
  func tones() {
    #expect(row(.refused(nil), trades: true).tone == .loss)
    #expect(row(.refused(nil), trades: false).tone == .loss)
    #expect(row(.missing, trades: true).tone == .loss)
    #expect(row(.missing, trades: false).tone == .neutral)
    #expect(!row(.refused(nil), trades: false).alarms)
  }
}

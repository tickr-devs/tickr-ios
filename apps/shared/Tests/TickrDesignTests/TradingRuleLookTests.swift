import Foundation
import LocalAuthentication
import SwiftUI
import Testing
@testable import TickrDesign
import TickrKit

@MainActor struct TradingRuleLookTests {
  @Test func amountsReadInTheirUnit() {
    #expect(TradingRule.dailyLoss.words(RuleValue(amount: 5000)) == "$5,000")
    #expect(TradingRule.openPositions.words(RuleValue(amount: 20)) == "20")
  }

  @Test func aRuleThatIsOffShowsNoAmount() {
    let off = TradingRule.premarket.words(RuleValue(amount: nil, isOn: false))
    #expect(TradingRule.weeklyLoss.words(RuleValue(amount: 0, isOn: false)) == off)
    #expect(TradingRule.premarket.words(RuleValue(amount: nil)) != off)
  }

  @Test func aLimitWithCentsIsNeverRounded() {
    #expect(Money.wholeUSD(Decimal(string: "50.5") ?? 0) == "$50.50")
    #expect(Money.wholeUSD(1000) == "$1,000")
  }

  @Test func anAmountBelowZeroKeepsItsMinus() {
    #expect(Money.wholeUSD(-5000) == "\u{2212}$5,000")
    #expect(Money.wholeUSD(Decimal(string: "-50.5") ?? 0) == "\u{2212}$50.50")
    #expect(Money.wholeUSD(0) == "$0")
  }

  /// Amber is only for more risk; a change that waits without loosening stays calm.
  @Test func onlyMoreRiskIsAmber() {
    #expect(RuleEffect.nextDay(loosens: true).tone == .warning)
    #expect(RuleEffect.nextDay(loosens: false).tone == .accent)
    #expect(RuleEffect.atOnce.tone == .accent)
    #expect(RuleEffect.same.tone == .neutral)
  }

  @Test func everyRuleHasItsOwnSymbol() {
    #expect(Set(TradingRule.allCases.map(\.symbol)).count == TradingRule.allCases.count)
  }

  /// A check the owner cancelled ends quietly; one that broke says so, whatever the error is.
  @Test func aBrokenCheckOfTheOwnerSaysWhy() {
    let check = "Face ID"
    for no in [LAError.userCancel, .appCancel, .userFallback, .authenticationFailed] {
      #expect(OwnerCheck(failure: LAError(no), check: check) == .declined)
    }
    let failed = OwnerCheck.unavailable(String(localized: TradingRulesText.checkFailed(check)))
    #expect(OwnerCheck(failure: LAError(.systemCancel), check: check) == failed)
    #expect(OwnerCheck(failure: CocoaError(.featureUnsupported), check: check) == failed)
  }
}

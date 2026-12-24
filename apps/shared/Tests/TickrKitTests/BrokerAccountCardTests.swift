import Foundation
import Testing
@testable import TickrKit

@Suite struct BrokerAccountCardTests {
  static let margin = "4821"
  static let other = "5502"

  static func account(_ last4: String, tradable: Bool = true, inUse: Bool = false, chosen: Bool = false)
    -> BrokerAccountV1 {
    BrokerAccountV1(handle: String(repeating: last4, count: 16), label: "Individual Margin", numberLast4: last4,
      tradable: tradable, inUse: inUse, chosen: chosen)
  }

  static func document(_ accounts: [BrokerAccountV1], missing: Bool = false, blocked: String? = nil) throws
    -> BrokerAccountsV1 {
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("broker-accounts-v1.json")) as? [String: Any])
    object["accounts"] = try JSONSerialization.jsonObject(with: Wire.encoder().encode(accounts))
    object["chosen_missing"] = missing
    object["switch_blocked"] = blocked ?? NSNull()
    object["switch_blocked_cause"] = NSNull()
    return try Wire.decoder().decode(BrokerAccountsV1.self, from: JSONSerialization.data(withJSONObject: object))
  }

  @Test func theOneTradableAccountInUseHasNothingToChoose() throws {
    let card = BrokerAccountCard(try Self.document([Self.account(Self.margin, inUse: true, chosen: true),
      Self.account("7310", tradable: false)]))
    #expect(card.note == .trading)
    #expect(card.accounts.filter(BrokerAccountCard.choosable).isEmpty)
    #expect(card.blockedText == nil)
  }

  @Test func withoutAChoiceTheCardNamesTheAccountInUse() throws {
    let card = BrokerAccountCard(try Self.document([Self.account(Self.margin, inUse: true), Self.account(Self.other)]))
    #expect(card.note == .notChosen("···" + Self.margin))
    #expect(card.accounts.filter(BrokerAccountCard.choosable).map(\.numberLast4) == [Self.other])
    #expect(card.preselected == nil)
  }

  @Test func aChosenAccountNotYetInUseIsTheSwitch() throws {
    let card = BrokerAccountCard(try Self.document([Self.account(Self.margin, inUse: true),
      Self.account(Self.other, chosen: true)]))
    #expect(card.note == .switching("···" + Self.other))
    #expect(BrokerAccountCard.badge(card.accounts[1]) == BrokerAccountText.chosen)
    #expect(card.accounts.filter(BrokerAccountCard.choosable).isEmpty)
  }

  @Test func aMissingChoicePicksTheOnlyAccountToChoose() throws {
    let card = BrokerAccountCard(try Self.document([Self.account(Self.other), Self.account("7310", tradable: false)],
      missing: true))
    #expect(card.note == .missing)
    #expect(card.preselected?.numberLast4 == Self.other)
  }

  @Test func aRefusedChoiceDropsTheNoteAndAnUnreadListItsReadTime() throws {
    let accounts = [Self.account(Self.margin, inUse: true, chosen: true), Self.account(Self.other)]
    let open = BrokerAccountCard(try Self.document(accounts))
    #expect(open.noteText == BrokerAccountText.tradingNote("···" + Self.margin))
    #expect(open.headerReadAt == open.readAt)
    #expect(BrokerAccountCard(try Self.document(accounts, blocked: "trades_open")).noteText == nil)
    let unread = BrokerAccountCard(try Self.document(accounts, blocked: "list_not_read"))
    #expect(unread.headerReadAt == nil)
    #expect(unread.noteText == nil)
  }

  @Test func eachBlockHasItsOwnWordsAndANewOneReadsAsOther() throws {
    let accounts = [Self.account(Self.margin, inUse: true), Self.account(Self.other)]
    #expect(BrokerAccountCard(try Self.document(accounts, blocked: "trades_open")).blockedText?.title
      == BrokerAccountText.tradesOpen)
    #expect(BrokerAccountCard(try Self.document(accounts, blocked: "stopping")).blockedText?.title
      == BrokerAccountText.stopping)
    #expect(BrokerAccountCard(try Self.document(accounts, blocked: "authorized_environment")).blockedText?.title
      == BrokerAccountText.authorized)
    #expect(BrokerAccountCard(try Self.document(accounts, blocked: "list_not_read")).blockedText?.title
      == BrokerAccountText.notRead)
    #expect(BrokerAccountCard(try Self.document(accounts, blocked: "something_new")).blockedText?.title
      == BrokerAccountText.blockedOther)
  }

  @Test func anAccountIsMaskedToItsLastFourOrNamedByItsLabel() throws {
    #expect(BrokerAccountCard.masked(Self.margin) == "···4821")
    #expect(BrokerAccountCard.masked(nil).isEmpty)
    let unnumbered = BrokerAccountV1(handle: String(repeating: "e", count: 64), label: "Individual Margin",
      numberLast4: nil, tradable: true, inUse: false, chosen: true)
    #expect(BrokerAccountCard.name(unnumbered) == "Individual Margin")
    let card = BrokerAccountCard(try Self.document([Self.account(Self.margin, inUse: true), unnumbered]))
    #expect(card.note == .switching("Individual Margin"))
  }
}

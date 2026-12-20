import Foundation
import Testing
@testable import TickrKit

@Suite struct BrokerAccountsTests {
  static let handle = String(repeating: "c", count: 64)

  @Test func chooseAccountPostsTheHandleToItsOwnRoute() {
    let command = OperatorCommand.chooseAccount(Self.handle)
    #expect(command.kind == .chooseAccount)
    #expect(command.path == "/commands/choose-account")
    #expect(command.body == ["account": Self.handle])
  }

  @Test func everyCommandKindHasItsOwnTitle() {
    let other = Board.commandTitle(.other)
    for kind in CommandKind.allCases where kind != .other {
      #expect(Board.commandTitle(kind) != other, "\(kind) reads as Other command")
    }
  }

  @Test func theBotsKindReadsAsChooseAccount() throws {
    let raw = Data(#""choose-account""#.utf8)
    #expect(try JSONDecoder().decode(CommandKind.self, from: raw) == .chooseAccount)
  }

  @Test func aMissingChosenAccountReadsWithTheListedOnes() throws {
    let accounts = try Wire.decoder().decode(BrokerAccountsV1.self, from: fixture("broker-accounts-v1.chosen-missing.json"))
    #expect(accounts.chosenMissing)
    #expect(accounts.switchBlocked == nil)
    #expect(accounts.accounts.map(\.handle) == [Self.handle])
    #expect(accounts.accounts.allSatisfy { !$0.inUse && !$0.chosen })
  }

  @Test func aBlockFromANewerBotReadsAsOther() throws {
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("broker-accounts-v1.json")) as? [String: Any])
    object["switch_blocked"] = "something_new"
    let data = try JSONSerialization.data(withJSONObject: object)
    #expect(try Wire.decoder().decode(BrokerAccountsV1.self, from: data).switchBlocked == .other)
  }
}

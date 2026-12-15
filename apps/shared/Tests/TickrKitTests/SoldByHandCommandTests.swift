import Foundation
import Testing
@testable import TickrKit

@Suite struct SoldByHandCommandTests {
  static let symbol = "ABCD"

  @Test func soldByHandPostsItsSymbolToItsOwnRoute() {
    let command = OperatorCommand.soldByHand(Self.symbol)
    #expect(command.kind == .soldByHand)
    #expect(command.path == "/commands/sold-by-hand")
    #expect(command.body == ["symbol": Self.symbol])
  }

  @Test func theBotsKindReadsAsSoldByHand() throws {
    let raw = Data(#""sold-by-hand""#.utf8)
    #expect(try JSONDecoder().decode(CommandKind.self, from: raw) == .soldByHand)
  }
}

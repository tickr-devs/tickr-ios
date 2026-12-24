import Foundation
import Testing
@testable import TickrKit

@Suite("The symbol the chart shows")
struct ChartSymbolTests {
  let bot: APIClient.Endpoint
  let otherBot: APIClient.Endpoint
  let day = WireDate(newYorkDateOf: Date(timeIntervalSince1970: 1_800_000_000))
  let nextDay = WireDate(newYorkDateOf: Date(timeIntervalSince1970: 1_800_086_400))

  init() throws {
    bot = APIClient.Endpoint(baseURL: try #require(URL(string: "https://bot.example")))
    otherBot = APIClient.Endpoint(baseURL: try #require(URL(string: "https://other.example")))
  }

  func shown(
    picked: String = "", kept: ChartSymbol? = nil, at endpoint: APIClient.Endpoint? = nil, on shownDay: WireDate? = nil,
    _ sources: [String]...
  ) -> String? {
    ChartSymbol.shown(picked: picked, kept: kept, endpoint: endpoint ?? bot, day: shownDay ?? day,
      sources: sources.map { source in { source } })
  }

  @Test("The picked symbol shows while a list has it, whatever was shown before")
  func picked() {
    let kept = ChartSymbol(endpoint: bot, day: day, symbol: "ABCD")
    #expect(shown(picked: "WXYZ", kept: kept, ["ABCD"], ["WXYZ"]) == "WXYZ")
  }

  @Test("A symbol that left the lists stays while its day is shown")
  func keptOnItsDay() {
    let kept = ChartSymbol(endpoint: bot, day: day, symbol: "SOLD")
    #expect(shown(kept: kept, [], ["ABCD"]) == "SOLD")
    #expect(shown(picked: "SOLD", kept: kept, [], ["ABCD"]) == "SOLD")
    #expect(shown(kept: kept) == "SOLD")
  }

  @Test("Another day, or another bot on the same date, starts from its own lists")
  func notKeptElsewhere() {
    let kept = ChartSymbol(endpoint: bot, day: day, symbol: "SOLD")
    #expect(shown(kept: kept, on: nextDay, [], ["ABCD"]) == "ABCD")
    #expect(shown(kept: kept, at: otherBot, [], ["ABCD"]) == "ABCD")
    #expect(shown(kept: kept, at: otherBot) == nil)
  }

  @Test("Nothing is kept before the day is read, or without a symbol")
  func settled() {
    #expect(ChartSymbol.settled("ABCD", endpoint: bot, day: day, read: false) == nil)
    #expect(ChartSymbol.settled(nil, endpoint: bot, day: day, read: true) == nil)
    #expect(ChartSymbol.settled("ABCD", endpoint: bot, day: day, read: true)
      == ChartSymbol(endpoint: bot, day: day, symbol: "ABCD"))
  }
}

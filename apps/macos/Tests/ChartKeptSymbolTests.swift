import Testing
import TickrKit
@testable import TickrScreens

@MainActor
@Suite("The symbol the Chart screen shows without a choice", .serialized)
struct ChartKeptSymbolTests {
  @Test("The screen built anew, as an iPad's turn does, shows the symbol it had, not the day's first")
  func keptWhenBuiltAnew() async throws {
    let demo = DemoChart()
    demo.start()
    defer { demo.stop() }
    demo.close(try await demo.open { demo.chart.kept != nil })
    let first = try #require(demo.chart.kept)
    #expect(demo.chart.drawings.symbol == first.symbol)
    // A symbol that was the first of its day before another came in front of it.
    let other = try #require(demo.model.todayDocument?.barSymbols.first { $0 != first.symbol })
    demo.chart.kept = ChartSymbol(endpoint: first.endpoint, day: first.day, symbol: other)
    demo.close(try await demo.open { demo.chart.drawings.symbol == other })
    #expect(demo.chart.drawings.symbol == other)
    #expect(demo.chart.kept?.symbol == other)
  }
}

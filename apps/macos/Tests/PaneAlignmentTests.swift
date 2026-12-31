import CoreGraphics
import Foundation
import Testing
import TickrDesign
@testable import TickrScreens

/// Every pane below the price pane takes the stretch of time the price pane really draws, so a
/// minute sits at the same x in each (gridlines, candles and the crosshair
/// apart between the price pane and the panes below).
@Suite("Chart panes share the price pane's drawn time")
struct PaneAlignmentTests {
  /// A scale of one second per point from `origin` at the plot frame's left edge.
  static func scale(_ origin: Date) -> (CGFloat) -> Date? {
    { origin.addingTimeInterval(TimeInterval($0)) }
  }

  @Test("A scrolled plot gives the times at the pane's own edges, not the content's")
  func scrolledPlot() throws {
    let origin = Date(timeIntervalSince1970: 1_000_000)
    // Content 3000 points wide, scrolled 1200 points left, in a pane 800 points wide.
    let plot = CGRect(x: -1200, y: 0, width: 3000, height: 300)
    let domain = try #require(ShownWindow.domain(plot: plot, bounds: CGSize(width: 800, height: 300),
      value: Self.scale(origin)))
    #expect(domain.lowerBound == origin.addingTimeInterval(1200))
    #expect(domain.upperBound == origin.addingTimeInterval(2000))
  }

  @Test("A scrolled plot that slides under the value scale ends at the scale")
  func underScale() throws {
    let origin = Date(timeIntervalSince1970: 1_000_000)
    let plot = CGRect(x: -1200, y: 0, width: 3000, height: 300)
    let domain = try #require(ShownWindow.domain(plot: plot, bounds: CGSize(width: 800, height: 300), length: 744,
      value: Self.scale(origin)))
    #expect(domain == origin.addingTimeInterval(1200)...origin.addingTimeInterval(1944))
  }

  @Test("A plot pulled past its first candle still ends at the scale, and the lower panes keep their span")
  func pulledPlot() throws {
    let origin = Date(timeIntervalSince1970: 1_000_000)
    let plot = CGRect(x: 40, y: 0, width: 3000, height: 300), bounds = CGSize(width: 800, height: 300)
    #expect(ShownPlot.frame(plot, in: bounds, length: 744) == CGRect(x: 40, y: 0, width: 704, height: 300))
    let domain = try #require(ShownWindow.domain(plot: plot, bounds: bounds, length: 744, value: Self.scale(origin)))
    #expect(domain == origin...origin.addingTimeInterval(744))
  }

  @Test("An unscrolled plot inside the pane gives its own edges")
  func wholePlot() throws {
    let origin = Date(timeIntervalSince1970: 1_000_000)
    // The value axis takes the right 56 points of the pane.
    let plot = CGRect(x: 0, y: 0, width: 744, height: 300)
    let domain = try #require(ShownWindow.domain(plot: plot, bounds: CGSize(width: 800, height: 300),
      value: Self.scale(origin)))
    #expect(domain == origin...origin.addingTimeInterval(744))
  }

  @Test("Nothing measured while the plot is off the pane")
  func offPane() {
    let plot = CGRect(x: 900, y: 0, width: 100, height: 300)
    #expect(ShownWindow.domain(plot: plot, bounds: CGSize(width: 800, height: 300),
      value: Self.scale(.now)) == nil)
  }

  @Test("The tallest volume bar ends under the pane's name; a name of several lines leaves the bars half the pane",
    arguments: [0, 17, 21, 60] as [CGFloat])
  @MainActor func volumeUnderItsName(name: CGFloat) {
    let pane = Tokens.Chart.studyPaneHeight
    let bar = pane * CGFloat(1_000 / CandleChart.volumeTop(largest: 1_000, name: name))
    #expect(bar <= pane - min(name, pane / 2) + 0.001)
    #expect(bar <= pane / CGFloat(1 + CandleChart.volumeHeadroom) + 0.001)
    #expect(bar >= pane / 2 - 0.001)
  }
}

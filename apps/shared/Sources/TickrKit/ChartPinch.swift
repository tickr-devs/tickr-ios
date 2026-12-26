import Foundation

/// A pinch on the chart: it scales the window it began at, and is over once the chart turns to or
/// from the whole screen, as the fingers then no longer lie on the times they began at.
public struct ChartPinch: Equatable, Sendable {
  /// The pinch scales this window, not the one it last set.
  private let start: ChartViewport
  /// Whether the chart had its card.
  private let framed: Bool
  /// The chart turned under the fingers. It stays so when the chart turns back.
  private var turned = false

  public init(from viewport: ChartViewport, framed: Bool) {
    start = viewport
    self.framed = framed
  }

  /// The chart stands in its card or without it now.
  public mutating func stand(framed: Bool) {
    if framed != self.framed { turned = true }
  }

  /// The window at `magnification` with the time at `anchor` (0: the left edge, 1: the right one)
  /// kept in place; nil once the chart turned.
  public func window(magnification: Double, anchor: Double, _ series: ChartSeries) -> ChartViewport? {
    guard !turned else { return nil }
    var window = start
    window.zoom(to: start.visible / magnification, keeping: anchor, series)
    return window
  }
}

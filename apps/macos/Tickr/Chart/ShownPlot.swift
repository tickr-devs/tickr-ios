import Charts
import SwiftUI

/// The part of a chart's plot on screen.
enum ShownPlot {
  /// Where `plot` meets a pane of size `bounds`, `length` points of it at most. A scrolling chart's
  /// plot is as wide as its whole content and slides under the value scale too, so without the length
  /// the part on screen would take in the scale. Nil while nothing of the plot shows.
  static func frame(_ plot: CGRect, in bounds: CGSize, length: CGFloat?) -> CGRect? {
    let shown = plot.intersection(CGRect(origin: .zero, size: bounds))
    guard !shown.isNull, shown.width > 0 else { return nil }
    guard let length else { return shown }
    return CGRect(x: shown.minX, y: shown.minY, width: min(shown.width, length), height: shown.height)
  }
}

extension ChartProxy {
  /// The part of the plot on screen; `window` is the stretch of time a scrolling chart shows at once,
  /// nil for a chart that does not scroll.
  func shownPlot(in geometry: GeometryProxy, window: TimeInterval?) -> CGRect? {
    guard let plotFrame else { return nil }
    return ShownPlot.frame(geometry[plotFrame], in: geometry.size, length: window.flatMap(points(of:)))
  }

  /// How many points `window` takes on the time scale, counted from the plot's left edge.
  func points(of window: TimeInterval) -> CGFloat? {
    guard let start = value(atX: 0, as: Date.self) else { return nil }
    return position(forX: start.addingTimeInterval(window))
  }
}

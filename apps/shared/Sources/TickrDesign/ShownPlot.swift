import Charts
import SwiftUI

/// The part of a chart's plot on screen.
public enum ShownPlot {
  /// Where `plot` meets the first `length` points of a pane of size `bounds`. A scrolling chart's
  /// plot is as wide as its whole content and slides under the value scale too, so without the length
  /// the part on screen would take in the scale; pulled past its first candle it begins inside the
  /// pane and still ends at the scale. Nil while nothing of the plot shows.
  public static func frame(_ plot: CGRect, in bounds: CGSize, length: CGFloat?) -> CGRect? {
    let width = min(bounds.width, length ?? bounds.width)
    let shown = plot.intersection(CGRect(x: 0, y: 0, width: width, height: bounds.height))
    return shown.isNull || shown.width <= 0 ? nil : shown
  }
}

extension ChartProxy {
  /// The part of the plot on screen; `window` is the stretch of time a scrolling chart shows at once,
  /// nil for a chart that does not scroll.
  public func shownPlot(in geometry: GeometryProxy, window: TimeInterval?) -> CGRect? {
    guard let plotFrame else { return nil }
    return ShownPlot.frame(geometry[plotFrame], in: geometry.size, length: window.flatMap(points(of:)))
  }

  /// How many points `window` takes on the time scale, counted from the plot's left edge.
  public func points(of window: TimeInterval) -> CGFloat? {
    guard let start = value(atX: 0, as: Date.self) else { return nil }
    return position(forX: start.addingTimeInterval(window))
  }
}

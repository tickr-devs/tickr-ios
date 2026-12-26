/// The chart's way between its card and the whole screen as the phone turns: a turn begins with the
/// first frame in the other layout and is over once the chart has stood long enough since the last.
public struct ChartTurn: Equatable, Sendable {
  private enum Stage: Equatable {
    case unseen
    case standing(framed: Bool)
    case turning
  }

  private var stage = Stage.unseen

  public init() {}

  /// Whether a chart drawn now, in its card or without it, is drawn within a turn. True from a
  /// turn's first frame, before `stand` has heard of it.
  public func isUnderWay(framed: Bool) -> Bool {
    switch stage {
    case .unseen: false
    case .standing(let stood): stood != framed
    case .turning: true
    }
  }

  /// The chart is drawn in its card or without it now. Turning back within a turn goes on with it.
  public mutating func stand(framed: Bool) {
    stage = isUnderWay(framed: framed) ? .turning : .standing(framed: framed)
  }

  /// The last turn is over.
  public mutating func end(framed: Bool) { stage = .standing(framed: framed) }
}

import Charts
import SwiftUI
import TickrKit

/// An open position's price since its fill, the width of its card (mockup p-poschart): the line
/// with a faint fill, the entry dashed blue, the stop dashed red with a faint risk band between
/// them, and the time under the plot. The prices run from just below the stop to just above the
/// highest, so the room left to the stop always shows. A column right of the plot holds the
/// entry, stop and now labels, never over the line or each other. One component for the Mac
/// Overview and the iPad.
public struct PositionPriceChart: View {
  /// One price of the line and when it was.
  public struct Point: Hashable, Sendable {
    public let at: Date
    public let price: Decimal

    public init(at: Date, price: Decimal) {
      self.at = at
      self.price = price
    }
  }

  /// Plot keys of the axes (Charts names its values with them; never read aloud).
  static let timeKey = "time"
  static let priceKey = "price"
  /// Ranks of the column's labels: now above entry above stop when they would touch.
  static let nowRank = 0
  static let entryRank = 1
  static let stopRank = 2

  let points: [Point]
  let entry: Decimal
  let stop: Decimal?
  let live: Bool
  let entryLabel: Text
  let stopLabel: Text?
  let nowLabel: Text

  /// `points` oldest first, ending at the current price. `live`: that price is current, else the
  /// line and its pill are dim.
  public init(
    points: [Point], entry: Decimal, stop: Decimal?, live: Bool, entryLabel: Text, stopLabel: Text?, nowLabel: Text
  ) {
    self.points = points
    self.entry = entry
    self.stop = stop
    self.live = live
    self.entryLabel = entryLabel
    self.stopLabel = stopLabel
    self.nowLabel = nowLabel
  }

  public var body: some View {
    let domain = Self.priceDomain(points.map(\.price), entry: entry, stop: stop)
    let times = Self.timeDomain(points.map(\.at))
    let color = live ? Palette.accent : Palette.textQuaternary
    Chart {
      if let stop, stop < entry {
        RectangleMark(xStart: .value(Self.timeKey, times.lowerBound), xEnd: .value(Self.timeKey, times.upperBound),
          yStart: .value(Self.priceKey, Self.double(stop)), yEnd: .value(Self.priceKey, Self.double(entry)))
          .foregroundStyle(Palette.loss.opacity(Tokens.PositionChart.riskOpacity))
      }
      ForEach(Array(points.enumerated()), id: \.offset) { _, point in
        AreaMark(x: .value(Self.timeKey, point.at), yStart: .value(Self.priceKey, domain.lowerBound),
          yEnd: .value(Self.priceKey, Self.double(point.price)))
          .foregroundStyle(color.opacity(Tokens.PositionChart.areaOpacity))
        LineMark(x: .value(Self.timeKey, point.at), y: .value(Self.priceKey, Self.double(point.price)))
          .foregroundStyle(color)
          .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.bold, lineCap: .round, lineJoin: .round))
      }
      level(entry, color: Palette.info)
      if let stop { level(stop, color: Palette.loss) }
      if let last = points.last {
        PointMark(x: .value(Self.timeKey, last.at), y: .value(Self.priceKey, Self.double(last.price)))
          .symbolSize(Tokens.PositionChart.dotArea)
          .foregroundStyle(color)
      }
    }
    .chartLegend(.hidden)
    .chartYAxis(.hidden)
    .chartXScale(domain: times)
    .chartYScale(domain: domain)
    .chartXAxis {
      AxisMarks(values: Self.timeTicks(times)) { value in
        AxisGridLine(stroke: StrokeStyle(lineWidth: Tokens.Stroke.hairline))
          .foregroundStyle(Palette.separator)
        AxisValueLabel {
          if let date = value.as(Date.self) {
            Text(verbatim: ClockText.minutes(date))
              .font(Tokens.PositionChart.labelFont)
              .foregroundStyle(Palette.textTertiary)
          }
        }
      }
    }
    .chartOverlay { proxy in
      GeometryReader { geometry in
        if let frame = proxy.plotFrame.map({ geometry[$0] }) { gutter(proxy: proxy, plot: frame) }
      }
    }
    .padding(.trailing, Tokens.PositionChart.gutter)
    .padding(Tokens.PositionChart.padding)
    .frame(height: Tokens.PositionChart.height)
    .background(Palette.surfaceSunken,
      in: RoundedRectangle(cornerRadius: Tokens.PositionChart.radius, style: .continuous))
  }

  /// The labels right of the plot, each at its level's height as far as `GutterLabels` lets it.
  private func gutter(proxy: ChartProxy, plot: CGRect) -> some View {
    var labels: [(label: GutterLabels.Label, view: AnyView)] = []
    if let last = points.last, let y = proxy.position(forY: Self.double(last.price)) {
      labels.append((GutterLabels.Label(y: y, rank: Self.nowRank), AnyView(nowPill)))
    }
    if let y = proxy.position(forY: Self.double(entry)) {
      labels.append((GutterLabels.Label(y: y, rank: Self.entryRank),
        AnyView(entryLabel.font(Tokens.PositionChart.labelFont).foregroundStyle(Palette.info))))
    }
    if let stop, let stopLabel, let y = proxy.position(forY: Self.double(stop)) {
      labels.append((GutterLabels.Label(y: y, rank: Self.stopRank),
        AnyView(stopLabel.font(Tokens.PositionChart.labelFont).foregroundStyle(Palette.loss))))
    }
    let ys = GutterLabels.place(labels.map(\.label), spacing: Tokens.PositionChart.labelSpacing, height: plot.height)
    let width = Tokens.PositionChart.gutter - Tokens.PositionChart.gutterGap
    return ZStack(alignment: .topLeading) {
      ForEach(labels.indices, id: \.self) { index in
        labels[index].view
          .fixedSize()
          .frame(width: width, alignment: .leading)
          .position(x: plot.maxX + Tokens.PositionChart.gutterGap + width / 2, y: plot.minY + ys[index])
      }
    }
  }

  private var nowPill: some View {
    nowLabel
      .font(Tokens.PositionChart.labelBold)
      .foregroundStyle(Palette.onAccent)
      .padding(.horizontal, Tokens.PositionChart.pillPadding)
      .padding(.vertical, Tokens.PositionChart.pillVertical)
      .background(live ? Palette.accent : Palette.textQuaternary, in: Capsule())
  }

  private func level(_ price: Decimal, color: Color) -> some ChartContent {
    RuleMark(y: .value(Self.priceKey, Self.double(price)))
      .foregroundStyle(color.opacity(Tokens.Opacity.overlay))
      .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dash))
  }

  /// From just below the lowest of the line, the entry and the stop to just above the highest.
  static func priceDomain(_ prices: [Decimal], entry: Decimal, stop: Decimal?) -> ClosedRange<Double> {
    let all = (prices + [entry] + (stop.map { [$0] } ?? [])).map(double)
    let lowest = all.min() ?? 0
    let highest = all.max() ?? 0
    let pad = max((highest - lowest) * Tokens.PositionChart.padShare, Tokens.PositionChart.padMinimum)
    return (lowest - pad)...(highest + pad)
  }

  /// The line's first to last moment; a single moment spans `minimumSpan` after it.
  static func timeDomain(_ times: [Date]) -> ClosedRange<Date> {
    let first = times.min() ?? Date(timeIntervalSinceReferenceDate: 0)
    let last = max(times.max() ?? first, first.addingTimeInterval(Tokens.PositionChart.minimumSpan))
    return first...last
  }

  /// `timeLabels` moments evenly across the line's time.
  static func timeTicks(_ domain: ClosedRange<Date>) -> [Date] {
    let count = Tokens.PositionChart.timeLabels
    let span = domain.upperBound.timeIntervalSince(domain.lowerBound)
    return (0..<count).map { domain.lowerBound.addingTimeInterval(span * Double($0) / Double(count - 1)) }
  }

  static func double(_ value: Decimal) -> Double { NSDecimalNumber(decimal: value).doubleValue }
}

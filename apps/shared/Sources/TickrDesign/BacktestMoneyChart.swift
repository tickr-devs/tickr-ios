import Charts
import SwiftUI
import TickrKit

/// The running total of the chosen rules over the chosen days, with the lines of the sets it is
/// compared to.
struct BacktestMoneyChart: View {
  /// One set's line.
  struct Line: Identifiable {
    let id: String
    let curve: BacktestCurve
    let color: Color
    let chosen: Bool
  }

  let days: [WireDate]
  /// The chosen set's last, over the others.
  let lines: [Line]
  let height: CGFloat

  /// Plot keys of the chart's axes and lines; the chart is read by VoiceOver as one element.
  static let timeKey = "time"
  static let totalKey = "total"
  static let setKey = "set"
  /// Most days named under the chart.
  static let mostNames = 10

  var body: some View {
    Chart {
      RuleMark(y: .value(Self.totalKey, 0)).foregroundStyle(Palette.separatorStrong)
      ForEach(lines) { line in
        ForEach(line.curve.points, id: \.self) { point in
          LineMark(x: .value(Self.timeKey, point.at), y: .value(Self.totalKey, point.total),
            series: .value(Self.setKey, line.id))
        }
        .foregroundStyle(line.color.opacity(line.chosen ? 1 : Tokens.Backtest.otherLine))
        .lineStyle(StrokeStyle(lineWidth: line.chosen ? Tokens.Stroke.bold : Tokens.Stroke.regular, lineJoin: .round))
      }
    }
    .chartXScale(domain: 0...Double(max(days.count, 1)))
    .chartXAxis {
      AxisMarks(values: named) { mark in
        // On a narrow chart a day whose name would touch the last one stays unnamed.
        AxisValueLabel(centered: false, anchor: .top, collisionResolution: .greedy(minimumSpacing: Tokens.Space.s)) {
          if let at = mark.as(Double.self) { label(name(at)) }
        }
      }
    }
    .chartYAxis {
      AxisMarks(position: .leading) { mark in
        AxisGridLine().foregroundStyle(Palette.separator)
        AxisValueLabel {
          if let total = mark.as(Double.self) { label(Money.signedWholeUSD(Money.decimal(total))) }
        }
      }
    }
    .chartLegend(.hidden)
    .frame(minHeight: height, idealHeight: height, maxHeight: .infinity)
    .accessibilityHidden(true)
  }

  private func label(_ text: String) -> some View {
    Text(verbatim: text).font(Tokens.Typography.annotation).foregroundStyle(Palette.textTertiary)
  }

  /// The middles of the days that are named: every one, or every second, third… of many.
  private var named: [Double] {
    let step = max(1, Int((Double(days.count) / Double(Self.mostNames)).rounded(.up)))
    return stride(from: 0, to: days.count, by: step).map { Double($0) + 1 / 2 }
  }

  private func name(_ at: Double) -> String {
    let place = Int(at)
    guard days.indices.contains(place) else { return Money.missing }
    return BacktestFigures.date(days[place])
  }
}

import SwiftUI

// Tokens of a position card's wide price chart (`PositionPriceChart`, mockup p-poschart).

extension Tokens {
  /// A position card's wide chart and the figures around it (Mac Overview, iPad regular width).
  public enum PositionChart {
    /// Height of the chart, time axis included, in points.
    public static let height: CGFloat = 190
    /// Width of the column right of the plot that holds the entry, stop and now labels, in points.
    public static let gutter: CGFloat = 84
    /// Gap between the plot's right edge and the labels, in points.
    public static let gutterGap: CGFloat = 6
    /// Least distance between two labels' centres in the column, in points: closer ones are
    /// moved apart, the now label above.
    public static let labelSpacing: CGFloat = 18
    /// Corner of the chart's inset well and of the facts' tiles, in points.
    public static let radius: CGFloat = 10
    /// Inner padding of the chart's well, in points.
    public static let padding: CGFloat = 10
    /// Time labels under the plot.
    public static let timeLabels = 4
    /// Size of the time labels and the column's labels, in points.
    public static let labelSize: CGFloat = 9.5
    /// Room below the lowest and above the highest price, as a share of their range.
    public static let padShare = 0.08
    /// Least room, in dollars, so a flat line still has a visible scale.
    public static let padMinimum = 0.01
    /// Opacity of the fill under the price line.
    public static let areaOpacity = 0.12
    /// Opacity of the risk band between the entry and the stop.
    public static let riskOpacity = 0.06
    /// The last point's dot, in points of diameter squared (Charts' symbol size is an area).
    public static let dotArea: CGFloat = 36
    /// Horizontal and vertical padding of the now label's pill, in points.
    public static let pillPadding: CGFloat = 5
    public static let pillVertical: CGFloat = 1.5
    /// Seconds a price line is assumed to span when it has a single moment, so the time scale
    /// is never empty.
    public static let minimumSpan: TimeInterval = 60
    /// The symbol over the result in the card's title row.
    public static let symbolFont = Font.system(size: symbolSize, weight: .bold, design: .monospaced)
    public static let symbolSize: CGFloat = 15
    /// The open result in the card's title row.
    public static let resultFont = Font.system(size: resultSize, weight: .bold, design: .monospaced)
    public static let resultSize: CGFloat = 30
    /// A fact tile's caption and value.
    public static let tileCaption = Font.system(size: tileCaptionSize)
    public static let tileCaptionSize: CGFloat = 11
    public static let tileValue = Font.system(size: tileValueSize, weight: .semibold, design: .monospaced)
    public static let tileValueSize: CGFloat = 13
    /// The time axis and the column's labels.
    public static let labelFont = Font.system(size: labelSize, design: .monospaced)
    public static let labelBold = Font.system(size: labelSize, weight: .bold, design: .monospaced)
  }
}

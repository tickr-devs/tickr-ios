import SwiftUI
import TickrKit

/// The choice of the symbols to compare with the chart's own: a chip each, the chosen ones with
/// their line's colour. A long list opens with "Show all".
public struct ComparisonPanel: View {
  let session: ComparisonSession
  /// The symbols the chart offers, its own left out.
  let symbols: [String]
  let popover: Bool
  let close: @MainActor () -> Void
  let back: (label: LocalizedStringResource, action: @MainActor () -> Void)
  @State private var showsAll = false
  @ScaledMetric(relativeTo: .footnote) private var width = Tokens.Comparison.chip

  public init(
    session: ComparisonSession, symbols: [String], shown: String?, popover: Bool, close: @escaping @MainActor () -> Void,
    back: (label: LocalizedStringResource, action: @MainActor () -> Void)
  ) {
    self.session = session
    // A chosen symbol stays in reach although the day's list no longer has it.
    let chosen = session.picks.map(\.symbol).filter { !symbols.contains($0) }
    self.symbols = (chosen + symbols).filter { $0 != shown }
    self.popover = popover
    self.close = close
    self.back = back
  }

  public var body: some View {
    ChoicePanel(title: ComparisonWords.choose, popover: popover, close: close, back: back) {
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        note(symbols.isEmpty ? ComparisonWords.none : ComparisonWords.hint)
        // Built as they come into view: a live day lists well over a thousand.
        LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: Tokens.Space.s)], alignment: .leading,
          spacing: Tokens.Space.s) {
          ForEach(offered, id: \.self) { symbol in chip(symbol) }
        }
        // Under the grid: wider than a column in some languages, it would run past the last one.
        if offered.count < symbols.count {
          Button { showsAll = true } label: { Text(ListWords.showAll).fixedSize() }
            .buttonStyle(.chip(selected: false))
            .fixedSize()
        }
        if !session.hasRoom { note(ComparisonWords.full) }
        ForEach(session.picks) { pick in
          if let cause = session.failures[pick.symbol] { note(ComparisonWords.unread(pick.symbol, cause)) }
        }
      }
    }
  }

  private var offered: [String] {
    showsAll ? symbols : Self.offered(symbols, chosen: session.picks.map(\.symbol))
  }

  /// The chips shown before "Show all": all of a short list, else its first ones and the chosen.
  static func offered(_ symbols: [String], chosen: [String]) -> [String] {
    guard symbols.count > Tokens.Comparison.symbolsShown else { return symbols }
    let first = symbols.prefix(Tokens.Comparison.symbolsShown)
    return first + chosen.filter { symbols.contains($0) && !first.contains($0) }
  }

  private func chip(_ symbol: String) -> some View {
    let pick = session.picks.first { $0.symbol == symbol }
    return Button { session.toggle(symbol) } label: {
      HStack(spacing: Tokens.Space.xs) {
        if let pick {
          Circle()
            .fill(ComparisonLook.line(pick.place))
            .frame(width: Tokens.Comparison.dot, height: Tokens.Comparison.dot)
        }
        SymbolText(symbol)
      }
    }
    .buttonStyle(.chip(selected: pick != nil))
    .fixedSize()
    .disabled(pick == nil && !session.hasRoom)
    .accessibilityAddTraits(pick == nil ? [] : .isSelected)
  }

  private func note(_ words: LocalizedStringResource) -> some View {
    Text(words)
      .font(Tokens.Typography.callout)
      .foregroundStyle(Palette.textTertiary)
      .fixedSize(horizontal: false, vertical: true)
  }

  /// Accessibility id of the tool that opens it.
  public static let openID = "chart.comparison.open"
}

/// How compared symbols look on the chart: a colour for each place, and changes in percent.
public enum ComparisonLook {
  /// SF Symbol of the tool.
  public static let symbol = "chart.line.uptrend.xyaxis"
  /// From this change on, which one decimal would round to "+100.0%", the scale leaves the decimal
  /// out, so its label keeps its width.
  static let wholePercents = 0.9995
  /// Below this span of the scale, a fraction, one decimal would write neighbouring labels alike.
  static let narrowSpan = 0.02

  private static let lines = [Palette.highlight, Palette.orange, Palette.info, Palette.warning]
  private static let texts = [Palette.highlightText, Palette.orangeText, Palette.infoText, Palette.warningText]

  /// The colour of the line at `place`, and of its name in the legend.
  public static func line(_ place: Int) -> Color { lines[place % lines.count] }
  public static func text(_ place: Int) -> Color { texts[place % texts.count] }

  /// "+8.3%", "-2.5%", "+128%", and "+0.15%" on a narrow scale: a change (a fraction) on a scale that
  /// shows `span`. A change off a narrow scale keeps one decimal, as its label has no room for more.
  static func percent(_ change: Double, span: Double) -> String {
    let digits = abs(change) >= wholePercents ? .zero
      : span < narrowSpan && abs(change) <= span ? Percent.changeDigits : Percent.moverDigits
    return Percent.signed(fraction: change, fractionDigits: digits)
  }
}

/// The price scale in percent while symbols are compared: read once for a drawing of the chart, then
/// asked for each label.
public struct PercentScale: Sendable {
  private let comparison: ChartComparison
  private let shown: Range<Int>
  private let span: Double

  /// The scale `prices` over the candles `shown` (their indices); nil without a price to start from.
  public init?(_ comparison: ChartComparison?, shown: Range<Int>, prices: ClosedRange<Double>) {
    guard let comparison, let low = comparison.change(prices.lowerBound, shown),
      let high = comparison.change(prices.upperBound, shown) else { return nil }
    self.comparison = comparison
    self.shown = shown
    span = high - low
  }

  /// The change a price of the scale stands for, a fraction.
  public func change(_ price: Double) -> Double? { comparison.change(price, shown) }

  /// A change as the scale and the legend write it.
  public func percent(_ change: Double) -> String { ComparisonLook.percent(change, span: span) }

  /// A price of the scale as its change.
  public func text(_ price: Double) -> String { change(price).map(percent) ?? Money.missing }
}

public extension Tokens {
  /// Sizes of the comparison of symbols, in points.
  enum Comparison {
    /// A compared symbol's line.
    public static let line: CGFloat = 1.8
    /// The colour's dot on a chosen symbol's chip.
    public static let dot: CGFloat = 9
    /// Least width of a symbol's chip, its dot included, at the default text size.
    public static let chip: CGFloat = 84
    /// Symbols offered before "Show all".
    public static let symbolsShown = 12
  }
}

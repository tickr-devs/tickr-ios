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
          if offered.count < symbols.count {
            Button { showsAll = true } label: { Text(ListWords.showAll).fixedSize() }
              .buttonStyle(.chip(selected: false))
              .fixedSize()
          }
        }
        if !session.hasRoom { note(ComparisonWords.full) }
        ForEach(session.picks) { pick in
          if let cause = session.failures[pick.symbol] { note(ComparisonWords.unread(pick.symbol, cause)) }
        }
      }
    }
  }

  /// The chips on show: all of a short list, else its first ones and the chosen.
  private var offered: [String] {
    guard !showsAll, symbols.count > Tokens.Comparison.symbolsShown else { return symbols }
    let first = symbols.prefix(Tokens.Comparison.symbolsShown)
    return first + session.picks.map(\.symbol).filter { symbols.contains($0) && !first.contains($0) }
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
        Text(verbatim: symbol)
          .fixedSize()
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
  /// From this change on the scale leaves the decimal out, so its label keeps its width.
  static let wholePercents = 1.0

  private static let lines = [Palette.highlight, Palette.orange, Palette.info, Palette.warning]
  private static let texts = [Palette.highlightText, Palette.orangeText, Palette.infoText, Palette.warningText]

  /// The colour of the line at `place`, and of its name in the legend.
  public static func line(_ place: Int) -> Color { lines[place % lines.count] }
  public static func text(_ place: Int) -> Color { texts[place % texts.count] }

  /// "+8.3%", "-2.5%", "+128%": a change (a fraction) on the scale and in the legend.
  public static func percent(_ change: Double) -> String {
    Percent.signed(fraction: change, fractionDigits: abs(change) < wholePercents ? Percent.moverDigits : .zero)
  }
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

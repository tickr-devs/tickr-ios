import SwiftUI
import TickrKit

/// The line over each of two charts: its symbol and period, on the selection fill while the period
/// row and the chart type act on it. The second one's symbol opens the list of symbols, and its ×
/// closes that chart.
public struct ChartHalfHeader<Symbols: View>: View {
  /// What only the second chart's line has.
  public struct Second {
    @Binding var choosing: Bool
    let symbols: @MainActor (_ popover: Bool) -> Symbols
    let close: @MainActor () -> Void

    public init(
      choosing: Binding<Bool>, close: @escaping @MainActor () -> Void,
      @ViewBuilder symbols: @escaping @MainActor (_ popover: Bool) -> Symbols
    ) {
      _choosing = choosing
      self.close = close
      self.symbols = symbols
    }
  }

  let symbol: String?
  let period: LocalizedStringResource?
  let active: Bool
  let second: Second?
  let activate: @MainActor () -> Void

  public init(
    symbol: String?, period: LocalizedStringResource?, active: Bool, second: Second?, activate: @escaping @MainActor () -> Void
  ) {
    self.symbol = symbol
    self.period = period
    self.active = active
    self.second = second
    self.activate = activate
  }

  public var body: some View {
    HStack(spacing: Tokens.Space.s) {
      if let second {
        Button {
          activate()
          second.choosing = true
        } label: {
          HStack(spacing: Tokens.Space.xs) {
            name
            Image(systemName: FullChartSymbols.choose)
              .font(Tokens.Typography.annotationBold)
              .foregroundStyle(Palette.textTertiary)
          }
          .contentShape(.rect)
        }
        .touchReach()
        .accessibilityHint(Text(FullChartWords.chooseSymbol))
        .accessibilityIdentifier(TwoChartsID.symbol)
        .choicePanel(isPresented: second.$choosing, fitsContent: false, panel: second.symbols)
      }
      Button(action: activate) {
        HStack(spacing: Tokens.Space.s) {
          if second == nil { name }
          if let period { Text(period).foregroundStyle(active ? Palette.textPrimary : Palette.textTertiary) }
          Spacer(minLength: .zero)
        }
        .frame(maxHeight: .infinity)
        .contentShape(.rect)
      }
      .accessibilityAddTraits(active ? .isSelected : [])
      if let second {
        Button(action: second.close) {
          Image(systemName: FullChartSymbols.close)
            .foregroundStyle(Palette.textTertiary)
            .frame(width: Tokens.TwoCharts.close)
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
        }
        .touchReach()
        .accessibilityLabel(Text(TwoChartsWords.close))
        .accessibilityIdentifier(TwoChartsID.close)
      }
    }
    .buttonStyle(.plain)
    .font(Tokens.Typography.captionMono.weight(.semibold))
    .padding(.leading, Tokens.Space.m)
    .frame(minHeight: Tokens.TwoCharts.header)
    .fixedSize(horizontal: false, vertical: true)
    .background(active ? Palette.selection : .clear)
    .overlay(alignment: .bottom) { FullChartRule() }
    .animation(Tokens.Motion.quick, value: active)
  }

  private var name: some View {
    SymbolText(symbol ?? SkeletonSample.symbol)
      .foregroundStyle(Palette.textPrimary)
      .skeleton(symbol == nil, .value)
  }
}

/// SF Symbol of the tool that opens the second chart.
public enum TwoChartsSymbols {
  public static var open: Image { Image(systemName: "rectangle.split.2x1") }
}

/// Accessibility ids of the two charts, for the UI tests.
public enum TwoChartsID {
  /// The tool that opens and closes the second chart.
  public static let open = "chart.two.open"
  static let symbol = "chart.two.symbol"
  static let close = "chart.two.close"
}

public extension Tokens {
  /// Sizes of two charts on one screen, in points.
  enum TwoCharts {
    /// Least height of the line over each chart.
    public static let header: CGFloat = 32
    /// Width of the × at its end.
    public static let close: CGFloat = 40
    /// Height of each chart where they stand one over the other: both fit an upright iPhone.
    public static let stacked: CGFloat = 246
  }
}

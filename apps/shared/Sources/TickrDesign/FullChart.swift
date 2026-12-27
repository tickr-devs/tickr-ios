import SwiftUI
import TickrKit

/// SF Symbols of the whole-screen chart's controls.
public enum FullChartSymbols {
  /// Opens the chart on the whole screen.
  public static let expand = "arrow.up.left.and.arrow.down.right"
  /// Leaves the whole screen.
  static let close = "xmark"
  /// The symbol opens the day's symbols.
  static let choose = "chevron.down"
}

/// The line between the whole-screen chart and what stands around it.
public struct FullChartRule: View {
  let vertical: Bool

  public init(vertical: Bool = false) { self.vertical = vertical }

  public var body: some View {
    Rectangle()
      .fill(Palette.separator)
      .frame(width: vertical ? Tokens.Stroke.thin : nil, height: vertical ? nil : Tokens.Stroke.thin)
  }
}

/// The figures of the whole-screen chart's top line, of the candles shown; nil where unknown.
public struct FullChartStats: Equatable, Sendable {
  let high: Double?
  let low: Double?
  let opening: Double?
  let volume: Double?
  let previousClose: Decimal?
  /// (ask − bid) / ask of the live quote, as a fraction.
  let spread: Decimal?

  public init(candles: [Candle], previousClose: Decimal?, quote: LivePrice?) {
    high = candles.map(\.high).max()
    low = candles.map(\.low).min()
    opening = candles.first?.open
    volume = candles.isEmpty ? nil : candles.map(\.volume).reduce(0, +)
    self.previousClose = previousClose
    spread = quote.flatMap { $0.ask > 0 ? ($0.ask - $0.bid) / $0.ask : nil }
  }

  /// The figures as written, in pairs one over the other.
  typealias Figure = (name: LocalizedStringResource, value: String)
  var highLow: [Figure] { [(FullChartWords.high, Self.price(high)), (FullChartWords.low, Self.price(low))] }
  var opened: [Figure] {
    [(FullChartWords.opening, Self.price(opening)),
      (FullChartWords.previousClose, previousClose.map { Money.price($0) } ?? Money.missing)]
  }
  var traded: [Figure] {
    [(FullChartWords.volume, volume.map(Volume.compact) ?? Money.missing),
      (FullChartWords.spread, spread.map { Percent.plain(fraction: $0, fractionDigits: Percent.changeDigits) } ?? Money.missing)]
  }

  private static func price(_ value: Double?) -> String { value.map { Money.price($0) } ?? Money.missing }
}

/// One view at its ideal width while the offered width holds it, else at the offered width, where
/// its text wraps. Unlike `ViewThatFits` it keeps one view, so what that view presents stays.
struct HugOrWrap: Layout {
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    guard let view = subviews.first else { return .zero }
    let ideal = view.sizeThatFits(.unspecified)
    guard let width = proposal.width, width < ideal.width else { return ideal }
    return view.sizeThatFits(ProposedViewSize(width: width, height: nil))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
  }
}

/// The top line of the chart on the whole screen: ×, the symbol over its price (a tap opens the
/// day's symbols), the day's figures and what the caller ends it with (the live mark). In a narrow
/// window the opening pair goes first, then the traded one; nothing is cut.
public struct FullChartBar<Quote: View, Panel: View, Status: View>: View {
  let symbol: String?
  let stats: FullChartStats
  @Binding var choosing: Bool
  let close: @MainActor () -> Void
  let quote: Quote
  let symbols: @MainActor (_ popover: Bool) -> Panel
  let status: Status

  public init(
    symbol: String?, stats: FullChartStats, choosing: Binding<Bool>, close: @escaping @MainActor () -> Void,
    @ViewBuilder quote: () -> Quote, @ViewBuilder symbols: @escaping @MainActor (_ popover: Bool) -> Panel,
    @ViewBuilder status: () -> Status
  ) {
    self.symbol = symbol
    self.stats = stats
    self._choosing = choosing
    self.close = close
    self.quote = quote()
    self.symbols = symbols
    self.status = status()
  }

  public var body: some View {
    HStack(spacing: Tokens.Space.l) {
      HStack(spacing: Tokens.Space.xs) {
        Button(action: close) {
          Image(systemName: FullChartSymbols.close)
            .font(Tokens.Typography.headerSymbol)
            .foregroundStyle(Palette.textPrimary)
            .frame(width: Tokens.FullChart.handleHeight, height: Tokens.FullChart.handleHeight)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .accessibilityLabel(Text(FullChartWords.close))
        .accessibilityIdentifier(FullChartID.close)
        symbolButton
      }
      ViewThatFits(in: .horizontal) {
        row([stats.highLow, stats.opened, stats.traded])
        row([stats.highLow, stats.traded])
        row([stats.highLow])
        row([])
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      // Outside the row that drops figures, so a sheet it opened stays while they change. It takes
      // its room before them: a long alarm wraps in what the line has and never widens it.
      HugOrWrap { status }
        // An alarm of several lines keeps off the screen's edge and the line under it.
        .padding(.vertical, Tokens.Space.xs)
        .layoutPriority(1)
    }
    .frame(maxWidth: .infinity)
    .fixedSize(horizontal: false, vertical: true)
  }

  private var symbolButton: some View {
    Button { choosing = true } label: {
      VStack(alignment: .leading, spacing: .zero) {
        HStack(spacing: Tokens.Space.xs) {
          Text(verbatim: symbol ?? SkeletonSample.symbol)
            .font(Tokens.Typography.headingMono.bold())
            .skeleton(symbol == nil, .value)
          Image(systemName: FullChartSymbols.choose)
            .font(Tokens.Typography.annotationBold)
        }
        .foregroundStyle(Palette.textPrimary)
        quote
      }
      .fixedSize()
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityHint(Text(FullChartWords.chooseSymbol))
    .accessibilityIdentifier(FullChartID.symbol)
    .choicePanel(isPresented: $choosing, fitsContent: false, panel: symbols)
  }

  private func row(_ pairs: [[FullChartStats.Figure]]) -> some View {
    HStack(spacing: Tokens.Space.xl) {
      ForEach(pairs.indices, id: \.self) { index in
        Grid(alignment: .leading, horizontalSpacing: Tokens.Space.s, verticalSpacing: .zero) {
          ForEach(pairs[index].indices, id: \.self) { line in
            GridRow {
              Text(pairs[index][line].name)
                .font(Tokens.Typography.caption)
                .foregroundStyle(Palette.textTertiary)
              Text(verbatim: pairs[index][line].value)
                .font(Tokens.Typography.captionMono.weight(.semibold))
                .foregroundStyle(Palette.textPrimary)
                .gridColumnAlignment(.trailing)
            }
            .accessibilityElement(children: .combine)
          }
        }
        .fixedSize()
      }
    }
  }
}

/// "● Live · 10:42 ET": one pulse per new minute bar (`event`), then New York's time on the bot's
/// clock.
public struct FullChartLive: View {
  let event: AnyHashable?
  let botClockOffset: TimeInterval

  public init(event: AnyHashable?, botClockOffset: TimeInterval) {
    self.event = event
    self.botClockOffset = botClockOffset
  }

  public var body: some View {
    HStack(spacing: Tokens.Space.xs) {
      PulseDot(Palette.accent, size: Tokens.Size.dotSmall, event: event)
      TimelineView(.everyMinute) { tick in
        Text(FullChartWords.liveAt(ClockText.minutes(tick.date.addingTimeInterval(botClockOffset))))
      }
    }
    .font(Tokens.Typography.annotation)
    .foregroundStyle(Palette.textTertiary)
    .fixedSize()
  }
}

/// Accessibility ids of the whole-screen chart, for the UI tests.
public enum FullChartID {
  /// The × that leaves the whole screen.
  static let close = "chart.full.close"
  /// The symbol, the button that opens the day's symbols.
  static let symbol = "chart.full.symbol"
  /// The side column's handle.
  static let side = "chart.full.side"
}

/// The day's symbols, open positions first: chips in even columns, built as they come into view
/// (a live day lists well over a thousand).
public struct FullChartSymbolList: View {
  let symbols: [String]
  let selected: String?
  /// Symbols of the open positions, each with a dot.
  let open: Set<String>
  let popover: Bool
  let pick: @MainActor (String) -> Void
  let close: @MainActor () -> Void
  @ScaledMetric(relativeTo: .footnote) private var width = Tokens.FullChart.symbol

  public init(
    symbols: [String], selected: String?, open: Set<String>, popover: Bool, pick: @escaping @MainActor (String) -> Void,
    close: @escaping @MainActor () -> Void
  ) {
    self.symbols = symbols
    self.selected = selected
    self.open = open
    self.popover = popover
    self.pick = pick
    self.close = close
  }

  public var body: some View {
    ChoicePanel(title: FullChartWords.symbols, popover: popover, close: close) {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: Tokens.Space.s)], alignment: .leading,
        spacing: Tokens.Space.s) {
        ForEach(symbols, id: \.self) { symbol in
          Button {
            close()
            pick(symbol)
          } label: {
            HStack(spacing: Tokens.Space.xs) {
              // Its own width: a chip placed between two pixels is a hair narrower and would break it.
              Text(verbatim: symbol)
                .fixedSize()
              if open.contains(symbol) {
                Circle()
                  .fill(Palette.accent)
                  .frame(width: Tokens.Size.dotSmall, height: Tokens.Size.dotSmall)
                  .accessibilityLabel(Text(FullChartWords.position))
              }
            }
          }
          .buttonStyle(.chip(selected: symbol == selected))
          .fixedSize()
        }
      }
    }
  }
}

import SwiftUI
import TickrKit

/// The whole-screen chart's side column: the live bid and ask, the open position with its result
/// now and its stop, and the bot's trades of the day, newest first; in a replay what the bot held
/// and had done by the minute shown. The handle on its edge folds it
/// away and brings it back. The chart takes the new width at once, in one layout, and the column
/// slides over it.
public struct FullChartSide: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// Grown with Dynamic Type, so a price and its name keep their room.
  @ScaledMetric(relativeTo: .caption) private var width = Tokens.FullChart.side
  let quote: LivePrice?
  let holding: ChartHolding?
  /// The day's trades; nil while the day is being read.
  let trades: [DayTrade]?
  /// The day shown is today.
  let today: Bool
  /// The minute a replay shows; nil outside one.
  let replayed: Date?
  let open: Bool
  let toggle: @MainActor () -> Void

  public init(
    quote: LivePrice?, holding: ChartHolding?, trades: [DayTrade]?, today: Bool, replayed: Date?, open: Bool,
    toggle: @escaping @MainActor () -> Void
  ) {
    self.quote = quote
    self.holding = holding
    self.trades = trades
    self.today = today
    self.replayed = replayed
    self.open = open
    self.toggle = toggle
  }

  public var body: some View {
    HStack(spacing: .zero) {
      handle
      if open {
        column
          .frame(width: width)
          .overlay(alignment: .leading) { FullChartRule(vertical: true) }
          .transition(.moving(from: .trailing, reduceMotion: reduceMotion))
      }
    }
    .frame(maxHeight: .infinity)
    .clipped()
  }

  private var handle: some View {
    Button {
      withAnimation(Tokens.Motion.standard) { toggle() }
    } label: {
      Image(systemName: open ? Symbols.next : Symbols.previous)
        .font(Tokens.Typography.annotationBold)
        .foregroundStyle(Palette.textTertiary)
        .frame(width: Tokens.FullChart.handleWidth, height: Tokens.FullChart.handleHeight)
        .background(Palette.surfaceSunken, in: shape)
        .overlay(shape.strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin))
        // A whole touch target across, though the chart gives up only the handle's width.
        .contentShape(Rectangle().inset(by: (Tokens.FullChart.handleWidth - Tokens.Size.touchTarget) / 2))
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(open ? FullChartWords.hideSide : FullChartWords.showSide))
    .accessibilityIdentifier(FullChartID.side)
  }

  /// Round on the chart's side, flat against the column.
  private var shape: UnevenRoundedRectangle {
    UnevenRoundedRectangle(topLeadingRadius: Tokens.Radius.medium, bottomLeadingRadius: Tokens.Radius.medium)
  }

  private var column: some View {
    ScrollView {
      ChartFacts(quote: quote, holding: holding, trades: trades, today: today, replayed: replayed)
        .padding(.vertical, Tokens.Space.s)
        .padding(.leading, Tokens.Space.m)
        .padding(.trailing, Tokens.Space.s)
    }
    .scrollBounceBehavior(.basedOnSize)
    .scrollEdgeHints()
    .scrollStripFill(Palette.surface)
  }
}

/// What the side column says, on its own: the live bid and ask, the open position and the bot's
/// trades of the day, or in a replay what the bot held and had done by the minute shown (also the
/// usual chart's side pane then).
public struct ChartFacts: View {
  let quote: LivePrice?
  let holding: ChartHolding?
  let trades: [DayTrade]?
  let today: Bool
  let replayed: Date?

  public init(quote: LivePrice?, holding: ChartHolding?, trades: [DayTrade]?, today: Bool, replayed: Date?) {
    self.quote = quote
    self.holding = holding
    self.trades = trades
    self.today = today
    self.replayed = replayed
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      if let replayed {
        let time = ClockText.minutes(replayed)
        section(ReplayWords.positionAt(time)) {
          if let holding { holdingRows(holding) } else { quiet(ReplayWords.noPosition) }
        }
        section(ReplayWords.botBy(time)) {
          if let trades, !trades.isEmpty {
            let result = trades.reduce(0) { $0 + $1.resultUsd.value }
            row(ReplayWords.closedTrades, Money.signedUSD(result), Palette.result(result))
          }
          tradeRows
        }
      } else {
        section(FullChartWords.bidAsk) {
          HStack(spacing: Tokens.Space.s) {
            side(FullChartWords.bid, quote?.bid, Palette.accent, Palette.accentText)
            side(FullChartWords.ask, quote?.ask, Palette.loss, Palette.lossText)
          }
        }
        if let holding { section(FullChartWords.position) { holdingRows(holding) } }
        section(today ? FullChartWords.botToday : FullChartWords.botThatDay) { tradeRows }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func section(_ title: LocalizedStringResource, @ViewBuilder rows: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      Text(title)
        .font(Tokens.Typography.caption.weight(.semibold))
        .foregroundStyle(Palette.textTertiary)
        .accessibilityAddTraits(.isHeader)
      rows()
    }
  }

  /// The bid or the ask on its colour's wash; a dash without a live quote.
  private func side(_ name: LocalizedStringResource, _ price: Decimal?, _ tint: Color, _ text: Color) -> some View {
    VStack(alignment: .leading, spacing: .zero) {
      Text(name)
        .font(Tokens.Typography.caption)
      Text(verbatim: price.map { Money.price($0) } ?? Money.missing)
        .font(Tokens.Typography.captionMono.weight(.semibold))
        .fixedSize()
    }
    .foregroundStyle(text)
    .padding(.horizontal, Tokens.Space.s)
    .padding(.vertical, Tokens.Space.xs)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(tint.opacity(Tokens.Opacity.wash), in: .rect(cornerRadius: Tokens.Radius.medium))
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder
  private func holdingRows(_ holding: ChartHolding) -> some View {
    row(FullChartWords.shares,
      FullChartWords.sharesAt(holding.quantity.grouped, Money.price(holding.entryPrice.value)))
    if let result = holding.result {
      row(ReplayWords.result, Money.signedUSD(result), Palette.result(result))
    } else if let quote {
      let result = quote.unrealized(entry: holding.entryPrice.value, quantity: holding.quantity.value)
      row(FullChartWords.now, Money.signedUSD(result), Palette.result(result))
    }
    row(FullChartWords.stop, holding.stop.map { Money.price($0) } ?? Money.missing,
      holding.coverState?.tone.text ?? Palette.textPrimary)
  }

  /// A line said when there is nothing to list.
  private func quiet(_ words: LocalizedStringResource) -> some View {
    Text(words)
      .font(Tokens.Typography.caption)
      .foregroundStyle(Palette.textTertiary)
  }

  /// Each fill on its own row, newest first: the open position's purchase, then every closed trade's
  /// sale, its result and its purchase.
  @ViewBuilder private var tradeRows: some View {
    if trades?.isEmpty != false && holding == nil {
      quiet(FullChartWords.noTrades)
        .skeleton(trades == nil)
    }
    if let holding {
      row(FullChartWords.bought(ClockText.minutes(holding.boughtAt)),
        FullChartWords.sharesAt(holding.quantity.grouped, Money.price(holding.entryPrice.value)))
    }
    ForEach((trades ?? []).sorted { $0.closedAt.date > $1.closedAt.date }) { trade in
      row(FullChartWords.sold(ClockText.minutes(trade.closedAt.date)),
        FullChartWords.sharesAt(trade.quantity.grouped, Money.price(trade.exitPrice.value)))
      row(FullChartWords.tradeResult, Money.signedUSD(trade.resultUsd.value), Palette.result(trade.resultUsd.value))
      row(FullChartWords.bought(ClockText.minutes(trade.openedAt.date)),
        FullChartWords.sharesAt(trade.quantity.grouped, Money.price(trade.entryPrice.value)))
    }
  }

  private func row(_ name: LocalizedStringResource, _ value: LocalizedStringResource) -> some View {
    row(name, String(localized: value))
  }

  /// A name and its value on one line while both fit whole, else the value under the name.
  private func row(_ name: LocalizedStringResource, _ value: String, _ colour: Color = Palette.textPrimary) -> some View {
    let name = Text(name)
      .font(Tokens.Typography.caption)
      .foregroundStyle(Palette.textTertiary)
    let value = Text(verbatim: value)
      .font(Tokens.Typography.captionMono)
      .foregroundStyle(colour)
    return ViewThatFits(in: .horizontal) {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        name
        Spacer(minLength: .zero)
        value
      }
      VStack(alignment: .leading, spacing: .zero) {
        name
        value
      }
    }
    .accessibilityElement(children: .combine)
  }
}

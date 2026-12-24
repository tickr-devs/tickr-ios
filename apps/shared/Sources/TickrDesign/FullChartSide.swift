import SwiftUI
import TickrKit

/// The whole-screen chart's side column: the live bid and ask, the open position with its result
/// now and its stop, and the bot's trades of the day, newest first. The handle on its edge folds it
/// away and brings it back. The chart takes the new width at once, in one layout, and the column
/// slides over it.
public struct FullChartSide: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// Grown with Dynamic Type, so a price and its name keep their room.
  @ScaledMetric(relativeTo: .caption) private var width = Tokens.FullChart.side
  let quote: LivePrice?
  let position: Position?
  /// The day's trades; nil while the day is being read.
  let trades: [DayTrade]?
  /// The day shown is today.
  let today: Bool
  let open: Bool
  let toggle: @MainActor () -> Void

  public init(
    quote: LivePrice?, position: Position?, trades: [DayTrade]?, today: Bool, open: Bool,
    toggle: @escaping @MainActor () -> Void
  ) {
    self.quote = quote
    self.position = position
    self.trades = trades
    self.today = today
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
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        section(FullChartWords.bidAsk) {
          HStack(spacing: Tokens.Space.s) {
            side(FullChartWords.bid, quote?.bid, Palette.accent, Palette.accentText)
            side(FullChartWords.ask, quote?.ask, Palette.loss, Palette.lossText)
          }
        }
        if let position { positionRows(position) }
        section(today ? FullChartWords.botToday : FullChartWords.botThatDay) { tradeRows }
      }
      .padding(.vertical, Tokens.Space.s)
      .padding(.leading, Tokens.Space.m)
      .padding(.trailing, Tokens.Space.s)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .scrollBounceBehavior(.basedOnSize)
    .scrollEdgeHints()
    .scrollStripFill(Palette.surface)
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

  private func positionRows(_ position: Position) -> some View {
    section(FullChartWords.position) {
      row(FullChartWords.shares,
        FullChartWords.sharesAt(position.quantity.grouped, Money.price(position.entryPrice.value)))
      if let quote {
        let entry = position.entryPrice.value
        let result = quote.unrealized(entry: entry, quantity: position.quantity.value)
        row(FullChartWords.now, Money.signedUSD(result), Palette.result(result))
      }
      row(FullChartWords.stop, position.stop.price.map { Money.price($0.value) } ?? Money.missing,
        position.stop.state.tone.text)
    }
  }

  /// Each fill on its own row, newest first: the open position's purchase, then every closed trade's
  /// sale, its result and its purchase.
  @ViewBuilder private var tradeRows: some View {
    if trades?.isEmpty != false && position == nil {
      Text(FullChartWords.noTrades)
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
        .skeleton(trades == nil)
    }
    if let position {
      row(FullChartWords.bought(ClockText.minutes((position.entry.filledAt ?? position.openedAt).date)),
        FullChartWords.sharesAt(position.quantity.grouped, Money.price(position.entryPrice.value)))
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

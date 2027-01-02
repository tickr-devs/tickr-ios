import SwiftUI
import TickrKit

/// The chosen trade in three parts: why it was bought, why it was sold, what it made. For a stock
/// never bought: which rules kept it away.
public struct BacktestTradeCard: View {
  @Binding var chart: BacktestChart
  /// The rules the day was simulated with, and their units.
  let rules: BacktestRules
  let limits: [BacktestLimitV1]
  let wide: Bool

  public init(chart: Binding<BacktestChart>, rules: BacktestRules, limits: [BacktestLimitV1], wide: Bool) {
    _chart = chart
    self.rules = rules
    self.limits = limits
    self.wide = wide
  }

  public var body: some View {
    Group {
      switch chart.stage {
      case .none: notBought
      case .waiting: notYet
      case .holding, .sold: trade
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .tickrCard()
  }

  // MARK: Bought

  @ViewBuilder private var trade: some View {
    if let chosen = chart.chosen {
      if wide {
        // Each part asks for its least width, so a long sentence wraps instead of stacking them all.
        ViewThatFits(in: .horizontal) {
          HStack(alignment: .top, spacing: .zero) {
            bought(chosen).frame(minWidth: Tokens.Backtest.checksLeast, idealWidth: Tokens.Backtest.checksLeast)
            Divider().overlay(Palette.separator)
            sold(chosen).frame(minWidth: Tokens.Backtest.partLeast, idealWidth: Tokens.Backtest.partLeast)
            Divider().overlay(Palette.separator)
            made(chosen).frame(minWidth: Tokens.Backtest.partLeast, idealWidth: Tokens.Backtest.partLeast)
          }
          .fixedSize(horizontal: false, vertical: true)
          stacked(chosen)
        }
      } else {
        stacked(chosen)
      }
    }
  }

  private func stacked(_ chosen: BacktestTradeV1) -> some View {
    VStack(alignment: .leading, spacing: .zero) {
      made(chosen)
      Divider().overlay(Palette.separator)
      bought(chosen)
      Divider().overlay(Palette.separator)
      sold(chosen)
    }
  }

  private func bought(_ chosen: BacktestTradeV1) -> some View {
    part {
      HStack(spacing: Tokens.Space.s) {
        title(BacktestText.boughtFor(ClockText.minutes(chosen.boughtAt.date), Money.price(chosen.buyPrice.value)))
        if chart.trades.count > 1 {
          Spacer(minLength: Tokens.Space.s)
          SegmentSwitch(options: chart.trades.indices.map { ($0, Text(verbatim: "\($0 + 1)")) },
            selection: Binding(get: { chart.trade }, set: { chart.chooseTrade($0) }), fit: true)
        }
      }
      checks
    }
  }

  private func sold(_ chosen: BacktestTradeV1) -> some View {
    part {
      if chart.stage == .holding {
        title(BacktestText.holding)
        if let stop = chart.stop { line(BacktestText.stopNow(Money.price(stop.price.value))) }
      } else {
        title(BacktestText.soldFor(ClockText.minutes(chosen.soldAt.date), Money.price(chosen.sellPrice.value)))
        line(BacktestText.why(chosen.exit))
      }
    }
  }

  private func made(_ chosen: BacktestTradeV1) -> some View {
    let holding = chart.stage == .holding
    let net = holding ? chart.openResult.map(Money.decimal) ?? 0 : chosen.netUsd.value
    return part {
      Text(verbatim: Money.signedUSD(net))
        .font(Tokens.Typography.metric)
        .foregroundStyle(Palette.result(net))
      BacktestFigureRow(BacktestText.shares, Money.number(Decimal(chosen.shares), fractionDigits: 0))
      BacktestFigureRow(BacktestText.paid, Money.wholeUSD(Decimal(chosen.shares) * chosen.buyPrice.value))
      BacktestFigureRow(BacktestText.held, String(localized: BacktestText.minutes("\(chart.heldMinutes)")))
      if !holding { BacktestFigureRow(BacktestText.highestLater, Money.price(chosen.highestPrice.value)) }
    }
  }

  // MARK: Not bought

  private var notYet: some View {
    part {
      title(BacktestText.notYet)
      line(BacktestText.notYetWhy)
    }
  }

  private var notBought: some View {
    part {
      title(BacktestText.notBought)
      switch chart.heading {
      case .refused(let time, let refusal): line(BacktestText.why(refusal, at: ClockText.minutes(time)))
      case .closest(let time):
        let missing = chart.checks?.filter { !$0.holds }.count ?? 0
        line(BacktestText.closestMinute(ClockText.minutes(time), "\(missing)", "\(chart.checks?.count ?? 0)"))
      case .playing: line(BacktestText.notYetWhy)
      case .bought, .nothing:
        line(chart.stock.source.counted ? BacktestText.noTrades : BacktestText.notCounted)
      }
      checks
    }
  }

  // MARK: Parts

  private func part(@ViewBuilder _ content: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) { content() }
      .frame(maxWidth: .infinity, alignment: .topLeading)
      .padding(Tokens.Space.l)
  }

  private func title(_ text: LocalizedStringResource) -> some View {
    Text(text)
      .font(Tokens.Typography.subheadlineStrong)
      .foregroundStyle(Palette.textPrimary)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityAddTraits(.isHeader)
  }

  private func line(_ text: LocalizedStringResource) -> some View {
    Text(text)
      .font(Tokens.Typography.callout)
      .foregroundStyle(Palette.textSecondary)
      .fixedSize(horizontal: false, vertical: true)
  }

  /// Every rule at that minute: what it asks and what was measured.
  @ViewBuilder private var checks: some View {
    ForEach(chart.checks ?? [], id: \.rule) { check in
      if let asks = BacktestText.asks(check.rule, limit: limit(check.rule)) {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          Image(systemName: check.holds ? BacktestSymbols.held : BacktestSymbols.missed)
            .font(Tokens.Typography.chevron)
            .foregroundStyle(check.holds ? Palette.profitText : Palette.droppedText)
            .accessibilityLabel(Text(check.holds ? BacktestText.isMet : BacktestText.isNotMet))
          Text(asks)
            .font(Tokens.Typography.callout)
            .foregroundStyle(Palette.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
          Text(verbatim: BacktestFigures.measured(check))
            .font(Tokens.Typography.captionMono)
            .foregroundStyle(Palette.textSecondary)
            .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
      }
    }
  }

  private func limit(_ rule: String) -> String {
    guard let limit = limits.first(where: { $0.group == .entry && $0.rule == rule }), let value = rules.value(limit)
    else { return Money.missing }
    return BacktestFigures.value(value, unit: limit.unit)
  }
}

/// A figure's name and the figure at the other end of the line.
struct BacktestFigureRow: View {
  let name: LocalizedStringResource
  let value: String
  let color: Color

  init(_ name: LocalizedStringResource, _ value: String, color: Color = Palette.textPrimary) {
    self.name = name
    self.value = value
    self.color = color
  }

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
      Text(name)
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textTertiary)
        .frame(maxWidth: .infinity, alignment: .leading)
      Text(verbatim: value)
        .font(Tokens.Typography.calloutMono)
        .foregroundStyle(color)
    }
    .accessibilityElement(children: .combine)
  }
}

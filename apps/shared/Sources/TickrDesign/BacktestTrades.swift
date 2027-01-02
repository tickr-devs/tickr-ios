import SwiftUI
import TickrKit

/// The run's best or worst trades; a press shows the trade on its chart.
struct BacktestTradesCard: View {
  let model: BacktestModel
  let wide: Bool
  let open: @MainActor (BacktestTradeV1) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      HStack {
        BacktestCardTitle(BacktestText.tradesName)
        Spacer(minLength: Tokens.Space.s)
        SegmentSwitch(options: [(BacktestOrder.best, Text(BacktestText.best)), (.worst, Text(BacktestText.worst))],
          selection: Binding(get: { model.order }, set: { model.list($0) }), fit: true)
      }
      if let list = model.trades {
        if list.trades.isEmpty {
          Text(BacktestText.noBuys).font(Tokens.Typography.callout).foregroundStyle(Palette.textPrimary)
          Text(BacktestText.loosen).font(Tokens.Typography.callout).foregroundStyle(Palette.textTertiary)
        }
        LazyVStack(spacing: .zero) {
          ForEach(list.trades, id: \.self) { trade in
            Button { open(trade) } label: { row(trade) }
              .buttonStyle(.selectionRow(radius: Tokens.Radius.small))
              .accessibilityIdentifier(BacktestID.trade)
            Divider().overlay(Palette.separator)
          }
        }
        if list.trades.count < list.total, !model.allTrades {
          Button { model.listAllTrades() } label: { Text(BacktestText.showAll("\(list.total)")) }
            .buttonStyle(.action(.ghost, size: .compact))
        }
      } else if let failure = model.tradesFailure {
        HStack(spacing: Tokens.Space.s) {
          ReadFailureNote(BacktestText.tradesFailed, detail: failure)
          Spacer(minLength: Tokens.Space.s)
          Button { model.readTradesAgain() } label: { Text(BacktestText.retry) }
            .buttonStyle(.action(.ghost, size: .compact))
        }
      } else {
        Skeleton(nil) {
          VStack(spacing: Tokens.Space.m) {
            ForEach(0..<BacktestModel.listedTrades, id: \.self) { _ in SkeletonBlock(.line) }
          }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(Tokens.Space.l)
    .tickrCard()
  }

  private func row(_ trade: BacktestTradeV1) -> some View {
    HStack(spacing: Tokens.Space.m) {
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        Text(verbatim: trade.symbol)
          .font(Tokens.Typography.calloutMono.weight(.semibold))
          .foregroundStyle(Palette.textPrimary)
        Text(verbatim: DayText.day(trade.day)).font(Tokens.Typography.caption).foregroundStyle(Palette.textTertiary)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      VStack(alignment: wide ? .leading : .trailing, spacing: Tokens.Space.xxs) {
        Text(verbatim: times(trade)).font(Tokens.Typography.captionMono).foregroundStyle(Palette.textSecondary)
        Text(BacktestText.name(trade.exit)).font(Tokens.Typography.caption).foregroundStyle(Palette.textTertiary)
      }
      .frame(maxWidth: wide ? .infinity : nil, alignment: .leading)
      Text(verbatim: Money.signedUSD(trade.netUsd.value))
        .font(Tokens.Typography.calloutMono.weight(.semibold))
        .foregroundStyle(Palette.result(trade.netUsd.value))
        .frame(maxWidth: wide ? .infinity : nil, alignment: .trailing)
    }
    .padding(.vertical, Tokens.Space.s)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }

  /// "11:01 at 112.11 – 19:56 at 114.64" on a wide screen, the two times alone on a narrow one.
  private func times(_ trade: BacktestTradeV1) -> String {
    [(trade.boughtAt, trade.buyPrice), (trade.soldAt, trade.sellPrice)].map { at, price in
      wide ? ClockText.minutes(at.date) + BacktestFigures.gap + Money.price(price.value) : ClockText.minutes(at.date)
    }
    .joined(separator: BacktestFigures.dash)
  }
}

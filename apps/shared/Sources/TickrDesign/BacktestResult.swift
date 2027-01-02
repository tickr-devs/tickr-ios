import SwiftUI
import TickrKit

/// The money of the chosen rules over all chosen days: the total and its line, the figures behind
/// it, the other sets beside it, the days, the ways it sold and the trades.
public struct BacktestResult: View {
  let model: BacktestModel
  let wide: Bool
  /// Shows a trade's day and chart.
  let open: @MainActor (BacktestTradeV1) -> Void
  /// The other sets whose lines are drawn.
  @State private var drawn: Set<String> = []

  public init(model: BacktestModel, wide: Bool, open: @escaping @MainActor (BacktestTradeV1) -> Void) {
    self.model = model
    self.wide = wide
    self.open = open
  }

  public var body: some View {
    if let run = model.run, !run.days.isEmpty {
      if wide {
        VStack(spacing: Tokens.Space.m) {
          HStack(alignment: .top, spacing: Tokens.Space.m) {
            money(run).frame(maxHeight: .infinity, alignment: .top).tickrCard()
            VStack(spacing: Tokens.Space.m) {
              BacktestFiguresCard(run: run, model: model)
              BacktestCompareCard(model: model, drawn: $drawn)
            }
            .frame(width: Tokens.Size.sideColumn)
          }
          .fixedSize(horizontal: false, vertical: true)
          HStack(alignment: .top, spacing: Tokens.Space.m) {
            byDay(run)
            howSold(run)
          }
          BacktestTradesCard(model: model, wide: true, open: open)
        }
      } else {
        VStack(spacing: Tokens.Space.m) {
          money(run).tickrCard()
          BacktestFiguresCard(run: run, model: model)
          BacktestCompareCard(model: model, drawn: $drawn)
          byDay(run)
          howSold(run)
          BacktestTradesCard(model: model, wide: false, open: open)
        }
      }
    }
  }

  // MARK: The total

  private func money(_ run: BacktestRunV1) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      Text(verbatim: [model.set?.title, BacktestFigures.period(run.firstDay, run.lastDay)].compactMap(\.self)
        .joined(separator: BacktestFigures.separator))
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
      Text(verbatim: Money.signedUSD(run.summary.netUsd.value))
        .font(Tokens.Typography.hero)
        .foregroundStyle(Palette.result(run.summary.netUsd.value))
        .fixedSize(horizontal: false, vertical: true)
      BacktestMoneyChart(days: run.days.map(\.day), lines: lines(run),
        height: wide ? Tokens.Backtest.moneyHeightWide : Tokens.Backtest.moneyHeight)
        // Its top line carries a value of its own, which is not the total above it.
        .padding(.top, Tokens.Space.s)
      Text(BacktestText.simulated)
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textQuaternary)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(Tokens.Space.l)
  }

  private func lines(_ run: BacktestRunV1) -> [BacktestMoneyChart.Line] {
    var found: [BacktestMoneyChart.Line] = []
    for (place, set) in model.sets.enumerated() where set.id != model.setID && drawn.contains(set.id) {
      guard let other = model.compared[set.id] else { continue }
      found.append(.init(id: set.id, curve: BacktestCurve(other), color: BacktestSetDot.color(place), chosen: false))
    }
    let place = model.sets.firstIndex { $0.id == model.setID } ?? 0
    found.append(.init(id: run.key, curve: BacktestCurve(run), color: BacktestSetDot.color(place), chosen: true))
    return found
  }

  // MARK: Where it came from

  private func byDay(_ run: BacktestRunV1) -> some View {
    BacktestBarsCard(groups: [.init(title: BacktestText.byDay, bars: run.days.map { day in
      .init(id: day.day.description, name: Text(verbatim: DayText.day(day.day)), count: nil, net: day.netUsd.value) {
        model.choose(day: day.day)
        model.part = .day
      }
    })])
  }

  private func howSold(_ run: BacktestRunV1) -> some View {
    BacktestBarsCard(groups: [
      .init(title: BacktestText.howSold, bars: run.exits.map { exit in
        .init(id: exit.exit.rawValue, name: Text(BacktestText.name(exit.exit)), count: exit.trades,
          net: exit.netUsd.value)
      }),
      .init(title: BacktestText.closedName, bars: [
        .init(id: BacktestFigures.upID, name: Text(BacktestText.up), count: nil, net: run.closedUpUsd.value),
        .init(id: BacktestFigures.downID, name: Text(BacktestText.down), count: nil, net: run.closedDownUsd.value),
      ]),
    ])
  }
}

/// The figures behind the total.
struct BacktestFiguresCard: View {
  let run: BacktestRunV1
  let model: BacktestModel

  var body: some View {
    let sum = run.summary
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: Tokens.Backtest.tileLeast), alignment: .leading)],
        alignment: .leading, spacing: Tokens.Space.m) {
        BacktestTile(BacktestText.buysName, "\(sum.buys)")
        BacktestTile(BacktestText.won, BacktestFigures.won(sum))
        if let ratio = sum.gainPerLoss {
          BacktestTile(BacktestText.gainPerLoss, Money.usd(ratio), color: Palette.result(ratio - 1))
        } else {
          BacktestTile(BacktestText.gainPerLoss, String(localized: BacktestText.noLosses))
        }
        BacktestTile(BacktestText.deepestFall, Money.signedWholeUSD(-sum.deepestFallUsd.value),
          color: Palette.result(-sum.deepestFallUsd.value))
        BacktestTile(BacktestText.daysInPlus,
          String(localized: BacktestText.daysOf("\(sum.daysInPlus)", "\(sum.days)")))
        BacktestTile(BacktestText.withoutBest(sum.bestLeftOut), Money.signedWholeUSD(sum.withoutBestUsd.value),
          color: Palette.result(sum.withoutBestUsd.value))
      }
      if sum.netUsd.value > 0, sum.withoutBestUsd.value <= 0 {
        InfoCaption(BacktestText.restsOnFew, tone: .warning)
      }
      Divider().overlay(Palette.separator)
      if let money = BacktestMoneyLink.words(model.rules) {
        Text(money).font(Tokens.Typography.captionMono).foregroundStyle(Palette.textSecondary)
      }
      BacktestFigureRow(BacktestText.beforeSlippage, Money.signedWholeUSD(sum.netUsd.value + sum.slippageUsd.value),
        color: Palette.result(sum.netUsd.value + sum.slippageUsd.value))
      BacktestFigureRow(BacktestText.lostOnSlippage, Money.signedWholeUSD(-sum.slippageUsd.value))
      HeaderLink(BacktestText.changeMoney) { model.part = .rules }
    }
    .padding(Tokens.Space.l)
    .tickrCard()
  }
}

/// A figure under its name.
struct BacktestTile: View {
  let name: LocalizedStringResource
  let value: String
  let color: Color

  init(_ name: LocalizedStringResource, _ value: String, color: Color = Palette.textPrimary) {
    self.name = name
    self.value = value
    self.color = color
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(name).font(Tokens.Typography.caption).foregroundStyle(Palette.textTertiary)
      Text(verbatim: value).font(Tokens.Typography.figure).foregroundStyle(color)
    }
    .accessibilityElement(children: .combine)
  }
}

/// Every set's result over the same days; a press draws its line.
struct BacktestCompareCard: View {
  let model: BacktestModel
  @Binding var drawn: Set<String>

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      BacktestCardTitle(BacktestText.compare)
      ForEach(Array(model.sets.enumerated()), id: \.element.id) { place, set in
        row(set, place)
        Divider().overlay(Palette.separator)
      }
      Text(BacktestText.drawLine).font(Tokens.Typography.caption).foregroundStyle(Palette.textQuaternary)
    }
    .padding(Tokens.Space.l)
    .tickrCard()
  }

  private func row(_ set: BacktestSetV1, _ place: Int) -> some View {
    let chosen = set.id == model.setID, shown = chosen || drawn.contains(set.id)
    let run = chosen ? model.run : model.compared[set.id]
    return Button { drawn.formSymmetricDifference([set.id]) } label: {
      HStack(spacing: Tokens.Space.s) {
        BacktestSetDot(place: place)
        Text(verbatim: set.title)
          .font(Tokens.Typography.callout)
          .foregroundStyle(Palette.textPrimary)
          .frame(maxWidth: .infinity, alignment: .leading)
        if let sum = run?.summary {
          Text(verbatim: "\(sum.buys)").foregroundStyle(Palette.textTertiary)
          Text(verbatim: Money.signedWholeUSD(sum.netUsd.value))
            .foregroundStyle(Tone.result(sum.netUsd.value, fractionDigits: 0).text)
        } else {
          Text(BacktestText.notCalculated).foregroundStyle(Palette.textQuaternary)
        }
      }
      .font(Tokens.Typography.calloutMono)
      .opacity(shown ? 1 : Tokens.Opacity.medium)
      .frame(minHeight: Tokens.Size.touchTarget)
      .contentShape(.rect)
    }
    .buttonStyle(.glyph)
    .disabled(chosen || run == nil)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(shown ? .isSelected : [])
  }
}

/// A card's title inside the Backtest.
struct BacktestCardTitle: View {
  let title: LocalizedStringResource

  init(_ title: LocalizedStringResource) { self.title = title }

  var body: some View {
    Text(title)
      .font(Tokens.Typography.subheadlineStrong)
      .foregroundStyle(Palette.textPrimary)
      .accessibilityAddTraits(.isHeader)
  }
}

/// Results as bars from a middle line: a win to the right, a loss to the left.
struct BacktestBarsCard: View {
  struct Bar: Identifiable {
    let id: String
    let name: Text
    let count: Int?
    let net: Decimal
    /// What a press opens; nil for a bar that only shows.
    var open: (@MainActor () -> Void)?
  }
  struct Group {
    let title: LocalizedStringResource
    let bars: [Bar]
  }

  let groups: [Group]

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.l) {
      ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
          BacktestCardTitle(group.title)
          let most = group.bars.map { abs($0.net) }.max() ?? 0
          ForEach(group.bars) { bar in
            if let open = bar.open {
              Button(action: open) { row(bar, most) }.buttonStyle(.glyph)
            } else {
              row(bar, most)
            }
          }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .topLeading)
    .padding(Tokens.Space.l)
    .tickrCard()
  }

  private func row(_ bar: Bar, _ most: Decimal) -> some View {
    HStack(spacing: Tokens.Space.s) {
      HStack(spacing: Tokens.Space.xs) {
        bar.name.foregroundStyle(Palette.textPrimary)
        if let count = bar.count { Text(verbatim: "\(count)").foregroundStyle(Palette.textQuaternary) }
      }
      .font(Tokens.Typography.caption)
      .multilineTextAlignment(.leading)
      .frame(minWidth: Tokens.Backtest.barWords, alignment: .leading)
      GeometryReader { room in
        let share = most > 0 ? NSDecimalNumber(decimal: abs(bar.net) / most).doubleValue : 0
        let middle = room.size.width / 2, width = middle * share
        Capsule().fill(Palette.segmentTrack)
        Capsule()
          .fill(bar.net < 0 ? Palette.dropped : Palette.profit)
          .frame(width: width)
          .offset(x: bar.net < 0 ? middle - width : middle)
      }
      .frame(height: Tokens.Backtest.barHeight)
      Text(verbatim: Money.signedWholeUSD(bar.net))
        .font(Tokens.Typography.captionMono)
        .foregroundStyle(Tone.result(bar.net, fractionDigits: 0).text)
        .frame(minWidth: Tokens.Backtest.barAmount, alignment: .trailing)
    }
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }
}

import SwiftUI
import TickrKit

/// The stocks of the chosen day: what the rules bought, the gainers, the losers or all of them.
public struct BacktestStockList: View {
  let model: BacktestModel
  /// The Mac and the iPad: the list scrolls inside its card and the chosen stock is marked.
  let wide: Bool
  let open: @MainActor (String) -> Void
  @State private var all = false

  /// Rows before "Show all", where the page scrolls.
  static let first = 40

  /// `open` shows a stock.
  public init(model: BacktestModel, wide: Bool, open: @escaping @MainActor (String) -> Void) {
    self.model = model
    self.wide = wide
    self.open = open
  }

  public var body: some View {
    VStack(spacing: .zero) {
      filters.padding(Tokens.Space.s)
      Divider().overlay(Palette.separator)
      if wide {
        ScrollView { rows }.scrollEdgeHints()
      } else {
        rows
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
    .tickrCard()
    .onChange(of: model.day) { all = false }
    .onChange(of: model.filter) { all = false }
  }

  // MARK: Which stocks

  private var filters: some View {
    HStack(spacing: Tokens.Space.xs) {
      ForEach(BacktestModel.Filter.allCases, id: \.self) { filter in
        let chosen = filter == model.filter
        Button { model.filter = filter } label: {
          VStack(spacing: Tokens.Space.xxs) {
            Text(Self.name(filter)).font(Tokens.Typography.caption.weight(.semibold))
            Text(verbatim: "\(model.count(filter))").font(Tokens.Typography.annotation)
          }
          .foregroundStyle(chosen ? Palette.textPrimary : Palette.textTertiary)
          .frame(maxWidth: .infinity, minHeight: Tokens.Size.touchTarget)
        }
        .buttonStyle(.selectionRow(chosen: chosen, radius: Tokens.Radius.medium))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier(BacktestID.filter)
      }
    }
  }

  static func name(_ filter: BacktestModel.Filter) -> LocalizedStringResource {
    switch filter {
    case .bought: BacktestText.bought
    case .gainers: BacktestText.gainers
    case .losers: BacktestText.losers
    case .all: BacktestText.all
    }
  }

  // MARK: The stocks

  @ViewBuilder private var rows: some View {
    if let day = model.stocks {
      let listed = model.listed, shown = all || wide ? listed[...] : listed.prefix(Self.first)
      LazyVStack(alignment: .leading, spacing: .zero) {
        if listed.isEmpty { nothing }
        ForEach(shown, id: \.symbol) { stock in
          BacktestStockRow(stock: stock, counted: day.counted, chosen: wide && stock.symbol == model.symbol) {
            open(stock.symbol)
          }
          Divider().overlay(Palette.separator)
        }
        if shown.count < listed.count {
          link(BacktestText.showAll("\(listed.count)")) { all = true }
        }
        Text(BacktestText.market(Self.count(day.rose), Self.count(day.fell), Self.count(day.stocks.count)))
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.textQuaternary)
          .padding(Tokens.Space.m)
      }
    } else if let failure = model.stocksFailure {
      ReadFailureNote(BacktestText.dayFailed, detail: failure, standsAlone: true).padding(Tokens.Space.m)
    } else {
      Skeleton(nil) {
        VStack(spacing: Tokens.Space.l) {
          ForEach(0..<Tokens.Lists.cappedRows, id: \.self) { _ in SkeletonBlock(.line) }
        }
      }
      .padding(Tokens.Space.m)
    }
  }

  private static func count(_ number: Int) -> String { Money.number(Decimal(number), fractionDigits: 0) }

  @ViewBuilder private var nothing: some View {
    if model.filter == .bought {
      Text(model.stocks?.counted == true ? BacktestText.noneBought : BacktestText.notCounted)
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textSecondary)
        .padding([.top, .horizontal], Tokens.Space.m)
      link(BacktestText.seeGainers) { model.filter = .gainers }
    }
  }

  private func link(_ title: LocalizedStringResource, action: @escaping @MainActor () -> Void) -> some View {
    Button(action: action) {
      HStack(spacing: Tokens.Space.xs) {
        Text(title)
        Image(systemName: Symbols.next).font(Tokens.Typography.chevron)
      }
      .font(Tokens.Typography.callout.weight(.semibold))
      .foregroundStyle(Palette.infoText)
      .padding(.horizontal, Tokens.Space.m)
      .frame(minHeight: Tokens.Size.touchTarget)
      .contentShape(.rect)
    }
    .buttonStyle(.glyph)
  }
}

/// One stock of the day: its rise, its line and what the rules made on it, or why they did not buy.
struct BacktestStockRow: View {
  let stock: BacktestStockRowV1
  /// The rules have a result for the day.
  let counted: Bool
  let chosen: Bool
  let open: @MainActor () -> Void

  var body: some View {
    Button(action: open) {
      HStack(spacing: Tokens.Space.s) {
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          Text(verbatim: stock.symbol)
            .font(Tokens.Typography.calloutMono.weight(.semibold))
            .foregroundStyle(Palette.textPrimary)
          Text(verbatim: Percent.signed(points: stock.changePercent.value, fractionDigits: Percent.moverDigits))
            .font(Tokens.Typography.captionMono)
            .foregroundStyle(Palette.result(stock.changePercent.value))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        BacktestSparkline(values: stock.line.map { NSDecimalNumber(decimal: $0.value).doubleValue },
          marks: stock.marks, lost: (stock.netUsd?.value ?? 0) < 0)
        outcome.frame(maxWidth: .infinity, alignment: .trailing)
      }
      .padding(.horizontal, Tokens.Space.m)
      .padding(.vertical, Tokens.Space.s)
      .contentShape(.rect)
    }
    .buttonStyle(.selectionRow(chosen: chosen))
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(chosen ? [.isButton, .isSelected] : .isButton)
    .accessibilityIdentifier(BacktestID.stock)
  }

  @ViewBuilder private var outcome: some View {
    if let net = stock.netUsd?.value {
      VStack(alignment: .trailing, spacing: Tokens.Space.xxs) {
        Text(verbatim: Money.signedWholeUSD(net))
          .font(Tokens.Typography.calloutMono.weight(.semibold))
          .foregroundStyle(Tone.result(net, fractionDigits: 0).text)
        Text(stock.buys > 1 ? BacktestText.buys(stock.buys) : BacktestText.boughtOnce)
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.textTertiary)
      }
    } else if counted {
      Text(stock.refusal.map(BacktestText.name) ?? BacktestText.notBought)
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
        .multilineTextAlignment(.trailing)
    }
  }
}

/// A stock's day as a still line, with a dot where each trade was bought and one where it was sold.
struct BacktestSparkline: View {
  let values: [Double]
  let marks: [BacktestMarkV1]
  /// The trades lost money: their sales take the colour of a loss.
  let lost: Bool

  var body: some View {
    Canvas { context, size in
      guard let low = values.min(), let high = values.max(), values.count > 1 else { return }
      let room = CGRect(origin: .zero, size: size).insetBy(dx: Tokens.Stroke.bold, dy: Tokens.Stroke.bold)
      let points = values.enumerated().map { place, value in
        CGPoint(x: room.minX + room.width * CGFloat(place) / CGFloat(values.count - 1),
          y: high > low ? room.maxY - room.height * (value - low) / (high - low) : room.midY)
      }
      context.stroke(Path { $0.addLines(points) }, with: .color(Palette.textQuaternary),
        lineWidth: Tokens.Stroke.regular)
      for mark in marks {
        dot(mark.bought, on: points, Palette.info, in: context)
        dot(mark.sold, on: points, lost ? Palette.candleDown : Palette.candleUp, in: context)
      }
    }
    .frame(width: Tokens.Backtest.sparkWidth, height: Tokens.Backtest.sparkHeight)
    .accessibilityHidden(true)
  }

  private func dot(_ place: Int, on points: [CGPoint], _ color: Color, in context: GraphicsContext) {
    guard points.indices.contains(place) else { return }
    let size = Tokens.Backtest.sparkDot, centre = points[place]
    context.fill(Path(ellipseIn: CGRect(x: centre.x - size / 2, y: centre.y - size / 2, width: size, height: size)),
      with: .color(color))
  }
}

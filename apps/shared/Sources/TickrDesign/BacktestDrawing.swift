import SwiftUI
import TickrKit

/// Draws a `BacktestPlot`, from the back to the front.
struct BacktestDrawing {
  let plot: BacktestPlot
  let averages: Bool
  let pointed: CGPoint?

  private var chart: BacktestChart { plot.chart }

  func draw(in context: inout GraphicsContext) {
    var inside = context
    inside.clip(to: Path(CGRect(x: 0, y: 0, width: plot.width, height: plot.height)))
    hours(&inside)
    stretches(&inside)
    scales(&context, &inside)
    candles(&inside)
    lines(&inside)
    trades(&inside)
    note(&inside)
    crosshair(&context, &inside)
  }

  private func column(_ range: ClosedRange<Double>) -> Path {
    Path(CGRect(x: range.lowerBound, y: 0, width: range.upperBound - range.lowerBound, height: plot.height))
  }

  private func line(_ from: CGPoint, _ to: CGPoint) -> Path {
    Path { path in
      path.move(to: from)
      path.addLine(to: to)
    }
  }

  private func hours(_ context: inout GraphicsContext) {
    let band = Palette.textPrimary.opacity(Tokens.Chart.extendedBandOpacity(context.environment.colorScheme))
    for range in plot.extendedHours { context.fill(column(range), with: .color(band)) }
  }

  private func stretches(_ context: inout GraphicsContext) {
    for range in plot.stretches {
      context.fill(column(range), with: .color(Palette.info.opacity(Tokens.Backtest.stretch)))
    }
    guard let framed = plot.framed else { return }
    context.fill(column(framed.range), with: .color(Palette.info.opacity(Tokens.Backtest.framed)))
    for x in framed.open ? [framed.range.lowerBound] : [framed.range.lowerBound, framed.range.upperBound] {
      context.stroke(line(CGPoint(x: x, y: 0), CGPoint(x: x, y: plot.height)), with: .color(Palette.info),
        lineWidth: Tokens.Stroke.regular)
    }
  }

  private func scales(_ context: inout GraphicsContext, _ inside: inout GraphicsContext) {
    for price in plot.levels {
      let y = plot.y(price)
      inside.stroke(line(CGPoint(x: 0, y: y), CGPoint(x: plot.width, y: y)), with: .color(Palette.separator),
        lineWidth: Tokens.Stroke.thin)
      context.draw(label(Money.price(price)), at: CGPoint(x: plot.width + Tokens.Space.s, y: y), anchor: .leading)
    }
    for time in plot.times {
      context.draw(label(ClockText.minutes(time)), at: CGPoint(x: plot.x(time), y: plot.height + Tokens.Space.xs),
        anchor: .top)
    }
  }

  private func label(_ text: String, _ color: Color = Palette.textTertiary) -> Text {
    Text(verbatim: text).font(Tokens.Typography.annotation).foregroundStyle(color)
  }

  private func candles(_ context: inout GraphicsContext) {
    let width = plot.bodyWidth
    for rising in [true, false] {
      var wicks = Path(), bodies = Path(), volumes = Path()
      for candle in plot.candles where (candle.close >= candle.open) == rising {
        let x = plot.middle(candle)
        wicks.move(to: CGPoint(x: x, y: plot.y(candle.high)))
        wicks.addLine(to: CGPoint(x: x, y: plot.y(candle.low)))
        let top = plot.y(max(candle.open, candle.close)), bottom = plot.y(min(candle.open, candle.close))
        bodies.addRect(CGRect(x: x - width / 2, y: top, width: width, height: max(1, bottom - top)))
        let volume = plot.volume(candle)
        volumes.addRect(CGRect(x: x - width / 2, y: plot.height - volume, width: width, height: volume))
      }
      let color = rising ? Palette.candleUp : Palette.candleDown
      context.fill(volumes, with: .color(color.opacity(Tokens.Backtest.volume)))
      context.stroke(wicks, with: .color(color), lineWidth: Tokens.Stroke.thin)
      context.fill(bodies, with: .color(color))
    }
  }

  private func lines(_ context: inout GraphicsContext) {
    var drawn = [(chart.stock.vwap, Palette.seriesVWAP)]
    if averages { drawn += [(chart.stock.fastAverage, Palette.seriesFastEMA), (chart.stock.slowAverage, Palette.info)] }
    for (values, color) in drawn {
      context.stroke(Path { $0.addLines(plot.line(values)) }, with: .color(color), lineWidth: Tokens.Stroke.regular)
    }
  }

  // MARK: Trades

  private func trades(_ context: inout GraphicsContext) {
    if let trade = chart.chosen, chart.stage != .waiting {
      let y = plot.y(trade.buyPrice.figure)
      let until = min(trade.soldAt.date, chart.moment)
      context.stroke(line(CGPoint(x: plot.x(trade.boughtAt.date), y: y), CGPoint(x: plot.x(until), y: y)),
        with: .color(Palette.info), style: StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dash))
      context.stroke(Path { $0.addLines(plot.stopLine) }, with: .color(Palette.loss), lineWidth: Tokens.Stroke.regular)
    }
    for trade in chart.shownTrades {
      let chosen = trade == chart.chosen
      let bought = CGPoint(x: plot.x(trade.boughtAt.date), y: plot.y(trade.buyPrice.figure))
      mark(bought, up: true, color: Palette.info, in: &context)
      if chosen {
        plate(BacktestText.buyAt(Money.price(trade.buyPrice.value)), at: bought, under: true, .info, &context)
      }
      guard chart.stage(of: trade) == .sold else { continue }
      let sold = CGPoint(x: plot.x(trade.soldAt.date), y: plot.y(trade.sellPrice.figure))
      let tone = trade.netUsd.value < 0 ? Palette.candleDown : Palette.candleUp
      mark(sold, up: false, color: tone, in: &context)
      if chosen {
        plate(BacktestText.sellAt(Money.price(trade.sellPrice.value)), at: sold, under: false,
          trade.netUsd.value < 0 ? .loss : .profit, &context)
      }
    }
  }

  /// A triangle that points at the price: from below at a purchase, from above at a sale.
  private func mark(_ place: CGPoint, up: Bool, color: Color, in context: inout GraphicsContext) {
    let way: CGFloat = up ? 1 : -1
    let tip = place.y + way * Tokens.Backtest.markGap
    let base = tip + way * Tokens.Backtest.markHeight
    let triangle = Path { path in
      path.addLines([CGPoint(x: place.x, y: tip), CGPoint(x: place.x + Tokens.Backtest.markWidth / 2, y: base),
        CGPoint(x: place.x - Tokens.Backtest.markWidth / 2, y: base)])
      path.closeSubpath()
    }
    context.fill(triangle, with: .color(color))
    context.stroke(triangle, with: .color(Palette.surface), lineWidth: Tokens.Stroke.thin)
  }

  /// "Buy 112.11" at the chosen trade's triangle, whole within the prices' part of the plot.
  private func plate(
    _ words: LocalizedStringResource, at place: CGPoint, under: Bool, _ tone: Tone, _ context: inout GraphicsContext
  ) {
    guard (0...plot.width).contains(place.x) else { return }
    let text = context.resolve(Text(words).font(Tokens.Typography.annotationBold).foregroundStyle(tone.text))
    let words = text.measure(in: CGSize(width: plot.width, height: plot.height))
    let size = CGSize(width: words.width + Tokens.Backtest.plateSide + Tokens.Backtest.plateSide,
      height: words.height + Tokens.Backtest.plateTop + Tokens.Backtest.plateTop)
    let away = Tokens.Backtest.markGap + Tokens.Backtest.markGap + Tokens.Backtest.markHeight
    let x = min(max(place.x - size.width / 2, Tokens.Space.xxs), plot.width - size.width - Tokens.Space.xxs)
    let y = under ? place.y + away : place.y - away - size.height
    let top = min(max(y, Tokens.Space.xxs), plot.priceHeight - size.height)
    let box = CGRect(origin: CGPoint(x: x, y: top), size: size)
    let shape = Path(roundedRect: box, cornerRadius: Tokens.Radius.small)
    context.fill(shape, with: .color(Palette.surface))
    context.fill(shape, with: .color(tone.fill.opacity(Tokens.Backtest.verdict)))
    context.stroke(shape, with: .color(tone.fill), lineWidth: Tokens.Stroke.thin)
    context.draw(text, at: CGPoint(x: box.midX, y: box.midY))
  }

  // MARK: The framed stretch and the crosshair

  /// "10:59 – 11:14" over "111.56 → 112.73  +1.0%".
  private func note(_ context: inout GraphicsContext) {
    guard let framed = plot.framed, let note = chart.spanNote else { return }
    let since = ClockText.minutes(note.since)
    let times = note.until.map { BacktestText.spanTimes(since, ClockText.minutes($0)) } ?? BacktestText.spanNow(since)
    let change = Percent.signed(fraction: note.fraction, fractionDigits: Percent.moverDigits)
    let room = CGSize(width: plot.width, height: plot.height)
    let first = context.resolve(
      Text(times).font(Tokens.Typography.annotationBold).foregroundStyle(Palette.textPrimary))
    let prices = String(localized: BacktestText.spanPrices(Money.price(note.from), Money.price(note.to)))
    let second = context.resolve(label(prices, Palette.textSecondary))
    let third = context.resolve(Text(verbatim: change).font(Tokens.Typography.annotationBold)
      .foregroundStyle(Palette.result(Money.decimal(note.fraction))))
    let sizes = [first, second, third].map { $0.measure(in: room) }
    let width = max(sizes[0].width, sizes[1].width + Tokens.Space.m + sizes[2].width) + Tokens.Space.s + Tokens.Space.s
    let height = sizes[0].height + sizes[1].height + Tokens.Space.xs + Tokens.Space.xs + Tokens.Space.xxs
    let middle = (framed.range.lowerBound + framed.range.upperBound) / 2
    let left = max(min(middle - width / 2, plot.width - width - Tokens.Space.xs), Tokens.Space.xs)
    let box = CGRect(x: left, y: Tokens.Space.xs, width: width, height: height)
    let shape = Path(roundedRect: box, cornerRadius: Tokens.Backtest.noteRadius)
    context.fill(shape, with: .color(Palette.surface))
    context.stroke(shape, with: .color(Palette.info), lineWidth: Tokens.Stroke.thin)
    let top = box.minY + Tokens.Space.xs, under = top + sizes[0].height + Tokens.Space.xxs
    context.draw(first, at: CGPoint(x: box.minX + Tokens.Space.s, y: top), anchor: .topLeading)
    context.draw(second, at: CGPoint(x: box.minX + Tokens.Space.s, y: under), anchor: .topLeading)
    context.draw(third, at: CGPoint(x: box.maxX - Tokens.Space.s, y: under), anchor: .topTrailing)
  }

  private func crosshair(_ context: inout GraphicsContext, _ inside: inout GraphicsContext) {
    guard let pointed, pointed.x <= plot.width, pointed.y <= plot.height, let candle = plot.candle(at: pointed.x)
    else { return }
    let x = plot.middle(candle), y = min(max(pointed.y, 0), plot.priceHeight)
    let style = StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dashFine)
    for (from, to) in [(CGPoint(x: x, y: 0), CGPoint(x: x, y: plot.height)),
      (CGPoint(x: 0, y: y), CGPoint(x: plot.width, y: y))] {
      inside.stroke(line(from, to), with: .color(Palette.textTertiary), style: style)
    }
    let text = context.resolve(label(Money.price(plot.price(at: y)), Palette.surface))
    let size = text.measure(in: CGSize(width: plot.width, height: plot.height))
    let box = CGRect(x: plot.width + Tokens.Space.xxs, y: y - size.height / 2 - Tokens.Space.xxs,
      width: size.width + Tokens.Space.m, height: size.height + Tokens.Space.xs)
    context.fill(Path(roundedRect: box, cornerRadius: Tokens.Radius.small), with: .color(Palette.textPrimary))
    context.draw(text, at: CGPoint(x: plot.width + Tokens.Space.s, y: y), anchor: .leading)
  }
}

private extension DecimalString {
  /// For drawing; money keeps its `value`.
  var figure: Double { NSDecimalNumber(decimal: value).doubleValue }
}

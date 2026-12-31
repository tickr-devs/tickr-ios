import Charts
import SwiftUI
import TickrDesign
import TickrKit

/// The price pane (candles or a filled line, the bot's lines and the chosen studies, with their
/// values in its top left corner) and the volume and study panes below it, which scroll, zoom and
/// point together. One
/// crosshair runs through every pane, with the pointed time on the time axis and the value under
/// the pointer on the hovered pane's value axis. Times read in New York, like the bot.
struct CandleChart: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let plot: ChartPlot
  let lines: ChartLines
  let marks: [ChartMark]
  let levels: [ChartLevel]
  let decisions: [DecisionMark]
  let live: Bool
  /// The live bid of the symbol (GET /quotes) while the live day is shown: the price tag sits at it
  /// instead of the last closed candle's close, as the price above the chart does. A new bid alone
  /// does not draw the chart again: the tag reads `currentPrice` and asks for it (`drawnPrice`).
  var livePrice: Double?
  /// The same bid as it is now, read by the tag alone, so a new bid moves the tag and not the chart.
  var currentPrice: @MainActor () -> Double? = { nil }
  /// When the forming candle closes, counted down under the last price; nil when no candle forms.
  var closesAt: Date?
  /// How far the bot's clock is ahead of this Mac's (`AppModel.botClockOffset`): `closesAt` is
  /// on the bot's clock.
  var botClockOffset: TimeInterval = 0
  @Binding var viewport: Viewport
  /// The candle under the pointer, shared with the screen's header readout and the explain card.
  let pointer: ChartPointer
  /// The person's drawings on the symbol; handed on to their layer, never read here, so a line under
  /// the finger does not redraw the candles.
  let drawings: DrawingSession
  /// The symbols compared with this one, their lines over the candles and the scale in percent; nil
  /// while none is.
  var comparison: ChartComparison?
  /// Turns a study pane off from its × (its chip under the chart turns off); nil draws no ×.
  var closePane: ((ChartPane) -> Void)?

  /// The pointer state, for the shared axis and crosshair of every pane.
  var pointerModel: ChartPointer { pointer }
  @State private var appeared = false
  /// The stretch of time the price pane really draws across its plot, read from its own chart
  /// (`ShownWindow`); every pane below takes this as its time scale.
  @State var shown = ChartShownWindow()
  /// Keyboard focus, taken while a click holds the crosshair so Esc lets it go.
  @FocusState private var focused: Bool
  /// The theme on screen: the extended-hours band is stronger in dark (mockup v114).
  @Environment(\.colorScheme) private var colorScheme
  /// How many time labels fit across the price pane, `timeLabelSlot` apart. Kept as a count, not
  /// the pane's width: during a window resize the width changed every frame and each change built
  /// the whole chart again, while the count changes only when a label more or fewer fits.
  @State private var labelSlots = 0
  /// Width of the price pane's plot area, in whole points, for placing the session axis's labels
  /// and the bands' captions (mockup v113).
  @State private var plotWidth: CGFloat = 0
  /// Candles on screen when the pinch under way began: it scales them, not the count it last set.
  @State private var pinchStart: Double?
  /// Fingers pinch the chart. The system clears it also when it ends the pinch itself, without
  /// `onEnded`, so the next pinch starts from the window shown.
  @GestureState private var isPinched = false
  /// The price pane's plot height, in points, without the time axis under it: where the tags sit
  /// on its scale (`AxisTags`), so the scale's own labels they would cover give way (`AxisLabels`).
  @State private var priceHeight: CGFloat = 0
  /// The bid the chart was last drawn again for: the scale's labels keep clear of the
  /// price's tag there. Set when the tag has moved too far from it (`tagLeft`); nil before.
  @State private var drawnPrice: Double?
  /// Where the button that opens the chart on the whole screen lies, or lay last.
  @State private var expandFrame: CGRect?
  /// Each band pane's plot height, in points (RSI, stochastic): whether its band labels fit.
  @State private var bandHeights: [ChartPane: CGFloat] = [:]
  /// Height of the volume pane's name with its gap above, in points; zero until it is laid out.
  @State private var volumeNameHeight: CGFloat = 0

  /// Share of a candle's slot its body fills; the rest is the gap between candles.
  static let bodyShare = 0.66
  /// Smallest price range drawn, as a share of the price, so a flat stretch is not a line.
  static let minimumSpan = 0.0005
  /// Width of every pane's value labels, in points: one width keeps the panes' plot areas, and so
  /// their candles and crosshairs, lined up.
  nonisolated static let axisLabelWidth: CGFloat = 56
  /// Gridlines each pane asks for on its value axis.
  static let priceTicks = 6
  /// Share of the price pane's height kept free of axis labels at its bottom (the lowest hung
  /// over the pane below), and within which a high or low beside a plate is left out.
  static let tagClearance = 0.05
  static let paneTicks = 3
  /// Share of a study pane's value range kept free of scale labels at its top and bottom: a
  /// label there hung over the pane above or below ("2.00" on the volume, "-2.00" on the RSI
  /// title).
  static let paneEdgeShare = 0.15
  /// Half the value range of a study pane whose values are all equal, as a share of the value.
  static let flatPaneShare = 0.05
  /// Length of the leader line of the high and low labels on the price axis, in points.
  static let extremeLeader: CGFloat = 6
  /// Symbols of entry and exit marks.
  static let entrySymbol = "arrowtriangle.up.fill"
  static let exitSymbol = "arrowtriangle.down.fill"
  /// Symbols of decision marks: one the strategy acted on, and one that did not trade.
  static let decisionSymbol = "diamond.fill"
  static let skippedSymbol = "diamond"
  /// Candles drawn beyond each side of the window while zoomed, as a share of the window, so a
  /// fast scroll never shows a bare edge before the next redraw. Farther candles are not drawn.
  static let drawnMargin = 1.0
  /// Width a range's time label needs with a gap to the next, in points: labels closer than
  /// this are left out ("Mon 9Tue 10").
  nonisolated static let timeLabelSlot: CGFloat = 64
  /// Least distance between the centres of two tags on a value axis, in points: closer tags are
  /// moved apart so none covers another ("Entry 29.55" over the last price).
  static let tagSpacing: CGFloat = 18
  /// How far the price's tag may follow the bid before the chart is drawn again around it, in
  /// points: half of `tagSpacing`. The scale's labels keep that much more room from it.
  static let tagSlack: CGFloat = 9
  /// Colours of the moving-average lines, in the order of `Studies.movingAveragePeriods`.
  static let movingAverageColors = [Palette.info, Palette.warning, Palette.highlight]

  @Environment(\.fullChart) private var fullChart

  private var series: ChartSeries { plot.series }
  private var candles: [Candle] { plot.candles }
  /// The candles as the chosen type draws them (Heikin Ashi's own, else the candles), which also
  /// set the price scale and the high and low tags.
  private var drawnCandles: [Candle] { lines.kind.drawn(candles) }

  /// The panes below the price pane, top to bottom.
  private var studyPanes: [ChartPane] {
    [
      lines.volume ? .volume : nil, lines.macd ? .macd : nil, lines.rsi ? .rsi : nil,
      lines.stochastic ? .stochastic : nil, lines.obv ? .obv : nil, lines.atr ? .atr : nil,
    ]
    .compactMap { $0 }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      PaneStack(fills: fullChart?.wrappedValue == true) {
        // The legend in its own row above the plot, never over it: the marks' plates are kept
        // inside the plot, so a plate near the top ("ENTER · SKIPPED") can no longer sit on the
        // lines' values.
        VStack(alignment: .leading, spacing: 0) {
          ChartLegend(plot: plot, lines: lines, pointer: pointer, compared: comparedChanges)
            .padding([.horizontal, .top], Tokens.Space.s)
          priceChart
            .overlay(alignment: .bottomTrailing) { expandButton }
            .coordinateSpace(.named(ChartMarkPlates.space))
        }
        ForEach(studyPanes, id: \.self) { pane in
          studyChart(pane)
            .overlay(alignment: .top) {
              Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.hairline)
            }
            .overlay(alignment: .topLeading) { paneName(pane) }
            .overlay(alignment: .topTrailing) { closeButton(pane) }
            .transition(.moving(from: .bottom, reduceMotion: reduceMotion))
        }
      }
      .drawnAnewAfterZoom(viewport.shown(total: plot.slots), pinched: isPinched, eased: true) {
        if drawings.board.isHeld { drawings.board.cancel() }
      }
    }
    .environment(\.timeZone, Format.newYork)
    .opacity(appeared ? 1 : 0)
    .onAppear {
      withAnimation(Tokens.Motion.entrance) { appeared = true }
    }
    .animation(Tokens.Motion.standard, value: lines)
    // The zoom buttons ease the window; a pinch moves it with the fingers, 1:1.
    .animation(pinchStart == nil ? Tokens.Motion.quick : nil, value: viewport.visible)
    // A replay has no scroller to go back to its newest candle with: scrolled there, it follows.
    .onChange(of: newestEnd) { shown, _ in
      if plot.replaySlots != nil { viewport.follow(end: shown, length: visibleLength) }
    }
    .gesture(pinch)
    .onChange(of: isPinched) { _, pinched in if !pinched { pinchStart = nil } }
    // Esc lets a held crosshair go: the chart takes the keyboard while it is held.
    .focusable(pointer.pinned)
    .focusEffectDisabled()
    .focused($focused)
    .onChange(of: pointer.pinned) { _, held in focused = held }
    .onKeyPress(.escape) {
      guard pointer.pinned else { return .ignored }
      pointer.unpin()
      return .handled
    }
  }

  /// Whether the chart shows the button that opens it on the whole screen.
  private var opensWhole: Bool { fullChart?.wrappedValue == false }

  /// Opens the chart on the whole screen: a round button in the price pane's lower corner, clear
  /// of the price scale and of the time axis, which is the price pane's while it has no study.
  @ViewBuilder private var expandButton: some View {
    if let fullChart, opensWhole {
      Button { fullChart.wrappedValue = true } label: {
        Image(systemName: FullChartSymbols.expand)
      }
      .buttonStyle(.icon(compact: true))
      .coversPlates($expandFrame)
      .padding(.trailing, Self.axisLabelWidth + Tokens.Space.s)
      .padding(.bottom, studyPanes.isEmpty ? Tokens.Chart.timeAxisHeight : Tokens.Space.xs)
      .accessibilityLabel(Text(FullChartWords.open))
    }
  }

  // MARK: Price pane

  private var priceChart: some View {
    let scale = priceScale
    return Chart {
      sessionMarks(span: scale, captions: true)
      priceMarks(scale)
      if lines.bollinger {
        line(plot.bollingerUpper, name: Plot.bollingerUpper, color: Palette.accent.opacity(Tokens.Opacity.medium))
        line(plot.bollingerMiddle, name: Plot.bollingerMiddle, color: Palette.accent)
        line(plot.bollingerLower, name: Plot.bollingerLower, color: Palette.accent.opacity(Tokens.Opacity.medium))
      }
      if lines.movingAverages {
        ForEach(Array(plot.movingAverages.enumerated()), id: \.offset) { item in
          line(item.element, name: Plot.movingAverages[item.offset], color: Self.movingAverageColors[item.offset])
        }
      }
      if lines.vwap { line(plot.series.vwap, name: Plot.vwap, color: Palette.seriesVWAP) }
      if lines.fastEMA { line(series.fastEMA, name: Plot.fastEMA, color: Palette.seriesFastEMA) }
      if lines.slowEMA { line(series.slowEMA, name: Plot.slowEMA, color: Palette.seriesSlowEMA) }
      ForEach(compared) { other in
        line(other.prices, name: other.symbol, color: ComparisonLook.line(other.place), width: Tokens.Comparison.line)
      }
      ForEach(levels) { level in
        RuleMark(
          xStart: .value(Plot.time, max(level.since, windowStart)),
          xEnd: .value(Plot.time, lastEnd),
          y: .value(Plot.price, level.price))
          .foregroundStyle(level.color)
          .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dash))
      }
      // One whose price is off the scale is left out, as the last price's line is: drawn under the plot
      // it would run through the time labels (`labelRoom`).
      ForEach(decisions.filter { scale.contains($0.price) }) { mark in
        PointMark(x: .value(Plot.time, mark.time), y: .value(Plot.price, mark.price))
          .symbol {
            Image(systemName: mark.hollow ? Self.skippedSymbol : Self.decisionSymbol)
              .font(Tokens.Typography.annotation)
              .foregroundStyle(mark.color)
          }
      }
      // The trades after the decisions: drawn later, over a decision's diamond on the same bar.
      // The plates of both are drawn over the chart, placed apart (`ChartMarkPlates`).
      ForEach(marks.filter { scale.contains($0.price) }) { mark in
        PointMark(x: .value(Plot.time, mark.time), y: .value(Plot.price, mark.price))
          .symbol {
            Image(systemName: mark.kind == .entry ? Self.entrySymbol : Self.exitSymbol)
              .font(Tokens.Typography.annotation)
              .foregroundStyle(mark.color)
          }
      }
      if let last = candles.last, scale.contains(last.close) {
        RuleMark(y: .value(Plot.price, last.close))
          .foregroundStyle(color(last).opacity(live ? Tokens.Opacity.border : Tokens.Opacity.faint))
          .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.hairline, dash: Tokens.Stroke.dashFine))
      }
    }
    .chartYScale(domain: scale)
    .chartYAxis {
      valueAxis(ticks: Self.priceTicks, hiding: shownTagValues(span: scale), span: scale)
    }
    .chartXAxis { timeAxis(labels: studyPanes.isEmpty) }
    .modifier(SharedAxis(chart: self, pane: .price, showsTime: studyPanes.isEmpty, tags: priceTags,
      plotHeight: { priceHeight = $0 }))
    .onGeometryChange(for: Int.self, of: { Self.slotCount(chartWidth: $0.size.width) }, action: { labelSlots = $0 })
    .onGeometryChange(for: CGFloat.self, of: { max($0.size.width - Self.axisLabelWidth, 0).rounded(.down) },
      action: { plotWidth = $0 })
  }

  /// Where the price tags are drawn on the axis, in prices: placed apart as `AxisTags` draws
  /// them (`AxisLabels.placed`), a high or low beside a plate and a tag off the scale left out.
  private func shownTagValues(span: ClosedRange<Double>) -> [Double] {
    let tags = priceTags
    let range = span.upperBound - span.lowerBound
    guard priceHeight > 0, range > 0 else { return tags.map(\.value) }
    let perPoint = range / Double(priceHeight)
    let spacing = Double(Self.tagSpacing)
    let axis = tags.map { tag in
      let y = (span.upperBound - tag.value) / perPoint
      let tall = tag.closesAt != nil && AxisLabels.countdownFits(under: y, spacing: spacing, height: Double(priceHeight))
      return AxisLabels.Tag(y: y, plain: tag.plain, tall: tall)
    }
    let placed = AxisLabels.placed(axis, spacing: spacing, height: Double(priceHeight))
    // A countdown under the last price hides the scale's label there too.
    let countdowns = zip(axis, placed).compactMap { tag, y in tag.tall ? y.map { $0 + spacing } : nil }
    // The price's tag follows a live bid by itself, up to `tagSlack` either way, its countdown with it.
    let moving = livePrice == nil ? [] : zip(tags, placed).compactMap { tag, y in tag.isPrice ? y : nil } + countdowns
    let room = moving.flatMap { [$0 - Double(Self.tagSlack), $0 + Double(Self.tagSlack)] }
    return (placed.compactMap { $0 } + countdowns + room).map { span.upperBound - $0 * perPoint }
  }

  /// The prices as the chosen chart type draws them (`ChartKind`).
  @ChartContentBuilder private func priceMarks(_ scale: ClosedRange<Double>) -> some ChartContent {
    switch lines.kind {
    case .line: closeLine()
    case .area: lineArea(scale)
    case .baseline: baselineMarks()
    case .candles, .hollowCandles, .heikinAshi:
      let shown = Array(drawnCandles[drawn])
      ForEach(shown) { candle in
        candleMarks(candle, hollowRising: lines.kind == .hollowCandles)
      }
    case .bars, .coloredBars:
      ForEach(candles[drawn]) { candle in
        barMarks(candle, coloured: lines.kind == .coloredBars)
      }
    }
  }

  /// A candle: its wick above and below the body, then the body, filled, or outlined while rising
  /// (`hollowRising`, hollow candles).
  @ChartContentBuilder private func candleMarks(_ candle: Candle, hollowRising: Bool) -> some ChartContent {
    let top = max(candle.open, candle.close)
    let bottom = min(candle.open, candle.close)
    stem(at: candle.middle, from: top, to: candle.high, width: Tokens.Stroke.thin)
      .foregroundStyle(color(candle))
    stem(at: candle.middle, from: candle.low, to: bottom, width: Tokens.Stroke.thin)
      .foregroundStyle(color(candle))
    if hollowRising && candle.isUp {
      // The outline: both sides, then the top and the bottom.
      stem(at: bodyStart(candle), from: bottom, to: top, width: Tokens.Stroke.thin)
        .foregroundStyle(color(candle))
      stem(at: bodyEnd(candle), from: bottom, to: top, width: Tokens.Stroke.thin)
        .foregroundStyle(color(candle))
      tick(from: bodyStart(candle), to: bodyEnd(candle), at: top, height: Tokens.Stroke.thin)
        .foregroundStyle(color(candle))
      tick(from: bodyStart(candle), to: bodyEnd(candle), at: bottom, height: Tokens.Stroke.thin)
        .foregroundStyle(color(candle))
    } else if top == bottom {
      // A flat candle: its body as one tick, which a zero-height rectangle would not show.
      tick(from: bodyStart(candle), to: bodyEnd(candle), at: top, height: Tokens.Stroke.regular)
        .foregroundStyle(color(candle))
    } else {
      RectangleMark(
        xStart: .value(Plot.time, bodyStart(candle)),
        xEnd: .value(Plot.time, bodyEnd(candle)),
        yStart: .value(Plot.price, bottom),
        yEnd: .value(Plot.price, top))
        .foregroundStyle(candle.isUp ? Palette.candleUpBody : Palette.candleDown)
    }
  }

  /// An OHLC bar: a stem from low to high, the open as a tick to the left, the close to the
  /// right; in the text colour, or rising and falling colours (`coloured`).
  @ChartContentBuilder private func barMarks(_ candle: Candle, coloured: Bool) -> some ChartContent {
    let tint = coloured ? color(candle) : Palette.textPrimary
    stem(at: candle.middle, from: candle.low, to: candle.high, width: Tokens.Stroke.regular)
      .foregroundStyle(tint)
    tick(from: bodyStart(candle), to: candle.middle, at: candle.open, height: Tokens.Stroke.regular)
      .foregroundStyle(tint)
    tick(from: candle.middle, to: bodyEnd(candle), at: candle.close, height: Tokens.Stroke.regular)
      .foregroundStyle(tint)
  }

  /// A vertical stroke between two prices, a rectangle of a set width in points so it keeps
  /// that width at every zoom.
  private func stem(at time: Date, from low: Double, to high: Double, width: CGFloat) -> RectangleMark {
    RectangleMark(
      x: .value(Plot.time, time),
      yStart: .value(Plot.price, low),
      yEnd: .value(Plot.price, high),
      width: .fixed(width))
  }

  /// A horizontal stroke of a fixed height in points between two times, at a price.
  private func tick(from start: Date, to end: Date, at price: Double, height: CGFloat) -> RectangleMark {
    RectangleMark(
      xStart: .value(Plot.time, start),
      xEnd: .value(Plot.time, end),
      y: .value(Plot.price, price),
      height: .fixed(height))
  }

  /// The closes as a bare line, coloured by whether the stretch on screen ended above where it
  /// began.
  @ChartContentBuilder private func closeLine() -> some ChartContent {
    let tint = visibleTrendUp ? Palette.candleUp : Palette.candleDown
    ForEach(candles[drawn]) { candle in
      LineMark(
        x: .value(Plot.time, candle.middle),
        y: .value(Plot.price, candle.close),
        series: .value(Plot.series, Plot.close))
        .foregroundStyle(tint)
        .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.regular))
    }
  }

  /// The baseline type's level: the close of the first candle on screen.
  private var baselineLevel: Double {
    visibleIndices.first.map { candles[$0].close } ?? candles.first?.close ?? 0
  }

  /// The closes around the first close on screen (the design's baseline): the fill rising above
  /// its level and falling below it, the level dashed, and one line whose colour turns there.
  @ChartContentBuilder private func baselineMarks() -> some ChartContent {
    let level = baselineLevel
    let shown = candles[drawn]
    // The closes with a point added where the line crosses the level, so each fill ends there.
    let points = BaselineTint.crossings(shown.map { (time: $0.middle, price: $0.close) }, level: level)
    let tint = BaselineTint.gradient(closes: shown.map(\.close), level: level)
    ForEach(points) { point in
      AreaMark(
        x: .value(Plot.time, point.time),
        yStart: .value(Plot.price, level),
        yEnd: .value(Plot.price, max(point.price, level)),
        series: .value(Plot.series, Plot.above))
        .foregroundStyle(Palette.candleUp.opacity(Tokens.Opacity.wash))
      AreaMark(
        x: .value(Plot.time, point.time),
        yStart: .value(Plot.price, level),
        yEnd: .value(Plot.price, min(point.price, level)),
        series: .value(Plot.series, Plot.below))
        .foregroundStyle(Palette.candleDown.opacity(Tokens.Opacity.wash))
    }
    // The level as a dash under each candle's body, over the fills: fixed-height rectangles,
    // drawn as the candles' own strokes are.
    ForEach(shown) { candle in
      tick(from: bodyStart(candle), to: bodyEnd(candle), at: level, height: Tokens.Stroke.thin)
        .foregroundStyle(Palette.textTertiary)
    }
    ForEach(points) { point in
      LineMark(
        x: .value(Plot.time, point.time),
        y: .value(Plot.price, point.price),
        series: .value(Plot.series, Plot.close))
        .foregroundStyle(tint)
        .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.regular))
    }
  }

  /// The close as a line with a fill fading down to the bottom of the pane, coloured by whether
  /// the visible stretch ended above where it began.
  @ChartContentBuilder private func lineArea(_ scale: ClosedRange<Double>) -> some ChartContent {
    let tint = visibleTrendUp ? Palette.candleUp : Palette.candleDown
    ForEach(candles[drawn]) { candle in
      AreaMark(
        x: .value(Plot.time, candle.middle),
        yStart: .value(Plot.price, scale.lowerBound),
        yEnd: .value(Plot.price, candle.close))
        .foregroundStyle(
          LinearGradient(
            colors: [tint.opacity(Tokens.Opacity.faint), tint.opacity(Tokens.Opacity.wash)],
            startPoint: .top, endPoint: .bottom))
      LineMark(
        x: .value(Plot.time, candle.middle),
        y: .value(Plot.price, candle.close),
        series: .value(Plot.series, Plot.close))
        .foregroundStyle(tint)
        .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.regular))
    }
  }

  /// Draws the chart again with the price's tag at `price`.
  fileprivate func redraw(at price: Double) { drawnPrice = price }

  /// Whether the price's tag at `now` stands too far from `drawn`, where the chart was last drawn
  /// around it, on a pane `height` points tall that shows `scale`: past `tagSlack` it would reach the
  /// scale's labels. Or whether it came onto the scale or left it: off the scale no label gives way to it.
  static func tagLeft(_ drawn: Double, now: Double, scale: ClosedRange<Double>, height: CGFloat) -> Bool {
    let span = scale.upperBound - scale.lowerBound
    guard span > 0 else { return false }
    if scale.contains(drawn) != scale.contains(now) { return true }
    return abs(now - drawn) / span * Double(height) > Double(tagSlack)
  }

  /// The last close, tagged on the price axis in the colour of its candle, the position's
  /// levels, and the highest high and lowest low on screen ("H 13.32", plain, as in the design).
  private var priceTags: [AxisTag] {
    let scaleText = self.scaleText
    var tags = levels.map { AxisTag(value: $0.price, text: scaleText($0.price), color: $0.color) }
    if let last = candles.last {
      let price = livePrice.map { drawnPrice ?? $0 } ?? last.close
      tags.append(AxisTag(value: price, text: scaleText(price), color: color(last), isPrice: true, closesAt: closesAt))
    }
    // A high or low next to a plate (the last price at the day's high) would sit under it.
    let span = priceScale
    let clearance = (span.upperBound - span.lowerBound) * Self.tagClearance
    guard lines.extremes else { return tags }
    let extremes = Self.extremeTags(drawnCandles, in: visibleIndices, text: scaleText).filter { extreme in
      !tags.contains { abs($0.value - extreme.value) < clearance }
    }
    return tags + extremes
  }

  /// The compared symbols' lines over the stretch on screen.
  private var compared: [ChartComparison.Line] { comparison?.lines(visibleIndices) ?? [] }

  /// The scale in percent while symbols are compared; nil otherwise.
  private var percentScale: PercentScale? {
    guard comparison != nil else { return nil }
    return PercentScale(comparison, shown: visibleIndices, prices: priceScale)
  }

  /// How the scale writes a price: itself, or its change while symbols are compared. Read once for all
  /// its labels: it measures the candles on screen.
  var scaleText: @Sendable (Double) -> String {
    guard let scale = percentScale else { return { Money.price($0) } }
    return { scale.text($0) }
  }

  /// The compared symbols and their changes at the pointed (or newest) candle, for the legend.
  func comparedChanges(_ index: Int) -> [ComparedChange] {
    guard let scale = percentScale else { return [] }
    let shown = visibleIndices
    return compared.map { line in
      let onScreen = line.prices[shown.clamped(to: line.prices.indices)]
      return ComparedChange(symbol: line.symbol, place: line.place,
        text: (line.prices.value(at: index) ?? nil).map(scale.text) ?? Format.missing,
        shapes: FigureShapes.of(onScreen.lazy.compactMap { $0.flatMap(scale.change) }, scale.percent))
    }
  }

  /// "H 13.32" at the highest high and "L 11.78" at the lowest low of the candles in `range`, as
  /// plain tags on the price axis (out of the way of the legend in the plot's top left corner), written as
  /// the scale writes a price (`text`).
  static func extremeTags(
    _ candles: [Candle], in range: Range<Int>, text: (Double) -> String = { Money.price($0) }
  ) -> [AxisTag] {
    guard let found = candles.extremes(in: range) else { return [] }
    let high = candles[found.high].high
    let low = candles[found.low].low
    let tags = [
      AxisTag(value: high, text: String(localized: L10n.Chart.highTag(text(high))), color: Palette.textTertiary,
        plain: true),
      AxisTag(value: low, text: String(localized: L10n.Chart.lowTag(text(low))), color: Palette.textTertiary,
        plain: true),
    ]
    // A flat stretch has one price: one tag.
    return high == low ? [tags[0]] : tags
  }

  // MARK: Study panes

  @ViewBuilder private func studyChart(_ pane: ChartPane) -> some View {
    let bottom = pane == studyPanes.last
    switch pane {
    case .volume:
      let span = volumeSpan
      Chart {
        sessionMarks(span: span, captions: false)
        ForEach(candles[drawn]) { candle in
          RectangleMark(
            xStart: .value(Plot.time, bodyStart(candle)),
            xEnd: .value(Plot.time, bodyEnd(candle)),
            yStart: .value(Plot.volume, 0),
            yEnd: .value(Plot.volume, candle.volume))
            // Extended hours' volume lighter than the regular session's (mockup v113).
            .foregroundStyle(color(candle).opacity(
              Tokens.Opacity.faint * (candle.extended ? Tokens.Chart.extendedVolumeShare : 1)))
        }
        line(plot.volumeAverage, name: Plot.volumeAverage, color: Palette.warning)
      }
      .chartYScale(domain: span)
      .chartYAxis { volumeAxis(span: span) }
      .chartXAxis { timeAxis(labels: bottom) }
      .modifier(SharedAxis(chart: self, pane: pane, showsTime: bottom, tags: []))
    case .macd:
      Chart {
        ForEach(drawn, id: \.self) { index in
          if let value = plot.macdHistogram.value(at: index) ?? nil {
            BarMark(
              xStart: .value(Plot.time, bodyStart(candles[index])),
              xEnd: .value(Plot.time, bodyEnd(candles[index])),
              y: .value(Plot.price, value))
              .foregroundStyle(Tone.result(Money.decimal(value)).fill.opacity(Tokens.Opacity.medium))
          }
        }
        line(plot.macd, name: Plot.macd, color: Palette.info)
        line(plot.macdSignal, name: Plot.macdSignal, color: Palette.warning)
      }
      .chartYScale(domain: paneSpan([plot.macd, plot.macdSignal, plot.macdHistogram]))
      .chartYAxis { valueAxis(ticks: Self.paneTicks, span: paneSpan([plot.macd, plot.macdSignal, plot.macdHistogram])) }
      .chartXAxis { timeAxis(labels: bottom) }
      .modifier(SharedAxis(chart: self, pane: pane, showsTime: bottom, tags: []))
      .overlay { waiting(plot.macd) }
    case .rsi:
      Chart {
        bands(high: Studies.rsiHigh, low: Studies.rsiLow)
        line(plot.rsi, name: Plot.rsi, color: Palette.info)
      }
      .chartYScale(domain: 0...Studies.oscillatorScale)
      .chartYAxis { bandAxis(pane, values: [Studies.rsiLow, Studies.rsiHigh], tags: lastTag(plot.rsi, color: Palette.info)) }
      .chartXAxis { timeAxis(labels: bottom) }
      .modifier(SharedAxis(chart: self, pane: pane, showsTime: bottom, tags: lastTag(plot.rsi, color: Palette.info),
        plotHeight: { bandHeights[pane] = $0 }))
      .overlay { waiting(plot.rsi) }
    case .stochastic:
      Chart {
        bands(high: Studies.stochasticHigh, low: Studies.stochasticLow)
        line(plot.stochasticK, name: Plot.stochasticK, color: Palette.info)
        line(plot.stochasticD, name: Plot.stochasticD, color: Palette.warning)
      }
      .chartYScale(domain: 0...Studies.oscillatorScale)
      .chartYAxis { bandAxis(pane, values: [Studies.stochasticLow, Studies.stochasticHigh], tags: []) }
      .chartXAxis { timeAxis(labels: bottom) }
      .modifier(SharedAxis(chart: self, pane: pane, showsTime: bottom, tags: [], plotHeight: { bandHeights[pane] = $0 }))
      .overlay { waiting(plot.stochasticK) }
    case .obv:
      let span = paneSpan([plot.obv])
      Chart {
        line(plot.obv, name: Plot.obv, color: Palette.lime)
      }
      .chartYScale(domain: span)
      .chartYAxis { volumeAxis(span: span, signed: true) }
      .chartXAxis { timeAxis(labels: bottom) }
      .modifier(SharedAxis(chart: self, pane: pane, showsTime: bottom, tags: []))
      .overlay { waiting(plot.obv) }
    case .atr:
      Chart {
        line(plot.atr, name: Plot.atr, color: Palette.seriesATR)
      }
      .chartYScale(domain: paneSpan([plot.atr]))
      .chartYAxis { valueAxis(ticks: Self.paneTicks, span: paneSpan([plot.atr])) }
      .chartXAxis { timeAxis(labels: bottom) }
      .modifier(SharedAxis(chart: self, pane: pane, showsTime: bottom, tags: []))
      .overlay {
        if !plot.atr.contains(where: { $0 != nil }) {
          Text(L10n.Chart.atrWaiting(Indicators.atrPeriod))
            .font(Tokens.Typography.caption)
            .foregroundStyle(Palette.textQuaternary)
        }
      }
    case .price:
      EmptyView()
    }
  }

  /// A note over a study pane whose line has no value yet: too few candles for its period (a
  /// month of daily candles under MACD's 26, say), instead of an empty pane.
  @ViewBuilder private func waiting(_ values: [Double?]) -> some View {
    if !values.contains(where: { $0 != nil }) {
      Text(L10n.Chart.studyWaiting)
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textQuaternary)
        .allowsHitTesting(false)
    }
  }

  /// The price pane's plates, placed apart over the chart: an exit's first, then an entry's,
  /// then the decisions' while few are on screen. A fill's plate goes under its mark, the others
  /// above; all keep clear of the position's line labels, and of the candles and marks where they
  /// can.
  func markPlates(_ proxy: ChartProxy) -> ChartMarkPlates {
    let exits = marks.filter { $0.kind != .entry }
    let entries = marks.filter { $0.kind == .entry }
    let trades = (exits + entries).map { mark in
      ChartMarkPlates.Plate(time: mark.time, price: mark.price, label: mark.label, color: mark.color,
        textColor: mark.textColor, side: mark.kind == .entry ? .below : .above)
    }
    let labelled = labelsDecisions ? decisions : []
    let verdicts = labelled.map { mark in
      ChartMarkPlates.Plate(time: mark.time, price: mark.price, label: mark.label, color: mark.color,
        textColor: mark.color, side: .above)
    }
    // Only what the chart draws is in the plates' way: a line's closes, never the candles behind them.
    let line = lines.kind.drawsLine ? ChartMarkPlates.pieces(of: candles[drawn].map { ($0.middle, $0.close) }) : []
    let columns = lines.kind.drawsLine ? [] : drawnCandles[drawn].map { candle in
      ChartMarkPlates.Column(start: bodyStart(candle), end: bodyEnd(candle), low: candle.low, high: candle.high)
    }
    let glyphs = marks.map { ChartMarkPlates.Glyph(time: $0.time, price: $0.price) }
      + decisions.map { ChartMarkPlates.Glyph(time: $0.time, price: $0.price) }
    // Where the line begins on screen (the entry, or the left edge), on a plate so candles under
    // it never hide it; at the right end it ran into the price tags on the scale.
    let positions = levels.map { level in
      ChartMarkPlates.Level(price: level.price, label: level.label, color: level.color,
        textColor: level.textColor, since: max(level.since, windowStart))
    }
    return ChartMarkPlates(plates: trades + verdicts, columns: columns, line: line, glyphs: glyphs, levels: positions,
      proxy: proxy, cover: opensWhole ? expandFrame : nil, window: visibleLength)
  }

  /// The drawings over the part of the plot on screen; nil without candles or room.
  /// `tags` are the chart's own on the scale, which the levels' keep clear of.
  fileprivate func drawingLayer(_ proxy: ChartProxy, tags: [AxisTag]) -> some View {
    GeometryReader { geometry in
      if let plot = proxy.plotFrame.map({ geometry[$0] }) {
        if let frame = proxy.shownPlot(in: geometry, window: visibleLength),
          let plane = plane(proxy, across: plot.minX - frame.minX, size: frame.size) {
          DrawingTags(tags: tags, proxy: proxy, height: plot.height, currentPrice: currentPrice) { places in
            DrawingLayer(session: drawings, plane: plane, scaleWidth: Self.axisLabelWidth + Tokens.Space.s,
              tags: places, tagHeight: Double(Self.tagSpacing), scaleText: scaleText) { price, color in
              TagPlate(text: price, color: color).fixedSize()
            }
          }
            .offset(x: frame.minX, y: frame.minY)
        }
      }
    }
  }

  /// Where the candles stand in the visible part of the plot, which begins `across` points before it.
  private func plane(_ proxy: ChartProxy, across: CGFloat, size: CGSize) -> ChartPlane? {
    let index = visibleIndices.lowerBound
    guard candles.indices.contains(index), plot.real.count == candles.count,
      let start = proxy.position(forX: candles[index].start), let end = proxy.position(forX: candles[index].end)
    else { return nil }
    let step = Double(end - start)
    return ChartPlane(candles: plot.real, origin: Double(across + (start + end) / 2) - Double(index) * step, step: step,
      prices: priceScale, size: size)
  }

  /// Whether the decisions on screen are few enough to label.
  private var labelsDecisions: Bool {
    let shown = windowStart...windowStart.addingTimeInterval(visibleLength)
    return decisions.filter { shown.contains($0.time) }.count <= Tokens.Chart.markLabelLimit
  }

  /// The pane's name in its top left corner; the volume pane adds the newest candle's volume,
  /// the span of its average and the relative volume, the ATR pane its newest value.
  private func paneName(_ pane: ChartPane) -> some View {
    HStack(spacing: Tokens.Space.xs) {
      switch pane {
      case .volume: volumeName
      case .macd: Text(L10n.Chart.macd)
      case .rsi: Text(L10n.Chart.rsi(Studies.rsiPeriod))
      case .stochastic: Text(L10n.Chart.stochastic)
      case .obv: Text(L10n.Chart.obv)
      case .atr:
        if let value = plot.atr.last(where: { $0 != nil }) ?? nil {
          Text.joined(Text(L10n.Chart.atr(Indicators.atrPeriod)), Text(verbatim: Format.itemSeparator),
            Text(verbatim: Money.value(value)).foregroundStyle(Palette.seriesATRText))
        } else {
          Text(L10n.Chart.atr(Indicators.atrPeriod))
        }
      case .price: EmptyView()
      }
    }
    .font(Tokens.Typography.annotation)
    .foregroundStyle(Palette.textQuaternary)
    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
      if pane == .volume { volumeNameHeight = height + Tokens.Space.xs }
    }
    .padding(Tokens.Space.xs)
    // Clear of the × at the top right: a long name (the volume's, at large text sizes on an
    // iPad) wraps before it reaches the button.
    .padding(.trailing, closePane == nil ? 0 : Self.axisLabelWidth + Tokens.Space.s + Tokens.Size.iconButtonCompact)
    .allowsHitTesting(false)
  }

  /// The pane's ×, left of its scale: the pane goes, its chip under the chart turns off.
  @ViewBuilder private func closeButton(_ pane: ChartPane) -> some View {
    if let closePane {
      Button {
        closePane(pane)
      } label: {
        Image(systemName: Self.closeSymbol)
          .font(Tokens.Typography.annotationBold)
          .foregroundStyle(Palette.textTertiary)
          .frame(width: Tokens.Size.iconButtonCompact, height: Tokens.Size.iconButtonCompact)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .padding(.trailing, Self.axisLabelWidth + Tokens.Space.s)
      .tip(Text(L10n.Chart.closePane(String(localized: Self.paneTitle(pane)))))
      .accessibilityLabel(Text(L10n.Chart.closePane(String(localized: Self.paneTitle(pane)))))
    }
  }

  /// The ×'s symbol.
  static let closeSymbol = "xmark"

  /// A study pane's name, as its chip under the chart reads.
  static func paneTitle(_ pane: ChartPane) -> LocalizedStringResource {
    switch pane {
    case .volume: L10n.Chart.volume
    case .macd: L10n.Chart.macd
    case .rsi: L10n.Chart.rsiChip
    case .stochastic: L10n.Chart.stochastic
    case .obv: L10n.Chart.obv
    case .atr: L10n.Chart.atrChip
    case .price: L10n.Chart.axisPrice
    }
  }

  /// "Volume 23.4K · rel. volume 2.6×" for the newest candle (against the average of the last
  /// `ChartPlot.volumeAveragePeriod`); the volume alone until the average has its first value.
  @ViewBuilder private var volumeName: some View {
    if let last = candles.indices.last {
      let volume = Self.volumeText(candles[last].volume)
      if let average = plot.volumeAverage.value(at: last) ?? nil, average > 0 {
        Text(L10n.Chart.volumePane(volume, Money.number(candles[last].volume / average, fractionDigits: Self.ratioDigits)))
      } else {
        Text(L10n.Chart.volumePaneShort(volume))
      }
    }
  }

  /// Dashed lines at an oscillator's overbought and oversold levels.
  @ChartContentBuilder private func bands(high: Double, low: Double) -> some ChartContent {
    ForEach([high, low], id: \.self) { level in
      RuleMark(y: .value(Plot.price, level))
        .foregroundStyle(Palette.warning.opacity(Tokens.Opacity.border))
        .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dashFine))
    }
  }

  /// The newest defined value of a line, tagged on its pane's value axis.
  private func lastTag(_ values: [Double?], color: Color) -> [AxisTag] {
    guard let value = values.last(where: { $0 != nil }) ?? nil else { return [] }
    return [AxisTag(value: value, text: Money.value(value), color: color)]
  }

  /// A pane's value scale on the right, its labels all `axisLabelWidth` wide: scales of different
  /// widths (prices, MACD, RSI) gave each pane a plot area of its own width, so the same minute,
  /// and the crosshair on it, sat at a different x in each pane.
  /// Labels within `paneEdgeShare` of the top or bottom of `span` are left out (the gridline stays).
  private func valueAxis(ticks: Int, span: ClosedRange<Double>) -> some AxisContent {
    let clearance = (span.upperBound - span.lowerBound) * Self.paneEdgeShare
    let shown = (span.lowerBound + clearance)...(span.upperBound - clearance)
    return AxisMarks(position: .trailing, values: .automatic(desiredCount: ticks)) { value in
      AxisGridLine()
      AxisTick()
      AxisValueLabel {
        if let number = value.as(Double.self), shown.contains(number) {
          Text(verbatim: Money.value(number))
            .frame(width: Self.axisLabelWidth, alignment: .leading)
        } else {
          Color.clear.frame(width: Self.axisLabelWidth)
        }
      }
    }
  }

  /// A study's value range over the candles on screen (`paneSpan(values:)`).
  private func paneSpan(_ lines: [[Double?]]) -> ClosedRange<Double> {
    Self.paneSpan(values: visibleIndices.flatMap { index in lines.compactMap { $0.value(at: index) ?? nil } })
  }

  /// A study's value range, padded like the prices. One value or equal values (the first ATR of a
  /// day, a flat OBV) get a range around them, so the scale reads near the value; an empty study
  /// one unit either side of zero.
  static func paneSpan(values: [Double]) -> ClosedRange<Double> {
    guard let low = values.min(), let high = values.max() else { return -1...1 }
    guard high > low else {
      let pad = low == 0 ? 1 : abs(low) * flatPaneShare
      return (low - pad)...(low + pad)
    }
    let pad = (high - low) * Tokens.Chart.pricePadding
    return (low - pad)...(high + pad)
  }

  /// The price scale, its labels left out where a tag shown at `tagged` (last price, entry,
  /// stop, high, low) would overlap them (`AxisLabels`, mockup v103: "11.80" never under
  /// "L 11.78"), and at the very bottom (within `tagClearance`), where the lowest one hung over
  /// the pane below.
  private func valueAxis(ticks: Int, hiding tagged: [Double], span: ClosedRange<Double>) -> some AxisContent {
    let range = span.upperBound - span.lowerBound
    let lowest = span.lowerBound + range * Self.tagClearance
    let clearance = AxisLabels.clearance(labelHeight: Double(Tokens.Chart.axisLabelHeight),
      tagHeight: Double(Tokens.Chart.levelTagHeight), span: range, height: Double(priceHeight))
    let scaleText = self.scaleText
    return AxisMarks(position: .trailing, values: .automatic(desiredCount: ticks)) { value in
      AxisGridLine()
      AxisTick()
      AxisValueLabel {
        if let price = value.as(Double.self), price >= lowest,
          AxisLabels.shows(price, tags: tagged, clearance: clearance) {
          ScalePrice(price, session: drawings, clearance: clearance) {
            Text(verbatim: scaleText(price))
              .frame(width: Self.axisLabelWidth, alignment: .leading)
          }
        } else {
          Color.clear.frame(width: Self.axisLabelWidth)
        }
      }
    }
  }

  /// The volume scale: compact figures ("40K"), its top and bottom labels left out as on the
  /// study panes. `signed`: a running sum that can fall below zero (OBV), read with the minus.
  private func volumeAxis(span: ClosedRange<Double>, signed: Bool = false) -> some AxisContent {
    let clearance = (span.upperBound - span.lowerBound) * Self.paneEdgeShare
    let shown = (span.lowerBound + clearance)...(span.upperBound - clearance)
    return AxisMarks(position: .trailing, values: .automatic(desiredCount: Self.paneTicks)) { value in
      AxisGridLine()
      AxisTick()
      AxisValueLabel {
        if let number = value.as(Double.self), shown.contains(number) {
          Text(verbatim: signed ? Volume.signedCompact(number) : Self.volumeText(number))
            .frame(width: Self.axisLabelWidth, alignment: .leading)
        } else {
          Color.clear.frame(width: Self.axisLabelWidth)
        }
      }
    }
  }

  /// A value scale with gridlines at exactly `values` (an oscillator's band levels).
  /// An oscillator's band levels ("70", "30") on its 0–100 scale. A low pane put "70.00" over
  /// "30.00" and the current value's plate over both: the labels show only when the pane is tall
  /// enough to hold them apart, and one under the plate gives way. The gridlines always stay.
  private func bandAxis(_ pane: ChartPane, values: [Double], tags: [AxisTag]) -> some AxisContent {
    let height = Double(bandHeights[pane] ?? 0)
    let label = Double(Tokens.Chart.axisLabelHeight)
    let span = Studies.oscillatorScale
    let gaps = zip(values, values.dropFirst()).map { abs($1 - $0) / span * height }
    let fits = height > 0 && gaps.allSatisfy { $0 >= label }
    let clearance = AxisLabels.clearance(labelHeight: label, tagHeight: Double(Tokens.Chart.levelTagHeight),
      span: span, height: height)
    return AxisMarks(position: .trailing, values: values) { value in
      AxisGridLine()
      AxisTick()
      AxisValueLabel {
        if fits, let level = value.as(Double.self),
          AxisLabels.shows(level, tags: tags.map(\.value), clearance: clearance) {
          Text(verbatim: Money.plain(Decimal(level), fractionDigits: .zero))
            .frame(width: Self.axisLabelWidth, alignment: .leading)
        } else {
          Color.clear.frame(width: Self.axisLabelWidth)
        }
      }
    }
  }

  /// The time gridlines every pane draws, through the middle of the candles they name, so they
  /// line up with the candles and the crosshair in every pane; `labels` only under the bottom
  /// pane. On one day, round 24-hour market times ("14:30", never "14:31") whatever the Mac's
  /// clock setting; over a longer range, where each session, week, month or quarter begins (the
  /// candles sit back to back there, so clock times would not read).
  @AxisContentBuilder private func timeAxis(labels: Bool) -> some AxisContent {
    if plot.sessions != nil {
      sessionTimeAxis(labels: labels)
    } else {
      rangeTimeAxis(labels: labels)
    }
  }

  /// A month or longer: gridlines and labels through the middle of the candles that open a week,
  /// month or quarter.
  @AxisContentBuilder private func rangeTimeAxis(labels: Bool) -> some AxisContent {
    let marks = rangeMarks
    let shown = paneDomain
    let byMiddle = Dictionary(marks.compactMap { mark in plot.index(at: mark.time).map { (candles[$0].middle, mark) } },
      uniquingKeysWith: { first, _ in first })
    if labels {
      AxisMarks(values: Array(byMiddle.keys)) { value in
        AxisGridLine()
        AxisTick()
        // By time, never by position; near either end of the window a label hangs inward.
        let mark = value.as(Date.self).flatMap { byMiddle[$0] }
        AxisValueLabel(anchor: Self.unitPoint(mark.map { ChartAxis.anchor(of: $0.time, shown: shown) } ?? .centre)) {
          Text(verbatim: mark?.text ?? Format.missing)
            .fixedSize()
        }
      }
    } else {
      AxisMarks(values: Array(byMiddle.keys)) { _ in
        AxisGridLine()
      }
    }
  }

  /// Day and 5D (mockup v113): the session labels at the boundaries ("Pre 04:00", "09:30",
  /// "16:00", "After 20:00"; a day's name over five days) and round clock times between them,
  /// none closer than `Tokens.Chart.axisLabelGap`; gridlines at the round times only (the
  /// boundaries are their own dashed lines).
  @AxisContentBuilder private func sessionTimeAxis(labels: Bool) -> some AxisContent {
    let marks = sessionMarks
    let byTime = Dictionary(marks.map { ($0.time, $0) }, uniquingKeysWith: { first, _ in first })
    AxisMarks(values: marks.map(\.time)) { value in
      let mark = value.as(Date.self).flatMap { byTime[$0] }
      if mark?.strong == false {
        AxisGridLine()
      }
      if labels {
        AxisTick()
        // Moved by its offset to where `AxisLabelPlacer` put it (centred on a boundary).
        AxisValueLabel(
          centered: false, anchor: mark?.anchor == .trailing ? .topTrailing : .topLeading,
          collisionResolution: .disabled, horizontalSpacing: 0
        ) {
          Text(verbatim: mark?.text ?? Format.missing)
            .font(Tokens.Chart.sessionAxisLabel)
            .foregroundStyle(mark?.strong == true ? Palette.textTertiary : Palette.textQuaternary)
            .fixedSize()
            .offset(x: mark?.offset ?? 0)
        }
      }
    }
  }

  /// The session axis's labels on screen, placed in order (sessions, the end, round times) so
  /// none overlaps another; a session label too wide for its room takes its short form.
  private var sessionMarks: [ChartAxisMark] {
    let shown = paneDomain
    let length = shown.upperBound.timeIntervalSince(shown.lowerBound)
    guard let sessions = plot.sessions, plotWidth > 0, length > 0 else { return [] }
    let perSecond = Double(plotWidth) / length
    let step = SessionAxis.hourStep(
      timeframe: series.timeframe, pointsPerSlot: series.timeframe.seconds * perSecond,
      least: Double(Tokens.Chart.hourLabelSpacing))
    let labels = sessions.labels(
      range: plot.range, candles: plot.real, extendedClose: plot.extendedClose, hourStep: step)
    let font = PlatformFont.monospacedSystemFont(ofSize: Tokens.Chart.sessionAxisLabelSize, weight: .regular)
    let texts = labels.map { SessionAxisText.texts($0.kind, dayName: Format.chartSessionDay) }
    let items = zip(labels, texts).map { label, forms in
      AxisLabelPlacer.Item(
        x: plot.slotTime(label.slot).timeIntervalSince(shown.lowerBound) * perSecond,
        widths: forms.map { Double(TextMeasure.width($0, font: font)) }, anchor: label.anchor,
        required: SessionAxisText.isSession(label.kind))
    }
    return AxisLabelPlacer.place(
      items, width: Double(plotWidth), gap: Double(Tokens.Chart.axisLabelGap), inset: Double(Tokens.Chart.axisLabelInset)
    ).map { placed in
      let label = labels[placed.item]
      // Charts hangs a trailing label's right edge from its tick and every other label's left
      // edge (whatever its anchor): the offset moves it to where the placer put it.
      let item = items[placed.item]
      let edge = label.anchor == .trailing ? placed.left + item.widths[placed.text] : placed.left
      return ChartAxisMark(
        time: plot.slotTime(label.slot), text: texts[placed.item][placed.text], anchor: label.anchor,
        strong: SessionAxisText.isSession(label.kind), offset: CGFloat(edge - item.x))
    }
  }

  /// The extended-hours bands behind the candles (pre-market and after-hours, a `textPrimary`
  /// tint) with their "PRE" / "AFTER" captions where the band is wide enough, and the dashed
  /// boundaries between the parts of the day (mockup v113). `span`: the pane's value range.
  @ChartContentBuilder private func sessionMarks(span: ClosedRange<Double>, captions: Bool) -> some ChartContent {
    ForEach(sessionBands) { band in
      RectangleMark(
        xStart: .value(Plot.time, band.start), xEnd: .value(Plot.time, band.end),
        yStart: .value(Plot.price, span.lowerBound), yEnd: .value(Plot.price, span.upperBound))
        .foregroundStyle(Palette.textPrimary.opacity(Tokens.Chart.extendedBandOpacity(colorScheme)))
        .annotation(position: .overlay, alignment: .topLeading) {
          if captions, let caption = band.caption, fits(caption, from: band.start, to: band.end) {
            Text(caption)
              .font(Tokens.Chart.bandCaption)
              .tracking(Tokens.Chart.bandCaptionSize * Tokens.Chart.bandCaptionTracking)
              .foregroundStyle(Palette.textQuaternary)
              .padding(Tokens.Chart.bandCaptionInset)
              .fixedSize()
          }
        }
    }
    ForEach(sessionBoundaries, id: \.self) { time in
      RuleMark(x: .value(Plot.time, time))
        .foregroundStyle(Palette.textQuaternary.opacity(Tokens.Chart.sessionBoundaryOpacity))
        .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dashFine))
    }
  }

  /// The bands of the extended hours, at drawn times.
  private var sessionBands: [SessionBand] {
    (plot.sessions?.bands ?? []).map { band in
      SessionBand(
        start: plot.slotTime(band.segment.first), end: plot.slotTime(band.end),
        caption: SessionAxisText.caption(band.segment.session).map { String(localized: $0) })
    }
  }

  /// Where the parts of the day meet, at drawn times; none at the chart's left edge.
  private var sessionBoundaries: [Date] { (plot.sessions?.boundaries ?? []).map(plot.slotTime) }

  /// Whether a band's caption fits inside it on screen, with its inset on both sides.
  private func fits(_ caption: String, from start: Date, to end: Date) -> Bool {
    guard plotWidth > 0, visibleLength > 0 else { return false }
    let font = PlatformFont.monospacedSystemFont(ofSize: Tokens.Chart.bandCaptionSize, weight: .semibold)
    let width = TextMeasure.width(caption, font: font, kern: Tokens.Chart.bandCaptionSize * Tokens.Chart.bandCaptionTracking)
    let shown = Double(plotWidth) * end.timeIntervalSince(start) / visibleLength
    return shown >= Double(width + Tokens.Chart.bandCaptionInset + Tokens.Chart.bandCaptionInset)
  }

  /// Time labels `timeLabelSlot` apart that fit across a price pane `chartWidth` wide (its value
  /// scale takes `axisLabelWidth` of it).
  nonisolated static func slotCount(chartWidth: CGFloat) -> Int {
    let plotWidth = chartWidth - axisLabelWidth
    return plotWidth > 0 ? Int(plotWidth / timeLabelSlot) : 0
  }

  /// The range's labels in the window, none closer than `timeLabelSlot`; where a year begins
  /// wins over the month before it.
  private var rangeMarks: [ChartAxisMark] {
    let shown = paneDomain
    let inside = plot.axisMarks.filter { shown.contains($0.time) }
    guard labelSlots > 0 else { return inside }
    let gap = visibleLength / Double(labelSlots)
    return ChartAxis.spaced(inside.map(\.time), gap: gap, shown: shown, preferred: { inside[$0].major })
      .map { inside[$0] }
  }

  /// Where a time label's top hangs from its tick.
  private static func unitPoint(_ anchor: ChartAxis.Anchor) -> UnitPoint {
    switch anchor {
    case .leading: .topLeading
    case .centre: .top
    case .trailing: .topTrailing
    }
  }

  @ChartContentBuilder private func line(
    _ values: [Double?], name: String, color: Color, width: CGFloat = Tokens.Stroke.regular
  ) -> some ChartContent {
    ForEach(points(values)) { point in
      LineMark(
        x: .value(Plot.time, point.time),
        y: .value(Plot.price, point.value),
        series: .value(Plot.series, name))
        .foregroundStyle(color)
        .lineStyle(StrokeStyle(lineWidth: width))
        .interpolationMethod(.monotone)
    }
  }

  /// The defined values of a line among the drawn candles, at the middle of their candles.
  private func points(_ values: [Double?]) -> [LinePoint] {
    drawn.compactMap { index in
      (values.value(at: index) ?? nil).map { LinePoint(time: candles[index].middle, value: $0) }
    }
  }

  // MARK: Pointed candle

  /// What the crosshair marks on the candle at `index` in `pane`: the candle (or volume bar)
  /// outlined, and a dot on every line drawn there (the close in the line style, the bot's lines,
  /// the studies).
  func pointedMarks(_ pane: ChartPane, _ index: Int) -> PointedMarks {
    guard candles.indices.contains(index) else { return PointedMarks(box: nil, dots: []) }
    let candle = candles[index]
    var dots: [PointedDot] = []
    func add(_ values: [Double?], _ color: Color) {
      if let value = values.value(at: index) ?? nil { dots.append(PointedDot(value: value, color: color)) }
    }
    var box: PointedBox?
    switch pane {
    case .price:
      if lines.kind.drawsLine {
        // On the baseline type the line's colour at a candle says which side of the level it is on.
        let up = lines.kind == .baseline ? candle.close >= baselineLevel : visibleTrendUp
        dots.append(PointedDot(value: candle.close, color: up ? Palette.candleUp : Palette.candleDown))
      } else {
        // The candle as drawn: a Heikin Ashi candle reaches other prices than the real one.
        let drawnCandle = drawnCandles.indices.contains(index) ? drawnCandles[index] : candle
        box = PointedBox(start: bodyStart(candle), end: bodyEnd(candle), top: drawnCandle.high, bottom: drawnCandle.low)
      }
      for other in compared { add(other.prices, ComparisonLook.line(other.place)) }
      if lines.bollinger { add(plot.bollingerMiddle, Palette.accent) }
      if lines.movingAverages {
        for (offset, values) in plot.movingAverages.enumerated() { add(values, Self.movingAverageColors[offset]) }
      }
      if lines.vwap { add(series.vwap, Palette.seriesVWAP) }
      if lines.fastEMA { add(series.fastEMA, Palette.seriesFastEMA) }
      if lines.slowEMA { add(series.slowEMA, Palette.seriesSlowEMA) }
    case .volume:
      box = PointedBox(start: bodyStart(candle), end: bodyEnd(candle), top: candle.volume, bottom: 0)
      add(plot.volumeAverage, Palette.warning)
    case .macd:
      add(plot.macd, Palette.info)
      add(plot.macdSignal, Palette.warning)
    case .rsi:
      add(plot.rsi, Palette.info)
    case .stochastic:
      add(plot.stochasticK, Palette.info)
      add(plot.stochasticD, Palette.warning)
    case .obv:
      add(plot.obv, Palette.lime)
    case .atr:
      add(plot.atr, Palette.seriesATR)
    }
    return PointedMarks(box: box, dots: dots)
  }

  // MARK: Geometry

  private var firstStart: Date { candles.first?.start ?? .now }
  /// Where the time axis ends: after the newest candle, or on today's Day chart at the extended
  /// close, the rest of the day kept empty (mockup v113). A replay leaves the window's free room
  /// after its newest candle, and the rest of a window it does not fill yet.
  private var lastEnd: Date {
    guard !candles.isEmpty else { return .now }
    guard plot.replaySlots != nil else { return plot.drawnEnd }
    return max(newestEnd.addingTimeInterval(visibleLength * room), firstStart.addingTimeInterval(visibleLength))
  }
  /// Share of the window kept free after the newest candle, so a replayed trade's mark on it is
  /// drawn whole.
  private var room: Double { plot.replaySlots == nil ? 0 : ChartViewport.replayRoom }
  /// After the newest candle, which a zoomed window follows.
  private var newestEnd: Date { candles.last?.end ?? .now }

  /// Seconds of time on screen.
  var visibleLength: TimeInterval {
    if let visible = viewport.shown(total: plot.slots) { return visible * series.timeframe.seconds }
    guard let slots = plot.replaySlots else { return lastEnd.timeIntervalSince(firstStart) }
    return Double(slots) * series.timeframe.seconds / (1 - room)
  }

  /// Opening time of the window on screen; while not scrolled it follows the newest candle.
  var windowStart: Date {
    guard let position = viewport.position else {
      return max(firstStart, newestEnd.addingTimeInterval(-visibleLength * (1 - room)))
    }
    // A replay taken back leaves fewer candles than the window was scrolled to.
    return plot.replaySlots == nil
      ? position : max(firstStart, min(position, lastEnd.addingTimeInterval(-visibleLength)))
  }

  var xDomain: ClosedRange<Date> { firstStart...lastEnd }
  /// The stretch on screen: the whole day, or the zoomed window.
  var windowDomain: ClosedRange<Date> {
    guard zoomed else { return xDomain }
    return windowStart...windowStart.addingTimeInterval(visibleLength)
  }
  var zoomed: Bool { viewport.shown(total: plot.slots) != nil }
  /// The time scale of every pane below the price pane and of the time axis: what the price pane
  /// draws, measured on its plot, so a minute (its candle, gridline and the crosshair on it) sits
  /// at the same x in every pane. Computing the window here as well (`windowDomain`) and handing
  /// it to the lower panes while the price pane scrolled by its own reckoning put them apart.
  /// `windowDomain` only until the price pane has been drawn once.
  var paneDomain: ClosedRange<Date> { shown.domain ?? windowDomain }

  var scrollPosition: Binding<Date> {
    Binding(get: { windowStart }, set: { viewport.position = $0 })
  }

  /// What the pointer is over. The chart reports a time; only a move to another candle changes
  /// what the crosshair and the readout show, and only they redraw for it.
  var selection: Binding<Date?> {
    Binding(
      get: { pointer.time },
      set: { time in
        // Held by a click: the pointer moving away changes nothing.
        guard !pointer.pinned else { return }
        pointer.time = time
        let index = time.flatMap(plot.index(at:))
        if pointer.index != index { pointer.index = index }
      })
  }

  /// Candles drawn: the whole day, or while zoomed the window with `drawnMargin` on each side.
  private var drawn: Range<Int> {
    guard zoomed else { return candles.indices }
    let margin = visibleLength * Self.drawnMargin
    return plot.indices(
      from: windowStart.addingTimeInterval(-margin), to: windowStart.addingTimeInterval(visibleLength + margin))
  }

  /// Candles on screen.
  private var visibleIndices: Range<Int> {
    plot.indices(from: windowStart, to: windowStart.addingTimeInterval(visibleLength))
  }

  /// Whether the visible stretch closed at or above where it opened.
  private var visibleTrendUp: Bool {
    let shown = visibleIndices
    guard let first = shown.first, let last = shown.last else { return true }
    return candles[last].close >= candles[first].open
  }

  private var gap: TimeInterval { series.timeframe.seconds * (1 - Self.bodyShare) / 2 }
  private func bodyStart(_ candle: Candle) -> Date { candle.start.addingTimeInterval(gap) }
  private func bodyEnd(_ candle: Candle) -> Date { candle.end.addingTimeInterval(-gap) }

  /// A candle's colour (its wick, last-price line and tag), as the Chart board: teal up, pink down.
  private func color(_ candle: Candle) -> Color { candle.isUp ? Palette.candleUp : Palette.candleDown }

  /// Prices of the candles and levels on screen and of every line drawn over them (Bollinger
  /// bands, moving averages, VWAP, EMAs), so no line runs off the plot, padded so nothing touches
  /// the edge.
  private var priceScale: ClosedRange<Double> {
    var drawn: [[Double?]] = []
    if lines.bollinger { drawn += [plot.bollingerUpper, plot.bollingerLower] }
    if lines.movingAverages { drawn += plot.movingAverages }
    if lines.vwap { drawn.append(series.vwap) }
    if lines.fastEMA { drawn.append(series.fastEMA) }
    if lines.slowEMA { drawn.append(series.slowEMA) }
    drawn += compared.map(\.prices)
    guard let prices = ChartPriceSpan.bounds(
      of: drawnCandles, shown: visibleIndices, lines: drawn, levels: levels.map(\.price)) else { return 0...1 }
    let low = prices.lowerBound
    let high = prices.upperBound
    let span = max(high - low, high * Self.minimumSpan)
    let pad = span * Tokens.Chart.pricePadding
    return (low - pad)...(high + pad)
  }

  /// Zero to the largest volume on screen, with room above it for the pane's name.
  private var volumeSpan: ClosedRange<Double> {
    let ceiling = candles[visibleIndices].map(\.volume).max() ?? 0
    return 0...max(Self.volumeTop(largest: ceiling, name: volumeNameHeight), 1)
  }

  /// The top of the volume scale that ends a bar of `largest` right under a name reaching `name` points
  /// into the pane: the name's share of the pane's own height, at least `volumeHeadroom` and at most
  /// `volumeNameMost` (a name on several lines at the largest text sizes leaves the bars their half).
  static func volumeTop(largest: Double, name: CGFloat) -> Double {
    let least = volumeHeadroom / (1 + volumeHeadroom)
    return largest / (1 - min(max(Double(name / Tokens.Chart.studyPaneHeight), least), volumeNameMost))
  }

  private var pinch: some Gesture {
    MagnifyGesture()
      .updating($isPinched) { _, pinched, _ in pinched = true }
      .onChanged { value in
        // The first of the two fingers may have begun a drawing.
        if pinchStart == nil, drawings.board.isHeld { drawings.board.cancel() }
        let start = pinchStart ?? viewport.shown(total: plot.slots) ?? Double(plot.slots)
        pinchStart = start
        viewport.show(start / value.magnification, total: plot.slots)
      }
  }

  /// Relative volume: one decimal ("2.6").
  static let ratioDigits = 1
  /// Least share of the largest volume on screen left free above it, for the pane's name.
  static let volumeHeadroom = 0.35
  /// Largest share of the volume pane its name takes from the bars.
  static let volumeNameMost = 0.5

  /// "23.4K": a volume, as on the iPhone (`Volume.compact`).
  static func volumeText(_ value: Double) -> String {
    Volume.compact(value)
  }
}

/// The pointed candle's outline in a pane: its slot's body width, from `bottom` to `top`.
struct PointedBox {
  let start: Date
  let end: Date
  let top: Double
  let bottom: Double
}

/// A dot on a line at the pointed candle.
struct PointedDot {
  let value: Double
  let color: Color
}

/// What the crosshair marks at the pointed candle in one pane.
struct PointedMarks {
  let box: PointedBox?
  let dots: [PointedDot]
}

/// An extended-hours band at drawn times, with its caption.
private struct SessionBand: Identifiable {
  let start: Date
  let end: Date
  let caption: String?

  var id: Date { start }
}

/// One defined value of an indicator line.
private struct LinePoint: Identifiable {
  let time: Date
  let value: Double

  var id: Date { time }
}

/// A value tagged on a pane's value axis (the last price, the current RSI).
struct AxisTag: Identifiable {
  let value: Double
  let text: String
  let color: Color
  /// Plain text after a short leader (the high and low on screen), not a coloured plate.
  var plain = false
  /// The last price's tag, which follows the live bid.
  var isPrice = false
  /// When the forming candle closes: the last price's tag counts down to it on a plate under it.
  var closesAt: Date?

  var id: String { "\(value) \(text)" }

  /// The last price's tag at `price`, the bid now, written as the scale writes it (`text`); any
  /// other tag, or without a bid, as it is.
  func following(_ price: Double?, text: (Double) -> String = { Money.price($0) }) -> AxisTag {
    guard isPrice, let price else { return self }
    return AxisTag(value: price, text: text(price), color: color, isPrice: true, closesAt: closesAt)
  }
}

/// The time axis every pane shares (same domain, window and pointer), the pointer's hover in the
/// pane, and the crosshair and axis tags drawn over it.
private struct SharedAxis: ViewModifier {
  let chart: CandleChart
  let pane: ChartPane
  /// Whether this pane shows the time axis (the bottom pane), and so the pointed time's tag.
  let showsTime: Bool
  let tags: [AxisTag]
  /// Told the plot area's height as it changes (the scale's labels fit by it); nil when unused.
  var plotHeight: ((CGFloat) -> Void)?

  func body(content: Content) -> some View {
    let pointer = chart.pointerModel
    // Only the price pane scrolls.
    let window = pane == .price ? chart.visibleLength : nil
    scrolling(content)
      .chartXSelection(value: chart.selection)
      #if os(macOS)
      // A click holds the crosshair on its candle; the next click lets it go.
      .simultaneousGesture(TapGesture().onEnded {
        if !chart.drawings.isOpen { pointer.togglePin() }
      })
      #else
      // A touch screen has no pointer to rest on a candle: a tap selects the tapped candle and
      // holds the crosshair on it, the next tap lets it go. Dragging still scrolls the chart.
      .chartGesture { proxy in
        SpatialTapGesture().onEnded { tap in
          guard !chart.drawings.isOpen else { return }
          proxy.selectXValue(at: tap.location.x)
          pointer.touch(in: pane, at: tap.location)
        }
      }
      #endif
      // While drawing, a tap beside the drawings lets the selected one go.
      .simultaneousGesture(SpatialTapGesture(coordinateSpace: .global).onEnded { chart.drawings.tap($0.location) })
      .onContinuousHover { phase in
        switch phase {
        case .active(let location): pointer.move(in: pane, to: location)
        case .ended: pointer.leave(pane)
        }
      }
      .chartOverlay { proxy in
        ZStack {
          if pane == .price { chart.markPlates(proxy) }
          AxisTags(tags: tags, proxy: proxy, window: window, botClockOffset: chart.botClockOffset,
            currentPrice: chart.currentPrice, scaleText: chart.scaleText, redraw: chart.redraw(at:))
          // Under the crosshair, whose price tag must be read beside a level.
          if pane == .price { chart.drawingLayer(proxy, tags: tags) }
          Crosshair(pointer: pointer, plot: chart.plot, pane: pane, showsTime: showsTime, proxy: proxy,
            window: window, price: chart.scaleText, marks: { chart.pointedMarks(pane, $0) })
        }
      }
  }
}

/// A plot's own area and the `below` points under it.
struct PlotClip: Shape {
  let below: CGFloat

  func path(in rect: CGRect) -> Path {
    Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + below))
  }
}

extension SharedAxis {
  /// How far under the price pane's plot its clip reaches. On iPad and the iPhone Duo a chart that
  /// scrolls draws its time labels inside the plot's clip, which cut them away once the chart was
  /// zoomed. Nothing else is drawn there: the scale holds every candle, line and level on screen, and
  /// `priceChart` leaves out a decision, a trade and the last price's line off it.
  private var labelRoom: CGFloat {
    #if os(iOS)
    showsTime && chart.zoomed ? Tokens.Chart.timeAxisHeight : 0
    #else
    0
    #endif
  }

  /// Only the price pane scrolls; the panes below draw the window it shows. A scrolling chart
  /// is an AppKit scroll view, and three or four of them bound to one scroll position set each
  /// other's position inside a layout pass until AppKit threw ("needs another Update
  /// Constraints in Window pass"), on opening the chart with several panes.
  @ViewBuilder func scrolling(_ content: Content) -> some View {
    // Every pane's marks are clipped to its plot: a line or marker off the value scale ends at
    // the plot's edge instead of running over the controls above the chart. Only under a zoomed price
    // pane on iPad and iPhone does the clip reach lower, for the time labels (`labelRoom`). The
    // marks' and lines' labels, the crosshair and the axis tags are an overlay, not clipped.
    if pane == .price {
      content
        .chartXScale(domain: chart.xDomain)
        .chartScrollableAxes(chart.zoomed ? .horizontal : [])
        .chartXVisibleDomain(length: chart.visibleLength)
        .chartScrollPosition(x: chart.scrollPosition)
        .chartPlotStyle { plotArea in
          plotArea.clipShape(PlotClip(below: labelRoom))
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { plotHeight?($0) })
        }
        // What it really draws becomes the lower panes' time scale.
        .chartBackground { proxy in ShownWindow(proxy: proxy, length: chart.visibleLength, window: chart.shown) }
    } else {
      content
        .chartXScale(domain: chart.paneDomain)
        .chartPlotStyle { plotArea in
          plotArea.clipped()
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }, action: { plotHeight?($0) })
        }
    }
  }
}

/// The stretch of time the price pane draws across its plot, as measured there.
@MainActor @Observable
final class ChartShownWindow {
  var domain: ClosedRange<Date>?
}

/// Measures the price pane's drawn time at the left and right edges of its visible plot and
/// keeps it in `window`. A scrolling chart's plot frame is its whole scrolled content, so the
/// visible part is where that frame meets the pane, up to the value scale (`ShownPlot`).
struct ShownWindow: View {
  let proxy: ChartProxy
  /// The stretch of time the chart shows at once.
  let length: TimeInterval
  let window: ChartShownWindow

  var body: some View {
    GeometryReader { geometry in
      let measured = proxy.plotFrame.flatMap { frame in
        Self.domain(plot: geometry[frame], bounds: geometry.size, length: proxy.points(of: length)) {
          proxy.value(atX: $0, as: Date.self)
        }
      }
      Color.clear.onChange(of: measured, initial: true) { _, domain in
        if let domain { window.domain = domain }
      }
    }
    .allowsHitTesting(false)
  }

  /// The times at the visible plot's left and right edges; `value` reads a time at an x from the
  /// plot frame's own left edge. The span stays `length` wide while the plot is pulled past its first
  /// candle, so the lower panes do not stretch. Nil while nothing of the plot shows.
  nonisolated static func domain(
    plot: CGRect, bounds: CGSize, length: CGFloat? = nil, value: (CGFloat) -> Date?
  ) -> ClosedRange<Date>? {
    guard let visible = ShownPlot.frame(plot, in: bounds, length: length) else { return nil }
    let last = length.map { min(visible.minX + $0, plot.maxX) } ?? visible.maxX
    guard let start = value(visible.minX - plot.minX), let end = value(last - plot.minX), start < end else { return nil }
    return start...end
  }
}

/// A tag on the value axis: the value on a rounded plate of the line's colour.
private struct TagPlate: View {
  let text: String
  let color: Color

  var body: some View {
    Text(verbatim: text)
      .font(Tokens.Typography.annotationBold)
      .monospacedDigit()
      .foregroundStyle(Palette.background)
      .padding(.horizontal, Tokens.Space.xs)
      .padding(.vertical, Tokens.Space.xxs)
      .background(color, in: .rect(cornerRadius: Tokens.Radius.small))
  }
}

/// The pane's fixed tags (last price, current RSI), on its value axis.
private struct AxisTags: View {
  let tags: [AxisTag]
  let proxy: ChartProxy
  /// The stretch of time a scrolling pane shows at once (`ChartProxy.shownPlot`).
  let window: TimeInterval?
  /// How far the bot's clock is ahead of this Mac's, for the forming candle's countdown.
  let botClockOffset: TimeInterval
  /// The live bid now (`CandleChart.currentPrice`): read here, so it redraws the tags alone.
  let currentPrice: @MainActor () -> Double?
  /// A price as the scale writes it (`CandleChart.scaleText`).
  let scaleText: @MainActor (Double) -> String
  /// Draws the chart again around the price's tag at this bid.
  let redraw: @MainActor (Double) -> Void

  var body: some View {
    let price = currentPrice()
    GeometryReader { geometry in
      if let plotFrame = proxy.plotFrame {
        let plot = geometry[plotFrame]
        if let frame = proxy.shownPlot(in: geometry, window: window) {
          let placed = Self.placed(tags.map { $0.following(price, text: scaleText) }, proxy: proxy, height: plot.height)
          let x = frame.maxX + CandleChart.axisLabelWidth / 2 + Tokens.Space.xs
          let left = leftAt(price, height: plot.height)
          ForEach(placed, id: \.tag.id) { item in
            Group {
              if item.tag.plain {
                ExtremeLabel(text: item.tag.text, color: item.tag.color)
              } else {
                TagPlate(text: item.tag.text, color: item.tag.color)
              }
            }
            .fixedSize()
            .position(x: x, y: plot.minY + item.y)
          }
          // The forming candle's time left, a plate under the last price, kept off the pane
          // below: where it would not fit inside the plot it is left out.
          ForEach(placed.filter { $0.countdown != nil }, id: \.tag.id) { item in
            if let closesAt = item.tag.closesAt, let y = item.countdown {
              CandleCountdown(closesAt: closesAt, botClockOffset: botClockOffset, fill: item.tag.color,
                width: CandleChart.axisLabelWidth)
                .fixedSize()
                .position(x: x, y: plot.minY + y)
            }
          }
          Color.clear.onChange(of: left, initial: true) { _, bid in
            if let bid { redraw(bid) }
          }
        }
      }
    }
    .allowsHitTesting(false)
  }

  /// The bid, once the price's tag at it has left the place the chart was drawn around; else nil.
  private func leftAt(_ price: Double?, height: CGFloat) -> Double? {
    guard let price, let drawn = tags.first(where: \.isPrice)?.value,
      let top = proxy.value(atY: 0, as: Double.self), let bottom = proxy.value(atY: height, as: Double.self),
      CandleChart.tagLeft(drawn, now: price, scale: min(bottom, top)...top, height: height)
    else { return nil }
    return price
  }

  /// The tags inside the plot with where each sits (`AxisLabels.placed`): the coloured plates
  /// (last price, entry, stop) moved apart top to bottom so no two are closer than
  /// `CandleChart.tagSpacing`, and kept inside the plot's `height`; a plain high or low that close
  /// to a plate is left out, and so is a tag off the scale.
  /// With each, where the forming candle's countdown under it sits (one `tagSpacing` lower), for
  /// a tag with `closesAt` whose countdown fits inside the plot (`AxisLabels.countdownFits`); the
  /// room under it is kept only then.
  static func placed(_ tags: [AxisTag], proxy: ChartProxy, height: CGFloat) -> [(tag: AxisTag, y: CGFloat, countdown: CGFloat?)] {
    let spacing = Double(CandleChart.tagSpacing)
    let inside: [(tag: AxisTag, axis: AxisLabels.Tag)] = tags.compactMap { tag in
      guard let y = proxy.position(forY: tag.value) else { return nil }
      let tall = tag.closesAt != nil && AxisLabels.countdownFits(under: Double(y), spacing: spacing, height: Double(height))
      return (tag: tag, axis: AxisLabels.Tag(y: Double(y), plain: tag.plain, tall: tall))
    }
    // The axis's own labels give way to the very places drawn here (`AxisLabels`).
    let shown = AxisLabels.placed(inside.map(\.axis), spacing: spacing, height: Double(height))
    return zip(inside, shown).compactMap { item, y in
      y.map { (tag: item.tag, y: CGFloat($0), countdown: item.axis.tall ? CGFloat($0 + spacing) : nil) }
    }
  }
}

/// The drawings, told where the tags on the scale stand (`AxisTags.placed`) with the bid now: read
/// here, so it redraws the drawings alone.
private struct DrawingTags<Content: View>: View {
  let tags: [AxisTag]
  let proxy: ChartProxy
  /// The plot's height, in points.
  let height: CGFloat
  let currentPrice: @MainActor () -> Double?
  @ViewBuilder let content: ([Double]) -> Content

  var body: some View {
    let price = currentPrice()
    let placed = AxisTags.placed(tags.map { $0.following(price) }, proxy: proxy, height: height)
    content(Self.middles(placed))
  }

  /// The middles of the tags and of the countdown under the price's.
  private static func middles(_ placed: [(tag: AxisTag, y: CGFloat, countdown: CGFloat?)]) -> [Double] {
    var places: [Double] = []
    for item in placed {
      places.append(Double(item.y))
      if let countdown = item.countdown { places.append(Double(countdown)) }
    }
    return places
  }
}

/// The crosshair in one pane: a vertical line through the pointed candle that runs on through
/// the panes above and below (they draw their own part), and in the hovered pane a horizontal
/// line with the value under the pointer tagged on the value axis. The bottom pane tags the
/// pointed time on the time axis. Drawn over a pane rather than as marks in it, so moving the
/// pointer redraws a few lines instead of the whole chart.
private struct Crosshair: View {
  let pointer: ChartPointer
  let plot: ChartPlot
  let pane: ChartPane
  let showsTime: Bool
  let proxy: ChartProxy
  /// The stretch of time a scrolling pane shows at once (`ChartProxy.shownPlot`).
  let window: TimeInterval?
  /// How the price scale writes a price.
  let price: (Double) -> String
  /// The outline and dots to draw at a pointed candle.
  let marks: (Int) -> PointedMarks

  /// Side of a dot on a line at the pointed candle, in points.
  static let dotSide: CGFloat = 7

  private var candles: [Candle] { plot.candles }

  var body: some View {
    GeometryReader { geometry in
      if let plotFrame = proxy.plotFrame {
        // The part of the plot on screen: a scrolling pane's plot is as wide as the whole day, so
        // its own frame reached past the chart card.
        let frame = proxy.shownPlot(in: geometry, window: window)
        if let frame, let index = pointer.index, candles.indices.contains(index),
          let position = proxy.position(forX: candles[index].middle) {
          let x = geometry[plotFrame].minX + position
          if x >= frame.minX, x <= frame.maxX {
            let top = pane == .price ? frame.minY : 0
            let bottom = showsTime ? frame.maxY : geometry.size.height
            // Held by a click: a firmer line in the accent, so it reads as fixed.
            Rectangle()
              .fill(pointer.pinned ? Palette.accent : Palette.textTertiary.opacity(Tokens.Opacity.medium))
              .frame(width: pointer.pinned ? Tokens.Stroke.thin : Tokens.Stroke.hairline, height: bottom - top)
              .position(x: x, y: (top + bottom) / 2)
            highlight(marks(index), origin: geometry[plotFrame].origin)
            if showsTime {
              TagPlate(text: plot.timeText(index), color: Palette.textSecondary)
                .fixedSize()
                .position(x: x, y: frame.maxY + Tokens.Space.s)
            }
          }
        }
        if let frame, let hover = pointer.hover, hover.pane == pane, frame.contains(hover.location),
          let value = proxy.value(atY: hover.location.y - geometry[plotFrame].minY, as: Double.self) {
          Rectangle()
            .fill(Palette.textTertiary.opacity(Tokens.Opacity.medium))
            .frame(width: frame.width, height: Tokens.Stroke.hairline)
            .position(x: frame.midX, y: hover.location.y)
          TagPlate(text: text(value), color: Palette.textSecondary)
            .fixedSize()
            .position(x: frame.maxX + CandleChart.axisLabelWidth / 2 + Tokens.Space.xs, y: hover.location.y)
        }
      }
    }
    .clipped()
    .allowsHitTesting(false)
  }

  /// The pointed candle outlined and a dot on each line, at the plot's `origin` in this view.
  @ViewBuilder private func highlight(_ marks: PointedMarks, origin: CGPoint) -> some View {
    if let box = marks.box, let left = proxy.position(forX: box.start), let right = proxy.position(forX: box.end),
      let top = proxy.position(forY: box.top), let bottom = proxy.position(forY: box.bottom) {
      RoundedRectangle(cornerRadius: Tokens.Radius.small)
        .strokeBorder(Palette.textPrimary.opacity(Tokens.Opacity.medium), lineWidth: Tokens.Stroke.thin)
        .frame(width: max(right - left, Tokens.Stroke.thin) + Tokens.Space.xs,
          height: abs(bottom - top) + Tokens.Space.xs)
        .position(x: origin.x + (left + right) / 2, y: origin.y + (top + bottom) / 2)
    }
    ForEach(Array(marks.dots.enumerated()), id: \.offset) { _, dot in
      if let x = proxy.position(forX: plotTime(marks)), let y = proxy.position(forY: dot.value) {
        Circle()
          .fill(dot.color)
          .overlay(Circle().strokeBorder(Palette.surface, lineWidth: Tokens.Stroke.thin))
          .frame(width: Self.dotSide, height: Self.dotSide)
          .position(x: origin.x + x, y: origin.y + y)
      }
    }
  }

  /// The pointed candle's middle, where its line values sit.
  private func plotTime(_ marks: PointedMarks) -> Date {
    guard let index = pointer.index, candles.indices.contains(index) else { return .distantPast }
    return candles[index].middle
  }

  private func text(_ value: Double) -> String {
    switch pane {
    case .price: price(value)
    // Volume as on its scale ("240K"), never "240,525.83".
    case .volume: CandleChart.volumeText(value)
    default: Money.value(value)
    }
  }
}

/// The highest high or lowest low on screen on the price axis: a short leader from the plot,
/// then "H 13.32".
private struct ExtremeLabel: View {
  let text: String
  let color: Color

  var body: some View {
    HStack(spacing: Tokens.Space.xxs) {
      Rectangle()
        .fill(color)
        .frame(width: CandleChart.extremeLeader, height: Tokens.Stroke.thin)
      Text(verbatim: text)
    }
    .font(Tokens.Typography.annotation)
    .foregroundStyle(color)
    .frame(width: CandleChart.axisLabelWidth + Tokens.Space.s, alignment: .leading)
  }
}

/// Values of the candle under the pointer (or the newest), in the screen's header: time, open,
/// high, low, close, change from the previous close and volume. It alone reads the pointer's
/// candle, so a pointer move redraws this line and not the panes.
struct ChartReadout: View {
  let plot: ChartPlot
  let pointer: ChartPointer

  private var series: ChartSeries { plot.series }

  var body: some View {
    let pointed = pointer.index.flatMap { series.candles.indices.contains($0) ? $0 : nil }
    if let index = pointed ?? series.candles.indices.last {
      let candle = series.candles[index]
      let shapes = plot.readoutShapes
      // One width while the pointer moves: each figure keeps the width of the widest of its
      // column on the whole chart (`SteadyFigure`); where the line does not fit across, its gaps
      // tighten. Nothing is cut.
      // Where one line does not fit (the Mac's narrowest window, an iPad's large text sizes) the
      // change and volume take a second line rather than running over the price. On the Mac the
      // window's least height holds the symbol line or these two lines beside it, whichever is
      // taller (`ChartView.leastHeight`).
      OneLineFit(font: Tokens.Typography.annotation, compactFont: Tokens.Typography.annotation,
        spacing: Tokens.Space.m, tightSpacing: Tokens.Space.s, alignment: .trailing) { spacing in
        HStack(spacing: spacing) {
          prices(index, candle, shapes)
          rest(index, candle, shapes)
        }
        .modifier(Figures())
      } wrapped: { spacing in
        VStack(alignment: .trailing, spacing: .zero) {
          HStack(spacing: spacing) { prices(index, candle, shapes) }
          HStack(spacing: spacing) { rest(index, candle, shapes) }
        }
        .modifier(Figures())
      }
    }
  }

  /// The figures' digits all one width, changing by rolling.
  private struct Figures: ViewModifier {
    func body(content: Content) -> some View {
      content
        .monospacedDigit()
        .contentTransition(.numericText())
    }
  }

  /// The candle's time, open, high, low and close.
  @ViewBuilder private func prices(_ index: Int, _ candle: Candle, _ shapes: ReadoutShapes) -> some View {
    SteadyFigure(plot.timeText(index), shapes: plot.timeShapes)
      .foregroundStyle(Palette.textSecondary)
    value(L10n.Chart.open, Money.price(candle.open), shapes.price)
    value(L10n.Chart.high, Money.price(candle.high), shapes.price)
    value(L10n.Chart.low, Money.price(candle.low), shapes.price)
    value(L10n.Chart.close, Money.price(candle.close), shapes.price)
  }

  /// The candle's change and volume.
  @ViewBuilder private func rest(_ index: Int, _ candle: Candle, _ shapes: ReadoutShapes) -> some View {
    if let change = series.candles.change(at: index) {
      SteadyFigure(Self.changeText(change), shapes: [Self.widestChange(shapes)])
        .foregroundStyle(Palette.result(Money.decimal(change.amount)))
    }
    value(L10n.Chart.volumeShort, CandleChart.volumeText(candle.volume), shapes.volume)
  }

  /// The widest change text of the chart: its longest price change and longest percentage in
  /// the change's own words (the readout's font is monospaced).
  static func widestChange(_ shapes: ReadoutShapes) -> String {
    String(localized: L10n.Chart.change(FigureShapes.longest(shapes.priceChange), FigureShapes.longest(shapes.change)))
  }

  /// "+0.21 (+6.21%)": the change in price and as a percentage, signed (zero unsigned).
  static func changeText(_ change: CandleChange) -> String {
    String(localized: L10n.Chart.change(Money.priceChange(change.amount, at: change.price),
      Percent.signed(fraction: change.fraction)))
  }

  private func value(_ name: LocalizedStringResource, _ text: String, _ shapes: [String]) -> some View {
    HStack(spacing: Tokens.Space.xs) {
      Text(name).foregroundStyle(Palette.textQuaternary)
      SteadyFigure(text, shapes: shapes).foregroundStyle(Palette.textTertiary)
    }
  }
}

/// The drawn lines and studies with their values at the pointed (or newest) candle, in their
/// colours, in the price pane's top left corner.
private struct ChartLegend: View {
  let plot: ChartPlot
  let lines: ChartLines
  let pointer: ChartPointer
  /// The compared symbols' changes at a candle.
  let compared: (Int) -> [ComparedChange]

  private var series: ChartSeries { plot.series }

  var body: some View {
    let pointed = pointer.index.flatMap { series.candles.indices.contains($0) ? $0 : nil }
    if let index = pointed ?? series.candles.indices.last {
      let items = entries(index)
      if !items.isEmpty {
        // As many lines' values as fit across, the rest on the next row: none is cut. One item
        // per line: its colour as a short stroke, the name muted, the value prominent; the price
        // pane's lines, then the studies, apart by a divider (one run of
        // coloured names and numbers was hard to read).
        ChipFlow(spacing: Tokens.Space.l) {
          ForEach(Array(items.enumerated()), id: \.offset) { offset, item in
            if offset > 0, items[offset - 1].study != item.study {
              Rectangle()
                .fill(Palette.separator)
                .frame(width: Tokens.Stroke.thin, height: Tokens.Space.m)
            }
            LegendItem(entry: item)
          }
        }
        .font(Tokens.Typography.annotation)
        .monospacedDigit()
        .padding(.horizontal, Tokens.Space.xs)
        .background(Palette.surfaceSunken.opacity(Tokens.Opacity.overlay), in: .rect(cornerRadius: Tokens.Radius.small))
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .allowsHitTesting(false)
      }
    }
  }

  private func entries(_ index: Int) -> [ReadoutEntry] {
    var items = compared(index).map { other in
      ReadoutEntry(name: ComparisonWords.symbol(other.symbol), text: other.text,
        color: ComparisonLook.line(other.place), study: false, shapes: other.shapes)
    }
    // Each value keeps the width of the widest of its line on the whole chart (`SteadyFigure`),
    // so the legend never reflows while the pointer moves.
    func add(
      _ name: LocalizedStringResource, _ values: [Double?], _ color: Color, study: Bool = false, volume: Bool = false
    ) {
      guard let value = values.value(at: index) ?? nil else { return }
      items.append(ReadoutEntry(name: name, text: ReadoutEntry.text(value, volume: volume), color: color, study: study,
        shapes: FigureShapes.of(values.lazy.compactMap { $0 }, { ReadoutEntry.text($0, volume: volume) })))
    }
    if lines.vwap { add(L10n.Chart.vwap, series.vwap, Palette.seriesVWAP) }
    if lines.fastEMA { add(L10n.Chart.ema(Indicators.fastEMAPeriod), series.fastEMA, Palette.seriesFastEMA) }
    if lines.slowEMA { add(L10n.Chart.ema(Indicators.slowEMAPeriod), series.slowEMA, Palette.seriesSlowEMA) }
    if lines.movingAverages {
      for (offset, period) in Studies.movingAveragePeriods.enumerated() {
        add(L10n.Chart.movingAverage(period), plot.movingAverages[offset], CandleChart.movingAverageColors[offset])
      }
    }
    if lines.bollinger {
      add(L10n.Chart.bollingerUpper, plot.bollingerUpper, Palette.accent.opacity(Tokens.Opacity.medium))
      add(L10n.Chart.bollingerMiddle, plot.bollingerMiddle, Palette.accent)
      add(L10n.Chart.bollingerLower, plot.bollingerLower, Palette.accent.opacity(Tokens.Opacity.medium))
    }
    if lines.macd {
      add(L10n.Chart.macd, plot.macd, Palette.info, study: true)
      add(L10n.Chart.macdSignal, plot.macdSignal, Palette.warning, study: true)
      add(L10n.Chart.macdHistogram, plot.macdHistogram, Palette.textSecondary, study: true)
    }
    if lines.rsi { add(L10n.Chart.rsi(Studies.rsiPeriod), plot.rsi, Palette.info, study: true) }
    if lines.stochastic {
      add(L10n.Chart.stochasticK, plot.stochasticK, Palette.info, study: true)
      add(L10n.Chart.stochasticD, plot.stochasticD, Palette.warning, study: true)
    }
    if lines.obv { add(L10n.Chart.obv, plot.obv, Palette.lime, study: true, volume: true) }
    if lines.atr { add(L10n.Chart.atr(Indicators.atrPeriod), plot.atr, Palette.seriesATR, study: true) }
    return items
  }
}

/// A compared symbol's change at a candle, from the left edge.
struct ComparedChange {
  let symbol: String
  let place: Int
  /// "+8.3%"; "—" before its first trade.
  let text: String
  /// The shapes of its changes on screen (`FigureShapes`).
  let shapes: [String]
}

/// One value in the readout's second row.
private struct ReadoutEntry {
  let name: LocalizedStringResource
  /// The value as the legend reads it.
  let text: String
  /// The colour its line is drawn in (the swatch), never a text tint of it.
  let color: Color
  /// A study's value (MACD, RSI, stochastic, OBV, ATR) rather than a line on the price pane.
  let study: Bool
  /// The shapes of the line's values on the whole chart (`FigureShapes`).
  let shapes: [String]

  /// `value` as the legend reads it: a share count (`volume`) compact ("1.2M", OBV), else a price-like
  /// figure.
  static func text(_ value: Double, volume: Bool) -> String {
    volume ? Volume.signedCompact(value) : Money.value(value)
  }
}

/// One legend item: the line's colour as a short stroke, its name muted, its value prominent.
private struct LegendItem: View {
  let entry: ReadoutEntry

  /// Length of the colour stroke, in points.
  static let swatchLength: CGFloat = 10

  var body: some View {
    HStack(spacing: Tokens.Space.xs) {
      Capsule()
        .fill(entry.color)
        .frame(width: Self.swatchLength, height: Tokens.Stroke.bold)
      Text(entry.name)
        .foregroundStyle(Palette.textTertiary)
      SteadyFigure(entry.text, shapes: entry.shapes)
        .fontWeight(.semibold)
        .foregroundStyle(Palette.textPrimary)
    }
    .fixedSize()
    .accessibilityElement(children: .combine)
  }
}

/// Localized names of the plotted values (VoiceOver and Audio Graphs read them). Looked up once:
/// every mark names its values, and a lookup per mark per redraw cost thousands of lookups.
private enum Plot {
  static let time = String(localized: L10n.Chart.axisTime)
  static let price = String(localized: L10n.Chart.axisPrice)
  static let series = String(localized: L10n.Chart.axisSeries)
  static let close = String(localized: L10n.Chart.closeLine)
  /// The baseline type's fills above and below its level (series names, not read).
  static let above = String(localized: L10n.Chart.closeLine) + Plot.aboveSuffix
  static let below = String(localized: L10n.Chart.closeLine) + Plot.belowSuffix
  static let aboveSuffix = "+"
  static let belowSuffix = "-"
  static let vwap = String(localized: L10n.Chart.vwap)
  static let fastEMA = String(localized: L10n.Chart.ema(Indicators.fastEMAPeriod))
  static let slowEMA = String(localized: L10n.Chart.ema(Indicators.slowEMAPeriod))
  static let atr = String(localized: L10n.Chart.atr(Indicators.atrPeriod))
  static let volume = String(localized: L10n.Chart.volume)
  static let volumeAverage = String(localized: L10n.Chart.volumeAverage(ChartPlot.volumeAveragePeriod))
  static let movingAverages = Studies.movingAveragePeriods.map { String(localized: L10n.Chart.movingAverage($0)) }
  static let bollingerUpper = String(localized: L10n.Chart.bollingerUpper)
  static let bollingerMiddle = String(localized: L10n.Chart.bollingerMiddle)
  static let bollingerLower = String(localized: L10n.Chart.bollingerLower)
  static let macd = String(localized: L10n.Chart.macd)
  static let macdSignal = String(localized: L10n.Chart.macdSignal)
  static let rsi = String(localized: L10n.Chart.rsi(Studies.rsiPeriod))
  static let stochasticK = String(localized: L10n.Chart.stochasticK)
  static let stochasticD = String(localized: L10n.Chart.stochasticD)
  static let obv = String(localized: L10n.Chart.obv)
}

extension Candle {
  /// The middle of the candle's time slot, where its wick is drawn.
  var middle: Date { start.addingTimeInterval(end.timeIntervalSince(start) / 2) }
}

/// Two charts are the same when they draw the same thing. ChartView is redrawn on every status
/// read (about once a second while live), which built the whole chart again with its candles and
/// studies: about half a core with the chart open and nothing changing (Instruments, 2026-11-15).
extension CandleChart: @MainActor Equatable {
  static func == (lhs: CandleChart, rhs: CandleChart) -> Bool {
    lhs.plot.revision == rhs.plot.revision && lhs.plot.range == rhs.plot.range
      && lhs.comparison == rhs.comparison
      && lhs.drawings === rhs.drawings && lhs.plot.starts == rhs.plot.starts && lhs.lines == rhs.lines && lhs.live == rhs.live
      && lhs.viewport == rhs.viewport && lhs.closesAt == rhs.closesAt && lhs.botClockOffset == rhs.botClockOffset
      && lhs.marks.map(\.key) == rhs.marks.map(\.key)
      && lhs.levels.map(\.key) == rhs.levels.map(\.key)
      // The bid's own moves are the tag's (`AxisTags`); only its coming or going is the chart's.
      && (lhs.livePrice == nil) == (rhs.livePrice == nil)
      && lhs.decisions.map(\.key) == rhs.decisions.map(\.key)
  }
}

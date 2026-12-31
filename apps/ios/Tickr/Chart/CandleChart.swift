import Charts
import SwiftUI
import TickrDesign
import TickrKit
import TickrScreens

/// The price pane (candles or a filled close line, volume along its bottom, the bot's lines and
/// the chosen studies, the trades' entry, exit and stop, the strategy's watch and entry marks)
/// and the study panes under it (MACD, slow stochastic, RSI, ATR, OBV), each closed by its ×, which scroll together through
/// the day. Touch and hold to read one candle: one line runs through every pane and the header
/// rows read that candle. Which stretch of the day is on screen lives in `viewport`, so the
/// controls under the chart can zoom it and bring back the newest candle.
struct CandleChart: View {
  /// Which lines and panes are drawn, and how prices are drawn.
  struct Lines: Equatable {
    var kind = ChartKind.candles
    var vwap = true
    var fastEMA = true
    var slowEMA = false
    var movingAverages = false
    var bollinger = false
    var volume = true
    var macd = false
    var stochastic = false
    var rsi = false
    var atr = false
    var obv = false
    /// The open position's entry and stop lines with their labels and tags (the tools' "Order
    /// lines").
    var orderLines = true
    /// The labelled highest high and lowest low on screen (the tools' "High and low").
    var extremes = true

    /// The study panes under the price pane, top to bottom.
    var panes: [Pane] {
      [macd ? .macd : nil, stochastic ? .stochastic : nil, rsi ? .rsi : nil, atr ? .atr : nil, obv ? .obv : nil]
        .compactMap { $0 }
    }

    /// These lines without the study panes, for one of two charts.
    var withoutPanes: Lines {
      var lines = self
      for pane in panes { lines.remove(pane) }
      return lines
    }

    /// These lines while other symbols are compared: the averages and bands of the price give way to
    /// the symbols' lines.
    var compared: Lines {
      var lines = self
      lines.vwap = false
      lines.fastEMA = false
      lines.slowEMA = false
      lines.movingAverages = false
      lines.bollinger = false
      return lines
    }

    /// Stops drawing `pane` (its ×).
    mutating func remove(_ pane: Pane) {
      switch pane {
      case .macd: macd = false
      case .stochastic: stochastic = false
      case .rsi: rsi = false
      case .atr: atr = false
      case .obv: obv = false
      }
    }

  }

  /// A study pane under the price pane.
  enum Pane: Hashable {
    case macd
    case stochastic
    case rsi
    case atr
    case obv
  }

  /// Line series, kept apart so Charts does not join them.
  enum Series: String, Plottable {
    case close
    /// The baseline type's fills above and below its level.
    case closeAbove
    case closeBelow
    case vwap
    case fastEMA
    case slowEMA
    case shortAverage
    case mediumAverage
    case longAverage
    case bollingerUpper
    case bollingerMiddle
    case bollingerLower
    case macd
    case signal
    case stochasticK
    case stochasticD
    case rsi
    case atr
    case obv
  }

  /// Side of an entry or exit marker, a filled circle with its direction inside, in points; every
  /// mark keeps this much room clear of the others.
  static let markerSide: CGFloat = 16
  /// How far a marker that would cover another one is moved at a time, in points: one side
  /// and a small gap, so stacked markers on the same or neighbouring candles never touch.
  static let markerStep: CGFloat = 18
  /// Most steps a strategy mark moves clear of the others; one that would move further is left
  /// out, so a busy day never piles dots off their candles (`ChartMarkerLayout.Scale.reach`).
  static let markerReach = 1
  /// Longer than the system takes to turn the screen.
  static let turnTime = Duration.milliseconds(500)
  /// Side of the strategy's watch, entry and refused dots, in points: smaller than a trade's
  /// marker, which carries its direction inside.
  static let eventSide: CGFloat = 10

  /// Height a price tag covers on the scale, with a gap, in points: an axis price this close
  /// to a tag hides under it.
  static let tagClearance: CGFloat = 20
  /// Largest text size of the chart's labels, tags and legends: the panes have a fixed height,
  /// so larger text would cover the candles and other labels.
  static let largestText = DynamicTypeSize.xxxLarge
  /// Share of a candle's time slot its body fills; the rest is the gap between candles.
  static let bodyShare = 0.64
  /// Value labels on a study pane's scale.
  static let paneAxisMarks = 2
  /// Width every pane gives its scale labels, so the plot areas of all panes are equally wide
  /// and candles, volume and studies line up.
  static let axisLabelWidth: CGFloat = 50
  /// Length of the leader line of the high and low labels, in points.
  static let extremeLeader: CGFloat = 12
  /// Room above a study pane's line for its legend, as a share of the pane's value range.
  static let legendHeadroom = 0.35
  /// Half the value range of a study pane whose values are all equal, as a share of the value.
  static let flatPaneShare = 0.05
  /// Clock labels on screen at most, on one day.
  static let clockLabels = 4
  /// Width a time label needs with a gap to the next, in points at the default text size:
  /// labels closer than this are left out.
  static let timeLabelSlot: CGFloat = 52
  /// Area of the dot on the touched candle's close, in square points (a Charts symbol size).
  static let scrubDotArea: CGFloat = 36
  /// Annotations near an edge move inside instead of being cut off: sideways inside the plot, so a
  /// plate near the right edge never lies over the price scale ("BUY 51 @ 19.21" was cut by it).
  static let keepInside = AnnotationOverflowResolution(x: .fit(to: .plot), y: .fit(to: .chart))
  /// Colours of the moving-average lines, in the order of `Studies.movingAveragePeriods`.
  static let averageColours = [Palette.info, Palette.warning, Palette.highlight]
  /// Line series of the moving averages, in the same order.
  static let averageSeries: [Series] = [.shortAverage, .mediumAverage, .longAverage]

  let series: ChartSeries
  /// Real times of the candles, for the readout and the axis beyond one day.
  var times = ChartTimes.day
  /// Moving averages, Bollinger, MACD, RSI and stochastic of `series`' candles.
  let studies: CandleStudies
  /// The shapes of the readout's figures over all of `series`' candles (`ChartModel`).
  let readoutShapes: ReadoutShapes
  /// The ATR line, one value per candle of `series`.
  let atr: [Double?]
  let trades: [DayTrade]
  /// The bot's open position on this symbol, when the chart is of its status's day, or in a replay
  /// what it held at the minute shown.
  let position: ChartHolding?
  /// The open position as the chart draws it: its lines, tags, marker and plate, all of them
  /// left out while the tools' "Order lines" is off.
  private var shownPosition: ChartHolding? { lines.orderLines ? position : nil }
  /// The trading strategy's watch and entry marks.
  let events: [ChartEvent]
  let lines: Lines
  /// The live bid of the symbol (GET /quotes) while today is shown: the price tag sits at it instead
  /// of the last closed candle's close, as the price above the chart does.
  var livePrice: Double?
  @Binding var viewport: ChartViewport
  /// Candles of the whole replayed day; nil outside a replay (`ChartModel.replaySlots`).
  var replaySlots: Int?
  /// A new bar grows in; off while a replay runs too fast for it, or stands and is moved by hand.
  var growsBars = true
  /// The person's drawings on the symbol; handed on to their layer, never read here, so a line under
  /// the finger does not redraw the candles.
  let drawings: DrawingSession
  /// The symbols compared with this one, their lines over the candles and the scale in percent; nil
  /// while none is.
  var comparison: ChartComparison?
  /// The crosshair shared with the other of two charts, and which one this is; nil with one chart.
  var link: ChartSync?
  var half = ChartSync.Half.first
  /// When the newest candle closes, while the bot's newest minutes draw it (`ChartModel`): its
  /// countdown hangs under the last price. Nil otherwise.
  var closesAt: Date?
  /// How far the bot's clock is ahead of this phone's (`AppModel.botClockOffset`): `closesAt`
  /// is on the bot's clock.
  var botClockOffset: TimeInterval = 0
  /// Heights of the price pane and of each study pane: the standard ones, or on the whole screen
  /// those fitted to its room by `body` (`sized(_:)`); callers leave them.
  var heights = PaneHeights()
  /// In a card of its own; false where the chart fills the height it is given.
  var framed = true
  /// Opens the chart on the whole screen, from the button in the price pane's corner; nil draws
  /// no button.
  var expand: (@MainActor () -> Void)?
  /// Closes a study pane, from the × in its top right corner; nil draws no ×.
  var closePane: ((Pane) -> Void)?
  /// How much higher the panes are than `panesHeight`, in points: words that need more than a pane.
  @State private var paneGrowth: CGFloat = 0
  /// Where the button that opens the chart on the whole screen lies, or lay last.
  @State private var expandFrame: CGRect?
  /// The value scales' width, grown with Dynamic Type so a price such as 128.40 is never cut.
  @ScaledMetric(relativeTo: .caption2) private var axisWidth = CandleChart.axisLabelWidth
  /// A price tag's height on the scale, grown with Dynamic Type like the tag's text.
  @ScaledMetric(relativeTo: .caption2) private var tagRoom = CandleChart.tagClearance
  /// An axis label's height on the scale, grown with Dynamic Type like its text.
  @ScaledMetric(relativeTo: .caption2) private var labelRoom = Tokens.Chart.axisLabelHeight
  /// The time labels' slot, grown with Dynamic Type.
  @ScaledMetric(relativeTo: .caption2) private var labelSlot = CandleChart.timeLabelSlot
  /// The panes' width (the price pane's with its scale), for spacing the time labels and placing
  /// the marks. Set by `body` from the panes' own layout (`sized(_:)`); callers leave it at 0.
  /// Read in the layout pass itself, so a new width (the phone turning) draws the chart once at
  /// its new width; a width measured after layout drew it once more, a second full Swift Charts
  /// pass while the rotation waited. Only a zoomed chart is drawn again, scrolling, once the turn
  /// is over (`turning`).
  var chartWidth: CGFloat = 0

  /// Where the finger is on the chart while it touches.
  @State private var touched: Date?
  /// The candle the finger last rested on, held after it lifts so its values can be read;
  /// a tap lets it go.
  @State private var held: Date?
  /// The candle the readout, legends and crosshair show: the touched one, else the held one, else
  /// the one with the moment pointed at in the other of two charts.
  private var selected: Date? { pointed ?? linked }
  private var pointed: Date? { touched ?? held }
  private var linked: Date? {
    link?.index(in: times.realCandles, series.timeframe, of: half)
      .flatMap { series.candles.indices.contains($0) ? series.candles[$0].start : nil }
  }
  /// The chart's selection: a touch moves it, and lifting the finger holds its last candle. So does
  /// drawing the chart anew under the finger, as the plot that would report the lift is gone.
  private var touch: Binding<Date?> {
    Binding(get: { touched }, set: { time in
      if time == nil, let last = touched { held = last }
      touched = time
    })
  }
  /// The pinch under way, from the window it began at.
  @State private var pinching: ChartPinch?
  /// Fingers pinch the chart. The system clears it also when it ends the pinch itself, without
  /// `onEnded`, so the next pinch starts from the window shown.
  @GestureState private var isPinched = false
  /// The candles on screen while zoomed; nil for the whole range, and before the chart is placed.
  private var zoom: Double? {
    viewport.isFitted || viewport.scroll == ChartViewport().scroll ? nil : viewport.visible
  }
  /// Start of the newest candle the chart has taken in. A candle after it, a new minute bar that
  /// just arrived, is left out until it has grown in over the chart (the board's `grow`).
  @State private var grownThrough: Date?
  /// The new candle growing in now, drawn over the chart (`GrowingCandle`) instead of as a mark:
  /// Core Animation scales the small view, where an animated mark redrew the whole chart on every
  /// frame and the growth showed as a jump.
  @State private var growing: Date?
  /// The chart has taken its opening window. The tab view keeps it behind the other tabs, and coming
  /// back it appears again: the window it was left with stays.
  @State private var isPlaced = false
  /// The phone's turn to or from the whole screen.
  @State private var turn = ChartTurn()
  /// The phone is turning and the chart is zoomed: its panes stand still (`Scrolling`). A chart that
  /// shows its whole range has nowhere to slide from.
  private var turning: Bool { turn.isUnderWay(framed: framed) && !viewport.isFitted }
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// The theme on screen: the extended-hours band is stronger in dark (mockup v114).
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      readout
        .font(Tokens.Typography.captionMono)
        // Real figures read clearly; only the caption, while there are no candles, is faint.
        .foregroundStyle(legendIndex == nil ? Palette.textQuaternary : Palette.textSecondary)
      legend(priceLegend)
      // The panes' width, and on the whole screen their heights, are read where they are laid out; in
      // a card only a pane of words is higher at a large text size, by `paneGrowth`.
      GeometryReader { proxy in
        sized(proxy.size).panes
          // "Back to live" eases to the whole range; a replay opens on its zoom at once.
          .drawnAnewAfterZoom(zoom, pinched: isPinched, eased: viewport.isFitted) {
            touch.wrappedValue = nil
            if drawings.board.isHeld { drawings.board.cancel() }
          }
          .onGeometryChange(for: CGFloat.self, of: { [panesHeight] in max($0.size.height - panesHeight, 0) },
            action: { paneGrowth = $0 })
      }
      .frame(height: framed ? panesHeight + paneGrowth : nil)
      // Two fingers zoom every pane together, around the point between them; one finger still
      // scrolls and touch-and-hold still reads a candle.
      .simultaneousGesture(pinch)
    }
    .padding(framed ? Tokens.Space.l : .zero)
    .tickrCard(tint: framed ? nil : .clear, fill: framed ? Palette.surface : .clear)
    // Turning the phone, the system moves every drawn layer from its old frame to the new one: the
    // plots, their labels and the card each travelled on their own, over the bars that already stood
    // in place. Drawn anew, they stand in their new frames from the first one. What the chart
    // remembers (the zoom, the held candle) belongs to the view around, which stays.
    .id(framed)
    .transition(.identity)
    .onChange(of: framed, initial: true) { _, framed in
      if turn.isUnderWay(framed: framed) {
        touch.wrappedValue = nil
        // The layer that would report the finger's lift is gone with the chart before.
        if drawings.board.isHeld { drawings.board.cancel() }
      }
      turn.stand(framed: framed)
      pinching?.stand(framed: framed)
    }
    .task(id: framed) {
      guard turn.isUnderWay(framed: framed) else { return }
      try? await Task.sleep(for: Self.turnTime)
      // Turned again meanwhile: that turn's wait ends both.
      guard !Task.isCancelled else { return }
      // A zoomed chart is drawn anew here, scrolling.
      if turning { touch.wrappedValue = nil }
      turn.end(framed: framed)
    }
    .animation(Tokens.Motion.standard, value: lines)
    .onAppear {
      if isPlaced { held = nil } else { place() }
      isPlaced = true
      grownThrough = series.candles.last?.start
    }
    .onChange(of: GrowthKey(timeframe: series.timeframe, first: series.candles.first?.start,
      last: series.candles.last?.start)) { old, new in
      // Only a new bar on the same chart grows; another range, interval or day just shows.
      let newBar = old.timeframe == new.timeframe && old.first == new.first
        && (new.last ?? .distantPast) > (old.last ?? .distantFuture)
      // Only plain candles grow in (`GrowingCandle`); the other types show a new bar at once.
      if newBar && growsBars && !reduceMotion && lines.kind == .candles { growing = new.last }
      grownThrough = new.last
    }
    // A bar left growing when the type changed would grow in later, out of time.
    .onChange(of: lines.kind) { growing = nil }
    // Another chart (interval, range, day) opens on the whole range; a new read of the same
    // chart keeps the person's window (`ChartViewport.take`).
    .onChange(of: series.timeframe) { place() }
    .onChange(of: isPinched) { _, pinched in if !pinched { pinching = nil } }
    .onChange(of: series.candles.first?.start) { place() }
    // A replay opened or ended on the very day shown.
    .onChange(of: replaySlots == nil) { place() }
    .onChange(of: series) { old, new in viewport.take(new, slots: slotCount, previous: old) }
    // Also told to a crosshair just shared: a candle held before the second chart opened shows there.
    .onChange(of: PointedKey(candle: pointed.flatMap(candle(at:))?.start, link: link.map(ObjectIdentifier.init))) { _, new in
      link?.point(series.timeframe.isIntraday ? new.candle.flatMap { times.real[$0] } : nil, in: half)
    }
    .onDisappear { link?.point(nil, in: half) }
    .sensoryFeedback(.selection, trigger: pointed.flatMap(candle(at:)))
  }

  /// The height of the price pane and the study panes with their plots, in points.
  private var panesHeight: CGFloat { heights.total(panes: lines.panes.count) }

  /// This chart with its panes laid out in `room`: as wide (`chartWidth`), and without a card also
  /// as tall. In the layout pass itself, so the turn itself draws the chart once; a zoomed one is
  /// drawn again, scrolling, when the turn is over.
  private func sized(_ room: CGSize) -> CandleChart {
    var chart = self
    chart.chartWidth = room.width
    if !framed { chart.heights = FullChartFit.heights(room: room.height, panes: lines.panes.count) }
    return chart
  }

  /// The price pane and the study panes under it, at `chartWidth`.
  private var panes: some View {
    VStack(spacing: 0) {
      priceChart
        .frame(height: heights.price)
        .overlay(alignment: .bottomTrailing) { expandButton }
        .coordinateSpace(.named(ChartMarkPlates.space))
      ForEach(lines.panes, id: \.self) { pane in
        // Too few candles for the study's period: its name and why, instead of an empty plot.
        let items = paneLegend(pane)
        Group {
          if Self.nothingDrawn(items), let name = items.first?.name {
            Self.waitingWords(name, oneLine: heights.isSmall)
              .padding(.trailing, clearOfAxis)
              .frame(maxWidth: .infinity, minHeight: heights.pane, alignment: .topLeading)
              // On the whole screen every pane keeps the height fitted to it.
              .frame(height: framed ? nil : heights.pane, alignment: .top)
          } else {
            paneChart(pane)
              .frame(height: heights.pane)
              .overlay(alignment: .topLeading) {
                // In a pane fitted smaller than its standard height the lines reach the names.
                Group {
                  if heights.isSmall { Self.lowPaneLegend(items) } else { legend(items) }
                }
                .padding(.trailing, clearOfAxis)
              }
          }
        }
          .overlay(alignment: .topTrailing) { closeButton(pane) }
          .overlay(alignment: .top) {
            Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.hairline)
          }
          .transition(.opacity)
      }
    }
  }

  /// The room a pane's words leave at their trailing edge for the × and the scale, whatever the
  /// text size.
  private var clearOfAxis: CGFloat { axisWidth + (closePane == nil ? 0 : Tokens.Size.iconButtonCompact) }

  /// A study without a line: its name over why, and the pane grows with them at a large text size.
  /// A pane fitted smaller than its standard height has both on one line, with the type its names
  /// have there (`lowPaneLegend`), so they never reach the next pane.
  static func waitingWords(_ name: LocalizedStringResource, oneLine: Bool) -> some View {
    let layout = oneLine
      ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Tokens.Space.s))
      : AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.xxs))
    return layout {
      Text(name)
        .font(Tokens.Typography.annotation)
      Text(ChartText.studyWaiting)
        .font(Tokens.Typography.caption)
    }
    .foregroundStyle(Palette.textTertiary)
    .fixedSize(horizontal: false, vertical: true)
    .padding(.vertical, Tokens.Space.xxs)
    .dynamicTypeSize(...(oneLine ? DynamicTypeSize.large : .accessibility5))
    .accessibilityElement(children: .combine)
  }

  /// The pane's ×, left of its scale: the pane goes, its toggle under the chart turns off.
  @ViewBuilder
  private func closeButton(_ pane: Pane) -> some View {
    if let closePane {
      Button {
        withAnimation(Tokens.Motion.quick) { closePane(pane) }
      } label: {
        Image(systemName: Self.closeSymbol)
          .font(Tokens.Typography.annotationBold)
          .foregroundStyle(Palette.textTertiary)
          .frame(width: Tokens.Size.iconButtonCompact, height: Tokens.Size.iconButtonCompact)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .padding(.trailing, axisWidth)
      .accessibilityLabel(Text(ChartText.closePane(String(localized: Self.paneName(pane)))))
    }
  }

  /// The ×'s symbol.
  static let closeSymbol = "xmark"

  /// Opens the chart on the whole screen: a round button in the price pane's lower corner, clear
  /// of the price scale and of the time axis.
  @ViewBuilder private var expandButton: some View {
    if let expand {
      Button(action: expand) {
        Image(systemName: FullChartSymbols.expand)
      }
      .buttonStyle(.icon(compact: true))
      .coversPlates($expandFrame)
      .padding(.trailing, axisWidth)
      .padding(.bottom, Tokens.Chart.timeAxisHeight)
      .accessibilityLabel(Text(FullChartWords.open))
      .accessibilityIdentifier(AccessibilityID.chartExpand)
    }
  }

  /// A study pane's name, as its toggle under the chart reads.
  static func paneName(_ pane: Pane) -> LocalizedStringResource {
    switch pane {
    case .macd: ChartText.macdToggle
    case .stochastic: ChartText.stochasticToggle
    case .rsi: ChartText.rsiToggle
    case .atr: ChartText.atr(Indicators.atrPeriod)
    case .obv: ChartText.obvToggle
    }
  }

  /// The whole range on screen, today's reserved slots included (mockup v113: Day opens on the
  /// whole session, 5D on its five days); zoom in to read closer.
  private func place() {
    // Another chart: a candle held on the last one means nothing here.
    held = nil
    if let replaySlots { viewport.openReplay(series, slots: replaySlots) } else { viewport.fit(series, slots: slotCount) }
  }

  /// Slots on the time axis: the candles, and on today's Day chart the rest of the day; in a
  /// replay the whole day's.
  private var slotCount: Int { replaySlots ?? times.sessions?.slots ?? series.candles.count }

  // MARK: price pane

  private var priceChart: some View {
    let scale = priceScale, scaleText = self.scaleText
    return Chart {
      // The lines and marks are clipped to the plot: a value off the scale (a closed trade's
      // stop, a line just past the stretch on screen) ends at the plot's edge instead of running
      // over the chips above the chart. The labels below are kept inside by their own fit.
      sessionMarks(scale)
      seriesMarks(scale)
        .clipShape(Rectangle())
      // Not clipped: the shape is each mark's own box, and a level line has no height to keep. The
      // scale always reaches the position's entry and stop (`priceScale`).
      if let position = shownPosition { positionLines(position) }
      markerMarks(scale)
        .clipShape(Rectangle())
      extremes(scale)
      if let candle = selectedCandle {
        band(candle)
        // The time on a pill at the top of the line, clear of the time axis's labels.
        crosshair(candle)
          .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .plot), y: .fit(to: .plot))) {
            Text(verbatim: times.text(candle.start))
              .fixedSize()
              .font(Tokens.Typography.annotationBold)
              .foregroundStyle(Palette.surface)
              .padding(.horizontal, Tokens.Space.xs)
              .background(Palette.textSecondary, in: RoundedRectangle(cornerRadius: Tokens.Radius.small))
          }
        // The touched candle's close: a line across, its price on the scale and a dot on it.
        RuleMark(y: .value(Plot.price, candle.close))
          .foregroundStyle(Palette.textTertiary)
          .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dashFine))
          .annotation(position: .trailing, alignment: .center, spacing: 0,
            overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .plot))) {
            priceTag(PriceTag(price: candle.close, fill: Palette.textSecondary, shownAt: candle.close), scaleText)
          }
        PointMark(x: .value(Plot.time, middle(candle)), y: .value(Plot.price, candle.close))
          .symbolSize(Self.scrubDotArea)
          .foregroundStyle(candle.isUp ? Palette.candleUp : Palette.candleDown)
      }
    }
    .chartYScale(domain: scale.domain)
    .chartOverlay(alignment: .topLeading) { proxy in
      // The marks' plates, placed apart (`ChartMarkPlates`): Swift Charts' own annotations sat
      // on top of each other ("BUY" under "ENTER" on the same candle).
      markPlates(proxy, scale)
      GeometryReader { geometry in
        if let plot = proxy.plotFrame.map({ geometry[$0] }), let shown = proxy.shownPlot(in: geometry, window: window),
          let plane = plane(proxy, scale, across: plot.minX - shown.minX, size: shown.size) {
          DrawingLayer(session: drawings, plane: plane, scaleWidth: axisWidth,
            tags: tagMiddles(scale, plane), tagHeight: Double(tagRoom),
            touched: selectedCandle.map { plane.y($0.close) }, scaleText: scaleText) { price, color in
            pricePlate(price, color)
          }
          .offset(x: shown.minX, y: shown.minY)
        }
      }
      if let start = growing, lines.kind == .candles, let candle = series.candles.last(where: { $0.start == start }) {
        GeometryReader { geometry in
          if let plot = proxy.plotFrame.map({ geometry[$0] }), let frame = growthFrame(candle, proxy) {
            GrowingCandle(candle: candle, frame: frame) {
              if growing == start { growing = nil }
            }
            .frame(width: plot.width, height: plot.height)
            .clipped()
            .offset(x: plot.minX, y: plot.minY)
          }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .id(start)
      }
    }
    .chartXAxis { timeAxis }
    .chartYAxis {
      // Coloured tags over the scale: the last price, entries and stops; a plain axis price
      // they would cover stays hidden.
      let tags = priceTags(scale)
      let countdowns = tags.compactMap(\.countdownAt)
      let shownAt = tags.map(\.shownAt) + countdowns
      let clearance = labelClearance(scale)
      AxisMarks(position: .trailing) { value in
        AxisGridLine(stroke: StrokeStyle(lineWidth: Tokens.Stroke.hairline))
          .foregroundStyle(Palette.separator)
        AxisValueLabel {
          if let price = value.as(Double.self), AxisLabels.shows(price, tags: shownAt, clearance: clearance) {
            ScalePrice(price, session: drawings, clearance: clearance) {
              axisLabel(price, scaleText, Palette.textQuaternary)
            }
          }
        }
      }
      // Each tag is found by its own place on the scale, which no other tag shares.
      AxisMarks(position: .trailing, values: tags.map(\.shownAt)) { value in
        AxisValueLabel {
          if let place = value.as(Double.self), let tag = tags.first(where: { $0.shownAt == place }) {
            priceTag(tag, scaleText)
          }
        }
      }
      // The forming candle's time left, in the slot under the last price kept free for it.
      AxisMarks(position: .trailing, values: countdowns) { _ in
        AxisValueLabel {
          if let closesAt, let last = tags.first {
            CandleCountdown(closesAt: closesAt, botClockOffset: botClockOffset, fill: last.fill, width: axisWidth)
          }
        }
      }
    }
    .modifier(scrolling(on: Palette.surfaceSunken))
    .chartXSelection(value: touch)
    // A tap on a mark holds its candle, so its label and the readout say what it is
    // (the marks alone are too small to tap); any other tap lets a held candle go.
    .simultaneousGesture(SpatialTapGesture().onEnded { tap in
      guard !drawings.isOpen else { return }
      held = markedCandle(atX: tap.location.x).map(middle)
    })
    // While drawing, a tap beside the drawings lets the selected one go.
    .simultaneousGesture(SpatialTapGesture(coordinateSpace: .global).onEnded { drawings.tap($0.location) })
    .accessibilityLabel(Text(ChartText.title))
  }

  /// The volume bars, the candles or the close line, and the lines drawn over them.
  @ChartContentBuilder
  private func seriesMarks(_ scale: PriceScale) -> some ChartContent {
    if lines.volume {
      ForEach(series.candles) { candle in
        RectangleMark(
          xStart: .value(Plot.time, bodyStart(candle)),
          xEnd: .value(Plot.time, bodyEnd(candle)),
          yStart: .value(Plot.price, scale.volumeBase),
          yEnd: .value(Plot.price, scale.volumeTop(candle.volume)))
          // Extended hours' volume lighter than the regular session's (mockup v113).
          .foregroundStyle((candle.isUp ? Palette.candleUp : Palette.candleDown).opacity(
            Tokens.Opacity.faint * (candle.extended ? Tokens.Chart.extendedVolumeShare : 1)))
      }
    }
    switch lines.kind {
    case .line: closeLine()
    case .area: lineArea(scale)
    case .baseline: baselineMarks()
    case .candles:
      ForEach(series.candles) { candle in
        candleMarks(candle)
      }
    case .hollowCandles, .heikinAshi:
      ForEach(drawnCandles) { candle in
        outlinedCandleMarks(candle, hollowRising: lines.kind == .hollowCandles)
      }
    case .bars, .coloredBars:
      ForEach(series.candles) { candle in
        barMarks(candle, coloured: lines.kind == .coloredBars)
      }
    }
    ForEach(compared) { line in
      valueLine(line.symbol, line.prices, ComparisonLook.line(line.place), width: Tokens.Comparison.line)
    }
    if lines.bollinger {
      lineMarks(.bollingerUpper, studies.bollinger.map { $0?.upper }, Palette.accent.opacity(Tokens.Opacity.medium))
      lineMarks(.bollingerMiddle, studies.bollinger.map { $0?.middle }, Palette.accent)
      lineMarks(.bollingerLower, studies.bollinger.map { $0?.lower }, Palette.accent.opacity(Tokens.Opacity.medium))
    }
    if lines.movingAverages {
      ForEach(Array(studies.movingAverages.enumerated()), id: \.offset) { item in
        lineMarks(Self.averageSeries[item.offset], item.element, Self.averageColours[item.offset])
      }
    }
    if showsVWAP { lineMarks(.vwap, series.vwap, Palette.seriesVWAP) }
    if lines.fastEMA { lineMarks(.fastEMA, series.fastEMA, Palette.seriesFastEMA) }
    if lines.slowEMA { lineMarks(.slowEMA, series.slowEMA, Palette.seriesSlowEMA) }
  }

  /// The closed trades' and the open position's markers, and the strategy's event dots; the position's
  /// levels are `positionLines`.
  @ChartContentBuilder
  private func markerMarks(_ scale: PriceScale) -> some ChartContent {
    let lifts = markerLifts(scale)
    ForEach(trades) { trade in
      tradeMarks(trade, lifts)
    }
    if let position = shownPosition {
      positionMarks(position, lifts)
    }
    ForEach(events) { event in
      if let lift = lifts[.event(event)] {
        eventMark(event, lift: lift)
      }
    }
  }

  /// The close as a line with a fill fading down to the volume bars, coloured by whether
  /// the stretch on screen ended above where it began.
  @ChartContentBuilder
  private func lineArea(_ scale: PriceScale) -> some ChartContent {
    let tint = visibleTrendUp ? Palette.candleUp : Palette.candleDown
    ForEach(series.candles) { candle in
      AreaMark(
        x: .value(Plot.time, middle(candle)),
        yStart: .value(Plot.price, scale.volumeBase + scale.volumeHeight),
        yEnd: .value(Plot.price, candle.close))
        .foregroundStyle(
          LinearGradient(
            colors: [tint.opacity(Tokens.Opacity.faint), tint.opacity(Tokens.Opacity.wash)],
            startPoint: .top, endPoint: .bottom))
      LineMark(
        x: .value(Plot.time, middle(candle)),
        y: .value(Plot.price, candle.close),
        series: .value(Plot.line, Series.close))
        .foregroundStyle(tint)
        .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.regular))
    }
  }

  /// The closes as a bare line, coloured by whether the stretch on screen ended above where it
  /// began.
  @ChartContentBuilder
  private func closeLine() -> some ChartContent {
    let tint = visibleTrendUp ? Palette.candleUp : Palette.candleDown
    ForEach(series.candles) { candle in
      LineMark(
        x: .value(Plot.time, middle(candle)),
        y: .value(Plot.price, candle.close),
        series: .value(Plot.line, Series.close))
        .foregroundStyle(tint)
        .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.regular))
    }
  }

  /// The closes around the first close on screen (the design's baseline): the fill rising above
  /// its level and falling below it, the level dashed, and one line whose colour turns there.
  @ChartContentBuilder
  private func baselineMarks() -> some ChartContent {
    let level = visibleIndices.first.map { series.candles[$0].close } ?? series.candles.first?.close ?? 0
    // The closes with a point added where the line crosses the level, so each fill ends there.
    let points = BaselineTint.crossings(series.candles.map { (time: middle($0), price: $0.close) }, level: level)
    let tint = BaselineTint.gradient(closes: series.candles.map(\.close), level: level)
    ForEach(points) { point in
      AreaMark(
        x: .value(Plot.time, point.time),
        yStart: .value(Plot.price, level),
        yEnd: .value(Plot.price, max(point.price, level)),
        series: .value(Plot.line, Series.closeAbove))
        .foregroundStyle(Palette.candleUp.opacity(Tokens.Opacity.wash))
      AreaMark(
        x: .value(Plot.time, point.time),
        yStart: .value(Plot.price, level),
        yEnd: .value(Plot.price, min(point.price, level)),
        series: .value(Plot.line, Series.closeBelow))
        .foregroundStyle(Palette.candleDown.opacity(Tokens.Opacity.wash))
    }
    // The level as a dash under each candle's body, over the fills: fixed-height rectangles,
    // drawn as the candles' own strokes are.
    ForEach(series.candles) { candle in
      tick(from: bodyStart(candle), to: bodyEnd(candle), at: level, height: Tokens.Stroke.thin)
        .foregroundStyle(Palette.textTertiary)
    }
    ForEach(points) { point in
      LineMark(
        x: .value(Plot.time, point.time),
        y: .value(Plot.price, point.price),
        series: .value(Plot.line, Series.close))
        .foregroundStyle(tint)
        .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.regular))
    }
  }

  /// A candle whose rising body is drawn as an outline (hollow candles) or, for Heikin Ashi's own
  /// candles, filled as any candle: the wick above and below the body, then the body.
  @ChartContentBuilder
  private func outlinedCandleMarks(_ candle: Candle, hollowRising: Bool) -> some ChartContent {
    let colour = candle.isUp ? Palette.candleUp : Palette.candleDown
    let top = max(candle.open, candle.close)
    let bottom = min(candle.open, candle.close)
    stem(at: middle(candle), from: top, to: candle.high, width: Tokens.Stroke.thin)
      .foregroundStyle(colour)
    stem(at: middle(candle), from: candle.low, to: bottom, width: Tokens.Stroke.thin)
      .foregroundStyle(colour)
    if hollowRising && candle.isUp {
      // The outline: both sides, then the top and the bottom.
      stem(at: bodyStart(candle), from: bottom, to: top, width: Tokens.Stroke.thin)
        .foregroundStyle(colour)
      stem(at: bodyEnd(candle), from: bottom, to: top, width: Tokens.Stroke.thin)
        .foregroundStyle(colour)
      tick(from: bodyStart(candle), to: bodyEnd(candle), at: top, height: Tokens.Stroke.thin)
        .foregroundStyle(colour)
      tick(from: bodyStart(candle), to: bodyEnd(candle), at: bottom, height: Tokens.Stroke.thin)
        .foregroundStyle(colour)
    } else if top == bottom {
      tick(from: bodyStart(candle), to: bodyEnd(candle), at: top, height: Tokens.Stroke.regular)
        .foregroundStyle(colour)
    } else {
      RectangleMark(
        xStart: .value(Plot.time, bodyStart(candle)),
        xEnd: .value(Plot.time, bodyEnd(candle)),
        yStart: .value(Plot.price, bottom),
        yEnd: .value(Plot.price, top))
        .foregroundStyle(colour)
    }
  }

  /// An OHLC bar: a stem from low to high, the open as a tick to the left, the close to the
  /// right; in the text colour, or rising and falling colours (`coloured`).
  @ChartContentBuilder
  private func barMarks(_ candle: Candle, coloured: Bool) -> some ChartContent {
    let colour = coloured ? (candle.isUp ? Palette.candleUp : Palette.candleDown) : Palette.textPrimary
    stem(at: middle(candle), from: candle.low, to: candle.high, width: Tokens.Stroke.regular)
      .foregroundStyle(colour)
    tick(from: bodyStart(candle), to: middle(candle), at: candle.open, height: Tokens.Stroke.regular)
      .foregroundStyle(colour)
    tick(from: middle(candle), to: bodyEnd(candle), at: candle.close, height: Tokens.Stroke.regular)
      .foregroundStyle(colour)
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

  /// Whether a mark at a time carries its label: every mark while they are few, as on the Mac;
  /// with more, only the marks of the held or touched candle.
  private func markLabelled(_ lifts: [MarkerID: Int]) -> (Date) -> Bool {
    let labelsAll = lifts.count <= Tokens.Chart.markLabelLimit
    let pointed = selectedCandle
    return { time in labelsAll || pointed.map { $0.start <= time && time < $0.end } == true }
  }

  /// The highest high and lowest low on screen that carry a label: one at a tagged price (the
  /// last close, an entry, a stop) is already named by its tag, and a second label there would
  /// lie over it. The marks' plates go around these labels (`extremeSpots`).
  private func labelledExtremes(_ scale: PriceScale) -> [(candle: Candle, price: Double)] {
    let candles = drawnCandles
    guard lines.extremes, let found = candles.extremes(in: visibleIndices) else { return [] }
    let high = candles[found.high]
    let low = candles[found.low]
    let tagged = priceTags(scale).map(\.shownAt)
    let clearance = tagClearance(scale)
    return [(high, high.high), (low, low.low)].filter { extreme in
      !tagged.contains(where: { abs($0 - extreme.price) < clearance })
    }
  }

  /// The highest high and lowest low on screen, each labelled with its price.
  @ChartContentBuilder
  private func extremes(_ scale: PriceScale) -> some ChartContent {
    // Beside its candle, on the side with more room, so a high or low near either edge of the
    // screen is never cut (the chart's own fit does not know the scrolled stretch).
    ForEach(Array(labelledExtremes(scale).enumerated()), id: \.offset) { _, extreme in
      let left = labelGoesLeft(extreme.candle)
      PointMark(x: .value(Plot.time, middle(extreme.candle)), y: .value(Plot.price, extreme.price))
        .symbolSize(0)
        .annotation(position: left ? .leading : .trailing, spacing: Tokens.Space.xxs,
          overflowResolution: Self.keepInside) {
          extremeLabel(extreme.price, left: left)
        }
    }
  }

  /// How close, in prices, an axis label may come to a tag before they overlap (`AxisLabels`):
  /// half a label's height and half a tag's, both grown with Dynamic Type.
  private func labelClearance(_ scale: PriceScale) -> Double {
    AxisLabels.clearance(labelHeight: Double(labelRoom), tagHeight: Double(tagRoom),
      span: scale.domain.upperBound - scale.domain.lowerBound, height: Double(heights.price))
  }

  /// The price span a tag covers on the scale: a high or low label this close to a tag hides
  /// under it.
  private func tagClearance(_ scale: PriceScale) -> Double {
    (scale.domain.upperBound - scale.domain.lowerBound) * Double(tagRoom) / heights.price
  }

  /// Whether a high or low label goes left of its candle: when the candle is in the right half
  /// of the screen.
  private func labelGoesLeft(_ candle: Candle) -> Bool {
    let shown = shownStretch
    let half = shown.lowerBound.addingTimeInterval(shown.upperBound.timeIntervalSince(shown.lowerBound) / 2)
    return middle(candle) > half
  }

  /// The price with a short leader pointing at its candle.
  private func extremeLabel(_ price: Double, left: Bool) -> some View {
    let leader = Rectangle()
      .fill(Palette.textTertiary)
      .frame(width: Self.extremeLeader, height: Tokens.Stroke.hairline)
    return HStack(spacing: Tokens.Space.xxs) {
      if left {
        Text(verbatim: Money.price(price))
        leader
      } else {
        leader
        Text(verbatim: Money.price(price))
      }
    }
    .font(Tokens.Typography.annotation)
    .foregroundStyle(Palette.textTertiary)
    .fixedSize()
  }

  /// The touched candle's slot, lightly lit behind it, in every pane.
  private func band(_ candle: Candle) -> some ChartContent {
    RectangleMark(xStart: .value(Plot.time, candle.start), xEnd: .value(Plot.time, candle.end))
      .foregroundStyle(Palette.textPrimary.opacity(Tokens.Opacity.wash))
  }

  /// The touched candle's line, drawn in every pane so it reads as one line through them.
  private func crosshair(_ candle: Candle) -> some ChartContent {
    RuleMark(x: .value(Plot.time, middle(candle)))
      .foregroundStyle(Palette.textTertiary)
      .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dashFine))
  }

  // MARK: study panes

  @ViewBuilder
  private func paneChart(_ pane: Pane) -> some View {
    switch pane {
    case .macd:
      Chart {
        ForEach(Array(zip(series.candles, studies.macd)), id: \.0.id) { candle, point in
          if let point {
            BarMark(
              xStart: .value(Plot.time, bodyStart(candle)),
              xEnd: .value(Plot.time, bodyEnd(candle)),
              y: .value(Plot.value, point.histogram))
              .foregroundStyle(Tone.result(Money.decimal(point.histogram)).fill.opacity(Tokens.Opacity.medium))
          }
        }
        lineMarks(.macd, studies.macd.map { $0?.macd }, Palette.info)
        lineMarks(.signal, studies.macd.map { $0?.signal }, Palette.warning)
        if let candle = selectedCandle {
          band(candle)
          crosshair(candle)
        }
      }
      .chartYScale(domain: macdDomain, range: .plotDimension(padding: paneInset))
      .modifier(PaneAxes(marks: .automatic(desiredCount: paneMarks)))
      .modifier(scrolling())
    case .stochastic:
      Chart {
        bands(high: Studies.stochasticHigh, low: Studies.stochasticLow)
        lineMarks(.stochasticK, studies.stochastic.map { $0?.k }, Palette.info)
        lineMarks(.stochasticD, studies.stochastic.map { $0?.d }, Palette.warning)
        if let candle = selectedCandle {
          band(candle)
          crosshair(candle)
        }
      }
      .chartYScale(domain: 0...(Studies.oscillatorScale * (1 + Self.legendHeadroom)))
      .modifier(PaneAxes(marks: .values(levels(low: Studies.stochasticLow, high: Studies.stochasticHigh))))
      .modifier(scrolling())
    case .rsi:
      Chart {
        bands(high: Studies.rsiHigh, low: Studies.rsiLow)
        lineMarks(.rsi, studies.rsi, Palette.info)
        if let candle = selectedCandle {
          band(candle)
          crosshair(candle)
        }
      }
      .chartYScale(domain: 0...(Studies.oscillatorScale * (1 + Self.legendHeadroom)))
      .modifier(PaneAxes(marks: .values(levels(low: Studies.rsiLow, high: Studies.rsiHigh))))
      .modifier(scrolling())
    case .atr:
      Chart {
        lineMarks(.atr, atr, Palette.seriesATR)
        if let candle = selectedCandle {
          band(candle)
          crosshair(candle)
        }
      }
      .chartYScale(domain: Self.paneDomain(atr.compactMap { $0 }), range: .plotDimension(padding: paneInset))
      .modifier(PaneAxes(marks: .automatic(desiredCount: paneMarks)))
      .modifier(scrolling())
    case .obv:
      Chart {
        lineMarks(.obv, studies.obv, Palette.lime)
        if let candle = selectedCandle {
          band(candle)
          crosshair(candle)
        }
      }
      .chartYScale(domain: Self.paneDomain(studies.obv.compactMap { $0 }), range: .plotDimension(padding: paneInset))
      .modifier(PaneAxes(marks: .automatic(desiredCount: paneMarks), format: Volume.signedCompact))
      .modifier(scrolling())
    }
  }

  /// An oscillator's labelled levels: both, or the upper one where the pane is too low for two.
  private func levels(low: Double, high: Double) -> [Double] { heights.isSmall ? [high] : [low, high] }

  /// The room a fitted study pane keeps above and below its values, half a scale label's height, so
  /// a label at either end of its scale stands whole. None in the card's standard panes.
  private var paneInset: CGFloat { framed ? .zero : labelRoom / 2 }

  /// Value labels a study pane's scale has room for.
  private var paneMarks: Int { heights.isSmall ? 1 : Self.paneAxisMarks }

  /// Dashed lines at an oscillator's overbought and oversold levels.
  @ChartContentBuilder
  private func bands(high: Double, low: Double) -> some ChartContent {
    ForEach([high, low], id: \.self) { level in
      RuleMark(y: .value(Plot.value, level))
        .foregroundStyle(Palette.warning.opacity(Tokens.Opacity.border))
        .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dashFine))
    }
  }

  /// MACD's value range on the whole day, with room above for the legend.
  private var macdDomain: ClosedRange<Double> {
    Self.paneDomain(studies.macd.compactMap { $0 }.flatMap { [$0.macd, $0.signal, $0.histogram] })
  }

  /// A study line's value range on the whole day, with room above for the legend: the scale's
  /// top label then sits below the pane's top edge, clear of the pane above.
  static func paneDomain(_ values: [Double]) -> ClosedRange<Double> {
    guard let low = values.min(), let high = values.max() else { return -1...1 }
    guard high > low else {
      // One value, or all equal (the first ATR of a day, a flat OBV): a range around it, so the
      // line sits inside the scale and the scale reads near the value.
      let pad = low == 0 ? 1 : abs(low) * flatPaneShare
      let bottom = low - pad
      let top = low + pad
      return bottom...(top + (top - bottom) * legendHeadroom)
    }
    return low...(high + (high - low) * legendHeadroom)
  }

  // MARK: legends

  /// One coloured name and value in a legend row.
  struct LegendItem {
    let name: LocalizedStringResource
    /// The name without its periods, for a low pane; nil where the name has no shorter form.
    var short: LocalizedStringResource?
    let value: Double?
    let colour: Color
    /// The shapes of the line's values on the whole chart (`FigureShapes`): the value keeps one
    /// width while the finger moves across the candles, so the row never shifts.
    var shapes: [String] = []
    /// How the value is written: a price-like figure, or a volume ("1.2M").
    var format: (Double) -> String = Money.value
  }

  /// `FigureShapes` of a line's values as its legend writes them.
  static func legendShapes(_ values: [Double?]?, format: (Double) -> String = Money.value) -> [String] {
    guard let values else { return [] }
    return FigureShapes.of(values.lazy.compactMap { $0 }, format)
  }

  /// The touched candle, or the newest while nothing is touched: the candle legends read.
  private var legendIndex: Int? {
    if let selected, let index = series.candles.firstIndex(where: { $0.start <= selected && selected < $0.end }) {
      return index
    }
    return series.candles.indices.last
  }

  private var priceLegend: [LegendItem] {
    guard let index = legendIndex else { return [] }
    return Self.priceLegend(lines, intraday: series.timeframe.isIntraday, series: series, studies: studies, at: index)
      + comparedLegend(at: index)
  }

  /// Each compared symbol's change at candle `index`. Its value keeps the width of its changes on
  /// screen, so the legend stays still under the finger.
  private func comparedLegend(at index: Int) -> [LegendItem] {
    guard let scale = percentScale else { return [] }
    let shown = visibleIndices
    return compared.map { line in
      let onScreen = line.prices[shown.clamped(to: line.prices.indices)]
      return LegendItem(name: ComparisonWords.symbol(line.symbol),
        value: (line.prices.value(at: index) ?? nil).flatMap(scale.change), colour: ComparisonLook.text(line.place),
        shapes: Self.legendShapes(onScreen.map { $0.flatMap(scale.change) }, format: scale.percent), format: scale.percent)
    }
  }

  /// The compared symbols' lines over the stretch on screen.
  private var compared: [ChartComparison.Line] { comparison?.lines(visibleIndices) ?? [] }

  /// The scale in percent while symbols are compared; nil otherwise.
  private var percentScale: PercentScale? {
    guard comparison != nil else { return nil }
    return PercentScale(comparison, shown: visibleIndices, prices: priceScale.domain)
  }

  /// How the scale writes a price: itself, or its change while symbols are compared. Read once for all
  /// its labels: it measures the candles on screen.
  private var scaleText: @Sendable (Double) -> String {
    guard let scale = percentScale else { return { Money.price($0) } }
    return { scale.text($0) }
  }

  /// The price pane's legend for `lines`: each drawn line's name and colour, with its value at
  /// candle `index`; without a series (the loading chart) the names alone, so it takes the
  /// legend's real size. VWAP is drawn on intraday candles only.
  static func priceLegend(
    _ lines: Lines, intraday: Bool, series: ChartSeries? = nil, studies: CandleStudies? = nil, at index: Int? = nil
  ) -> [LegendItem] {
    func value(_ values: [Double?]?) -> Double? {
      guard let values, let index else { return nil }
      return values.value(at: index) ?? nil
    }
    let band = index.flatMap { index in studies?.bollinger.value(at: index) ?? nil }
    var items: [LegendItem] = []
    if lines.vwap && intraday {
      items.append(LegendItem(name: ChartText.vwap, value: value(series?.vwap), colour: Palette.seriesVWAP,
        shapes: legendShapes(series?.vwap)))
    }
    if lines.fastEMA {
      items.append(LegendItem(name: ChartText.ema(Indicators.fastEMAPeriod), value: value(series?.fastEMA),
        colour: Palette.seriesFastEMA, shapes: legendShapes(series?.fastEMA)))
    }
    if lines.slowEMA {
      items.append(LegendItem(name: ChartText.ema(Indicators.slowEMAPeriod), value: value(series?.slowEMA),
        colour: Palette.seriesSlowEMA, shapes: legendShapes(series?.slowEMA)))
    }
    if lines.movingAverages {
      for (offset, period) in Studies.movingAveragePeriods.enumerated() {
        items.append(LegendItem(name: ChartText.movingAverage(period), value: value(studies?.movingAverages[offset]),
          colour: Self.averageColours[offset], shapes: legendShapes(studies?.movingAverages[offset])))
      }
    }
    if lines.bollinger {
      let bands = studies?.bollinger
      items.append(LegendItem(name: ChartText.bollingerUpper, value: band?.upper, colour: Palette.accentText,
        shapes: legendShapes(bands?.map { $0?.upper })))
      items.append(LegendItem(name: ChartText.bollingerMiddle, value: band?.middle, colour: Palette.accentText,
        shapes: legendShapes(bands?.map { $0?.middle })))
      items.append(LegendItem(name: ChartText.bollingerLower, value: band?.lower, colour: Palette.accentText,
        shapes: legendShapes(bands?.map { $0?.lower })))
    }
    return items
  }

  /// Whether none of a study's lines has a value on any candle: too few candles for its period.
  static func nothingDrawn(_ items: [LegendItem]) -> Bool {
    !items.isEmpty && items.allSatisfy(\.shapes.isEmpty)
  }

  private func paneLegend(_ pane: Pane) -> [LegendItem] {
    guard let index = legendIndex else { return [] }
    return Self.paneLegend(pane, studies: studies, atr: atr, at: index)
  }

  /// The legend of `pane` with its lines' values at candle `index`. A line may hold fewer values
  /// than the candles (a read of other candles); it then shows no value there.
  static func paneLegend(_ pane: Pane, studies: CandleStudies, atr: [Double?], at index: Int) -> [LegendItem] {
    func at<Value>(_ values: [Value?]) -> Value? { values.value(at: index) ?? nil }
    switch pane {
    case .macd:
      let point = at(studies.macd)
      return [
        LegendItem(name: ChartText.macd(Studies.macdFast, Studies.macdSlow, Studies.macdSignal),
          short: ChartText.macdToggle, value: point?.macd,
          colour: Palette.infoText, shapes: Self.legendShapes(studies.macd.map { $0?.macd })),
        LegendItem(name: ChartText.macdSignal, value: point?.signal, colour: Palette.warningText,
          shapes: Self.legendShapes(studies.macd.map { $0?.signal })),
        LegendItem(name: ChartText.macdHistogram, value: point?.histogram, colour: Palette.highlightText,
          shapes: Self.legendShapes(studies.macd.map { $0?.histogram })),
      ]
    case .stochastic:
      let point = at(studies.stochastic)
      return [
        LegendItem(name: ChartText.stochasticK(Studies.stochasticPeriod, Studies.stochasticSmoothing), value: point?.k,
          colour: Palette.infoText, shapes: Self.legendShapes(studies.stochastic.map { $0?.k })),
        LegendItem(name: ChartText.stochasticD, value: point?.d, colour: Palette.warningText,
          shapes: Self.legendShapes(studies.stochastic.map { $0?.d })),
      ]
    case .rsi:
      return [LegendItem(name: ChartText.rsi(Studies.rsiPeriod), value: at(studies.rsi), colour: Palette.infoText,
        shapes: Self.legendShapes(studies.rsi))]
    case .atr:
      return [LegendItem(name: ChartText.atr(Indicators.atrPeriod), value: at(atr), colour: Palette.seriesATRText,
        shapes: Self.legendShapes(atr))]
    case .obv:
      return [LegendItem(name: ChartText.obv, value: at(studies.obv), colour: Palette.limeText,
        shapes: Self.legendShapes(studies.obv, format: Volume.signedCompact), format: Volume.signedCompact)]
    }
  }

  /// A row of names and values, each in its line's colour; empty when nothing is drawn.
  private func legend(_ items: [LegendItem]) -> some View { Self.legend(items) }

  /// A legend row; the loading chart lays out the price legend's names with it (`LoadingChart`).
  /// One line where it fits across, its gaps tightened first; else one line per line, on a
  /// plate so the lines under it do not read through. Words are never broken or cut.
  @ViewBuilder
  static func legend(_ items: [LegendItem]) -> some View {
    if !items.isEmpty {
      OneLineFit(font: Tokens.Typography.annotation, compactFont: Tokens.Typography.annotation,
        spacing: Tokens.Space.s, tightSpacing: Tokens.Space.xs) { spacing in
        HStack(spacing: spacing) { legendItems(items) }
      } wrapped: { _ in
        plate { VStack(alignment: .leading, spacing: 0) { legendItems(items) } }
      }
      .monospacedDigit()
      .padding(.top, Tokens.Space.xxs)
    }
  }

  /// The legend of a pane too low for its names above the lines: on a plate as wide as the names,
  /// and on one line, for which a name gives up its periods (`LegendItem.short`) before the line
  /// breaks.
  private static func lowPaneLegend(_ items: [LegendItem]) -> some View {
    ViewThatFits(in: .horizontal) {
      plate { HStack(spacing: Tokens.Space.s) { legendItems(items) } }
      plate { HStack(spacing: Tokens.Space.xs) { legendItems(items) } }
      plate { HStack(spacing: Tokens.Space.xs) { legendItems(items, short: true) } }
      plate { VStack(alignment: .leading, spacing: 0) { legendItems(items, short: true) } }
    }
    .font(Tokens.Typography.annotation)
    .monospacedDigit()
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.top, Tokens.Space.xxs)
    .dynamicTypeSize(...DynamicTypeSize.large)
  }

  /// Names at their own width on the surface, so the lines under them do not read through.
  private static func plate(@ViewBuilder _ names: () -> some View) -> some View {
    names()
      .fixedSize()
      .padding(.trailing, Tokens.Space.xxs)
      .background(Palette.surface.opacity(Tokens.Opacity.overlay), in: .rect(cornerRadius: Tokens.Radius.small))
  }

  private static func legendItems(_ items: [LegendItem], short: Bool = false) -> some View {
    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
      // A clear gap between a name ending in a number and its value ("EMA9  28.84").
      HStack(spacing: Tokens.Space.xs) {
        Text(short ? item.short ?? item.name : item.name)
        SteadyFigure(item.value.map(item.format) ?? ChartFormat.missing, shapes: item.shapes)
      }
      .foregroundStyle(item.colour)
    }
  }

  // MARK: marks

  @ChartContentBuilder
  private func candleMarks(_ candle: Candle) -> some ChartContent {
    // A bar that has not grown in yet stands flat on its low, faded out.
    // A new bar not taken in yet, or growing in over the chart, is not drawn here.
    let shown = candle.start <= (grownThrough ?? .distantFuture) && candle.start != growing
    let height = { (price: Double) in shown ? price : candle.low }
    let colour = (candle.isUp ? Palette.candleUp : Palette.candleDown).opacity(shown ? 1 : 0)
    stem(at: middle(candle), from: candle.low, to: height(candle.high), width: Tokens.Stroke.thin)
      .foregroundStyle(colour)
    if candle.open == candle.close {
      tick(from: bodyStart(candle), to: bodyEnd(candle), at: height(candle.close), height: Tokens.Stroke.regular)
        .foregroundStyle(colour)
    } else {
      RectangleMark(
        xStart: .value(Plot.time, bodyStart(candle)),
        xEnd: .value(Plot.time, bodyEnd(candle)),
        yStart: .value(Plot.price, height(candle.open)),
        yEnd: .value(Plot.price, height(candle.close)))
        .foregroundStyle(colour)
    }
  }

  @ChartContentBuilder
  private func lineMarks(_ id: Series, _ values: [Double?], _ colour: Color) -> some ChartContent {
    valueLine(id.rawValue, values, colour, width: Tokens.Stroke.regular)
  }

  /// A line through one value per candle; `name` keeps it apart from the others.
  @ChartContentBuilder
  private func valueLine(_ name: String, _ values: [Double?], _ colour: Color, width: CGFloat) -> some ChartContent {
    ForEach(Array(zip(series.candles, values)), id: \.0.id) { candle, value in
      if let value {
        LineMark(
          x: .value(Plot.time, middle(candle)),
          y: .value(Plot.value, value),
          series: .value(Plot.line, name))
          .foregroundStyle(colour)
          .lineStyle(StrokeStyle(lineWidth: width))
          .interpolationMethod(.monotone)
      }
    }
  }
  /// A closed trade's entry and exit markers where they are on screen. It draws no lines across the
  /// chart: nothing stands at its entry and stop any more, and the lines would not say whose they were.
  @ChartContentBuilder
  private func tradeMarks(
    _ trade: DayTrade, _ lifts: [MarkerID: Int]
  ) -> some ChartContent {
    let entry = ChartFormat.double(trade.entryPrice)
    let exit = ChartFormat.double(trade.exitPrice)
    let opened = times.drawn(trade.openedAt.date) ?? trade.openedAt.date
    let closed = times.drawn(trade.closedAt.date) ?? trade.closedAt.date
    if let lift = lifts[.entry(trade.tradeId)] {
      PointMark(x: .value(Plot.time, opened), y: .value(Plot.entry, entry))
        .symbol { marker(Image(systemName: "arrowtriangle.up.fill"), Palette.info, lift: lift) }
    }
    if let lift = lifts[.exit(trade.tradeId)] {
      PointMark(x: .value(Plot.time, closed), y: .value(Plot.exit, exit))
        .symbol {
          marker(Image(systemName: "arrowtriangle.down.fill"), Palette.result(trade.resultUsd.value), lift: lift)
        }
    }
  }

  /// The open position's entry and stop. Their labels are drawn with the marks' plates
  /// (`markPlates`), which go around them.
  private func positionLines(_ position: ChartHolding) -> some ChartContent {
    levelLines(entry: ChartFormat.double(position.entryPrice), stop: position.stop.map(ChartFormat.double),
      protected: position.isProtected)
  }

  /// The open position's entry, marked at its time when it is on screen.
  @ChartContentBuilder
  private func positionMarks(
    _ position: ChartHolding, _ lifts: [MarkerID: Int]
  ) -> some ChartContent {
    let entry = ChartFormat.double(position.entryPrice)
    let opened = times.drawn(position.openedAt) ?? position.openedAt
    if let lift = lifts[.position] {
      PointMark(x: .value(Plot.time, opened), y: .value(Plot.entry, entry))
        .symbol { marker(Image(systemName: "arrowtriangle.up.fill"), Palette.info, lift: lift) }
    }
  }

  /// A round marker on the price pane.
  enum MarkerID: Hashable, Sendable {
    /// A closed trade's entry and exit, by its trade id.
    case entry(String)
    case exit(String)
    /// The open position's entry.
    case position
    case event(ChartEvent)
  }

  /// How many steps each marker on screen is moved (up when positive) so none covers another
  /// (`ChartMarkerLayout`); a marker missing here is off screen and not drawn.
  private func markerLifts(_ scale: PriceScale) -> [MarkerID: Int] {
    var markers: [ChartMarkerLayout.Marker<MarkerID>] = []
    // At their drawn times (the candles sit back to back); one before the first candle is off it.
    // Entries and exits state a price, so they are pinned there: the strategy's marks move instead.
    for trade in trades {
      if let at = times.drawn(trade.openedAt.date) {
        markers.append(.init(id: .entry(trade.tradeId), time: at, price: ChartFormat.double(trade.entryPrice),
          pinned: true))
      }
      if let at = times.drawn(trade.closedAt.date) {
        markers.append(.init(id: .exit(trade.tradeId), time: at, price: ChartFormat.double(trade.exitPrice),
          pinned: true))
      }
    }
    if let position = shownPosition, let at = times.drawn(position.openedAt) {
      markers.append(.init(id: .position, time: at, price: ChartFormat.double(position.entryPrice), pinned: true))
    }
    for event in events {
      markers.append(.init(id: .event(event), time: eventTime(event), price: event.price))
    }
    let span = scale.domain.upperBound - scale.domain.lowerBound
    let plot = max(chartWidth - axisWidth, 0)
    let layout = ChartMarkerLayout.Scale(
      shown: shownStretch,
      prices: scale.domain,
      pointsPerSecond: window > 0 ? Double(plot) / window : 0,
      pointsPerPrice: span > 0 ? Double(heights.price) / span : 0,
      side: Double(Self.markerSide), step: Double(Self.markerStep), reach: Self.markerReach)
    return ChartMarkerLayout.place(markers, scale: layout)
  }

  /// Where a watch, entry or refused mark sits: the middle of its candle.
  private func eventTime(_ event: ChartEvent) -> Date {
    event.candle.addingTimeInterval(series.timeframe.seconds / 2)
  }

  /// Dashed lines across the chart at an entry and its stop; a stop the broker has not proven
  /// working is amber, not red.
  @ChartContentBuilder
  private func levelLines(entry: Double, stop: Double?, protected: Bool = true) -> some ChartContent {
    RuleMark(y: .value(Plot.entry, entry))
      .foregroundStyle(Palette.info.opacity(Tokens.Opacity.border))
      .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dash))
    if let stop {
      RuleMark(y: .value(Plot.stop, stop))
        .foregroundStyle(Self.stopColour(protected: protected).opacity(Tokens.Opacity.border))
        .lineStyle(StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dash))
    }
  }

  /// A dot on the candle where the strategy began watching (amber), said enter (blue) or was
  /// refused an entry (grey), moved `lift` steps (up when positive) clear of the markers before it.
  private func eventMark(_ event: ChartEvent, lift: Int) -> some ChartContent {
    PointMark(
      x: .value(Plot.time, eventTime(event)),
      y: .value(Plot.price, event.price))
      .symbol {
        Circle()
          .fill(Self.colour(event.kind))
          .frame(width: Self.eventSide, height: Self.eventSide)
          .offset(y: -CGFloat(lift) * Self.markerStep)
      }
      .accessibilityLabel(Text(Self.title(event.kind)))
  }

  /// The marks' plates over the price pane, placed apart and clear of the candles and marks
  /// (`ChartMarkPlates`, as on the Mac): an exit's first, then an entry's, then the strategy's.
  /// A fill's plate looks below its mark first, the others above. Every mark on screen carries
  /// its plate while they are few; with more, only the marks of the held or touched candle do.
  private func markPlates(_ proxy: ChartProxy, _ scale: PriceScale) -> ChartMarkPlates {
    let lifts = markerLifts(scale)
    let labelled = markLabelled(lifts)
    let raised = { (lift: Int) in CGFloat(lift) * Self.markerStep }
    var exits: [ChartMarkPlates.Plate] = [], entries: [ChartMarkPlates.Plate] = []
    var verdicts: [ChartMarkPlates.Plate] = [], glyphs: [ChartMarkPlates.Glyph] = []
    for trade in trades {
      let opened = times.drawn(trade.openedAt.date) ?? trade.openedAt.date
      let closed = times.drawn(trade.closedAt.date) ?? trade.closedAt.date
      let entry = ChartFormat.double(trade.entryPrice), exit = ChartFormat.double(trade.exitPrice)
      if let lift = lifts[.entry(trade.tradeId)] {
        glyphs.append(.init(time: opened, price: entry, lift: raised(lift)))
        if labelled(opened) {
          entries.append(.init(time: opened, price: entry,
            label: ChartText.buyMark(trade.quantity.grouped, Money.price(trade.entryPrice.value)),
            color: Palette.info, textColor: Palette.infoText, side: .below, lift: raised(lift)))
        }
      }
      if let lift = lifts[.exit(trade.tradeId)] {
        glyphs.append(.init(time: closed, price: exit, lift: raised(lift)))
        if labelled(closed) {
          let result = Tone.result(trade.resultUsd.value)
          exits.append(.init(time: closed, price: exit, label: ChartText.exitMark(Money.signedUSD(trade.resultUsd.value)),
            color: result.fill, textColor: result.text, side: .above, lift: raised(lift)))
        }
      }
    }
    if let position = shownPosition, let lift = lifts[.position] {
      let opened = times.drawn(position.openedAt) ?? position.openedAt
      let entry = ChartFormat.double(position.entryPrice)
      glyphs.append(.init(time: opened, price: entry, lift: raised(lift)))
      if labelled(opened) {
        entries.append(.init(time: opened, price: entry,
          label: ChartText.buyMark(position.quantity.grouped, Money.price(position.entryPrice.value)),
          color: Palette.info, textColor: Palette.infoText, side: .below, lift: raised(lift)))
      }
    }
    for event in events {
      guard let lift = lifts[.event(event)] else { continue }
      let at = eventTime(event)
      glyphs.append(.init(time: at, price: event.price, lift: raised(lift), side: Self.eventSide))
      if labelled(at) {
        verdicts.append(.init(time: at, price: event.price, label: Self.title(event.kind),
          color: Self.colour(event.kind), textColor: Self.textColour(event.kind), side: .above, lift: raised(lift),
          glyphSide: Self.eventSide))
      }
    }
    // Only what the chart draws is in the plates' way: a line's closes, never the candles behind them.
    let all = drawnCandles
    let visible = visibleIndices
    // The line runs on from the last close on screen to the next one past each edge.
    let joined = (visible.lowerBound - 1..<visible.upperBound + 1).clamped(to: all.indices)
    let line = lines.kind.drawsLine ? ChartMarkPlates.pieces(of: all[joined].map { (middle($0), $0.close) }) : []
    let columns = lines.kind.drawsLine ? [] : visible.map { all[$0] }.map { candle in
      ChartMarkPlates.Column(start: bodyStart(candle), end: bodyEnd(candle), low: candle.low, high: candle.high)
    }
    return ChartMarkPlates(plates: exits + entries + verdicts, columns: columns, line: line, glyphs: glyphs,
      levels: positionLevels, spots: extremeSpots(scale), proxy: proxy, glyphSide: Self.markerSide,
      cover: expand == nil ? nil : expandFrame, window: window)
  }

  /// The high's and low's labels as `extremes` draws them, for the plates to go around.
  private func extremeSpots(_ scale: PriceScale) -> [ChartMarkPlates.Spot] {
    labelledExtremes(scale).map { extreme in
      ChartMarkPlates.Spot(time: middle(extreme.candle), price: extreme.price, text: Money.price(extreme.price),
        extra: Self.extremeLeader + Tokens.Space.xxs, leading: labelGoesLeft(extreme.candle))
    }
  }

  /// The open position's lines carry what they are, as a broker's chart labels its order lines.
  private var positionLevels: [ChartMarkPlates.Level] {
    guard let position = shownPosition else { return [] }
    var levels = [
      ChartMarkPlates.Level(price: ChartFormat.double(position.entryPrice),
        label: ChartText.positionLine(position.quantity.grouped, Money.price(position.entryPrice.value)),
        color: Palette.info, textColor: Palette.infoText)
    ]
    if let price = position.stop {
      let protected = position.isProtected
      levels.append(.init(price: ChartFormat.double(price),
        label: ChartText.stopLine(position.quantity.grouped, Money.price(price)),
        color: Self.stopColour(protected: protected), textColor: protected ? Palette.lossText : Palette.warningText))
    }
    return levels
  }

  /// The times of the marks drawn on the price pane, at their drawn times.
  private var markTimes: [Date] {
    var marks = events.map(eventTime)
    for trade in trades {
      marks += [trade.openedAt.date, trade.closedAt.date].compactMap { times.drawn($0) }
    }
    if let position = shownPosition, let at = times.drawn(position.openedAt) { marks.append(at) }
    return marks
  }

  /// The candle of the mark nearest a tap at `x` on the price pane, within a mark's side of it.
  private func markedCandle(atX x: CGFloat) -> Candle? {
    let plot = chartWidth - axisWidth
    guard plot > 0, window > 0 else { return nil }
    let secondsPerPoint = window / Double(plot)
    let at = shownStretch.lowerBound.addingTimeInterval(Double(x) * secondsPerPoint)
    let reach = Double(Self.markerSide) * secondsPerPoint
    guard let nearest = markTimes.min(by: { abs($0.timeIntervalSince(at)) < abs($1.timeIntervalSince(at)) }),
      abs(nearest.timeIntervalSince(at)) <= reach else { return nil }
    return series.candles.first { $0.start <= nearest && nearest < $0.end }
  }

  static func stopColour(protected: Bool) -> Color {
    protected ? Palette.loss : Palette.warning
  }

  static func colour(_ kind: ChartEvent.Kind) -> Color {
    switch kind {
    case .watch: Palette.warning
    case .enter: Palette.info
    case .refused: Palette.textQuaternary
    }
  }

  /// A mark's label text in its colour, readable on the plate.
  static func textColour(_ kind: ChartEvent.Kind) -> Color {
    switch kind {
    case .watch: Palette.warningText
    case .enter: Palette.infoText
    case .refused: Palette.textTertiary
    }
  }

  static func title(_ kind: ChartEvent.Kind) -> LocalizedStringResource {
    switch kind {
    case .watch: ChartText.verdictWatch
    case .enter: ChartText.verdictEnter
    case .refused: ChartText.refusedEntry
    }
  }

  /// A level shown as a coloured tag over the price scale.
  struct PriceTag: Hashable {
    let price: Double
    let fill: Color
    /// Where on the scale the tag is drawn: at `price`, or pinned to the top or bottom edge of
    /// the price area when `price` is off it, and pushed clear of the other tags
    /// (`PriceTagPlacement`). No two tags share it.
    let shownAt: Double
    /// Where the forming candle's countdown sits, a tag below this one: on the last price's tag
    /// only, while a candle forms and the price area has room for it.
    var countdownAt: Double?
  }

  /// The last close, then the open position's stop and entry: the order in which tags are kept when
  /// the price area is too short for all of them. A closed trade has none, as it has no level lines
  /// (`tradeMarks`). Placed inside the price area of `scale` and apart from each other; a tag that
  /// does not fit is left out.
  private func priceTags(_ scale: PriceScale) -> [PriceTag] {
    var tags: [(price: Double, fill: Color)] = []
    if let last = series.candles.last {
      tags.append((livePrice ?? last.close, last.isUp ? Palette.candleUp : Palette.candleDown))
    }
    if let position = shownPosition {
      if let stop = position.stop.map(ChartFormat.double) {
        tags.append((stop, Self.stopColour(protected: position.isProtected)))
      }
      tags.append((ChartFormat.double(position.entryPrice), Palette.info))
    }
    // The price area is above the volume bars; half a tag's room keeps the whole tag inside it
    // and a whole one keeps two tags apart.
    let area = (scale.volumeBase + scale.volumeHeight)...scale.domain.upperBound
    let height = tagClearance(scale)
    // The last price's tag carries the forming candle's countdown under it, as one tag twice as tall.
    let counts = closesAt != nil && !series.candles.isEmpty
      && PriceTagPlacement.tallFits(in: area, halfHeight: height / 2)
    let shown = PriceTagPlacement.positions(of: tags.map(\.price), in: area, halfHeight: height / 2, tallFirst: counts)
    return zip(tags, shown).enumerated().compactMap { index, pair in
      pair.1.map {
        PriceTag(price: pair.0.price, fill: pair.0.fill, shownAt: $0, countdownAt: counts && index == 0 ? $0 - height : nil)
      }
    }
  }

  /// The middles of those tags and of the countdown under the first, in points from the plot's top.
  private func tagMiddles(_ scale: PriceScale, _ plane: ChartPlane) -> [Double] {
    var places: [Double] = []
    for tag in priceTags(scale) {
      places.append(tag.shownAt)
      if let countdown = tag.countdownAt { places.append(countdown) }
    }
    return places.map { plane.y($0) }
  }

  private func priceTag(_ tag: PriceTag, _ scaleText: (Double) -> String) -> some View {
    pricePlate(scaleText(tag.price), tag.fill)
  }

  /// A price on the scale, on a plate of its line's colour.
  private func pricePlate(_ price: String, _ fill: Color) -> some View {
    Text(verbatim: price)
      .font(Tokens.Typography.annotationBold)
      .foregroundStyle(Palette.surface)
      .padding(.horizontal, Tokens.Space.xxs)
      .frame(width: axisWidth, alignment: .leading)
      .background(fill, in: RoundedRectangle(cornerRadius: Tokens.Radius.small))
  }

  /// An entry or exit marker, moved `lift` steps (up when positive) clear of the markers before it.
  private func marker(_ image: Image, _ colour: Color, lift: Int) -> some View {
    TradeMarkerFace(image: image, colour: colour)
      .offset(y: -CGFloat(lift) * Self.markerStep)
  }

  /// Day and 5D: the session labels ("Pre 04:00", "09:30", "16:00", "After 20:00"; a day's name
  /// over five days) and round clock times between them (mockup v113); a month or longer: where
  /// each week, month or quarter begins. A label near either end hangs inward, never cut.
  @AxisContentBuilder private var timeAxis: some AxisContent {
    let marks = axisMarks
    let shown = shownStretch
    let byTime = Dictionary(marks.map { ($0.time, $0) }, uniquingKeysWith: { first, _ in first })
    AxisMarks(values: marks.map(\.time)) { value in
      // Looked up by time, never by position: a mark Charts leaves out must not shift the
      // labels after it onto the wrong candles.
      let mark = value.as(Date.self).flatMap { byTime[$0] }
      // A session's start has its dashed boundary instead of a gridline.
      if mark?.strong != true || times.sessions == nil {
        AxisGridLine(stroke: StrokeStyle(lineWidth: Tokens.Stroke.hairline))
          .foregroundStyle(Palette.separator)
      }
      if let placed = mark?.anchor {
        // A session axis's label, moved by its offset to where `AxisLabelPlacer` put it: Charts
        // hangs a trailing label's right edge from its tick and every other label's left edge.
        AxisValueLabel(
          centered: false, anchor: placed == .trailing ? .topTrailing : .topLeading,
          collisionResolution: .disabled, horizontalSpacing: 0
        ) {
          Text(verbatim: mark?.text ?? ChartFormat.missing)
            .font(Tokens.Chart.sessionAxisLabel)
            .foregroundStyle(mark?.strong == true ? Palette.textTertiary : Palette.textQuaternary)
            .fixedSize()
            .offset(x: mark?.offset ?? 0)
        }
      } else {
        AxisValueLabel(anchor: Self.unitPoint(mark.map { ChartAxis.anchor(of: $0.time, shown: shown) } ?? .centre)) {
          Text(verbatim: mark?.text ?? ChartFormat.missing)
            .font(Tokens.Typography.annotation)
            .foregroundStyle(Palette.textQuaternary)
            .fixedSize()
        }
      }
    }
  }

  /// The labelled times on screen: on Day and 5D the session axis's labels, placed in order so
  /// none overlaps another; beyond them the range's own boundaries, none closer than a label's
  /// width and none outside the stretch on screen (a label just past the left edge hung back
  /// into it, cut: "L3:50").
  private var axisMarks: [ChartAxisLabel] {
    let shown = shownStretch
    let plot = chartWidth - axisWidth
    if let sessions = times.sessions {
      guard plot > 0, window > 0 else { return [] }
      return sessionLabels(sessions, shown: shown, plot: Double(plot))
    }
    let inside = times.marks.filter { shown.contains($0.time) }
    guard plot > 0 else { return inside }
    let gap = window * Double(labelSlot / plot)
    return ChartAxis.spaced(inside.map(\.time), gap: gap, shown: shown, preferred: { inside[$0].major })
      .map { inside[$0] }
  }

  /// The session axis's labels across a plot `plot` points wide: sessions first, then the end,
  /// then round times at least `Tokens.Chart.hourLabelSpacing` apart, each `axisLabelGap` from
  /// the next and `axisLabelInset` in from the edges; a session label too wide takes its short
  /// form (mockup v113, "Collisions").
  private func sessionLabels(_ sessions: SessionAxis, shown: ClosedRange<Date>, plot: Double) -> [ChartAxisLabel] {
    let perSecond = plot / window
    let step = SessionAxis.hourStep(
      timeframe: series.timeframe, pointsPerSlot: series.timeframe.seconds * perSecond,
      least: Double(Tokens.Chart.hourLabelSpacing))
    let labels = sessions.labels(range: times.range, candles: times.realCandles, extendedClose: times.extendedClose,
      hourStep: step)
    let font = UIFont.monospacedSystemFont(ofSize: Tokens.Chart.sessionAxisLabelSize, weight: .regular)
    let texts = labels.map { SessionAxisText.texts($0.kind, dayName: { $0.formatted(ChartFormat.sessionDay) }) }
    var items: [AxisLabelPlacer.Item] = []
    for (label, forms) in zip(labels, texts) {
      let time = times.slotTime(label.slot) ?? shown.lowerBound
      items.append(AxisLabelPlacer.Item(
        x: time.timeIntervalSince(shown.lowerBound) * perSecond,
        widths: forms.map { Double(TextMeasure.width($0, font: font)) }, anchor: label.anchor,
        required: SessionAxisText.isSession(label.kind)))
    }
    return AxisLabelPlacer.place(
      items, width: plot, gap: Double(Tokens.Chart.axisLabelGap), inset: Double(Tokens.Chart.axisLabelInset)
    ).compactMap { placed in
      let label = labels[placed.item]
      guard let time = times.slotTime(label.slot) else { return nil }
      let item = items[placed.item]
      let edge = label.anchor == .trailing ? placed.left + item.widths[placed.text] : placed.left
      return ChartAxisLabel(
        time: time, text: texts[placed.item][placed.text], strong: SessionAxisText.isSession(label.kind),
        anchor: label.anchor, offset: CGFloat(edge - item.x))
    }
  }

  /// The extended-hours bands behind the candles (pre-market and after-hours, a `textPrimary`
  /// tint) with their "PRE" / "AFTER" captions where the band is wide enough, and the dashed
  /// boundaries between the parts of the day (mockup v113).
  @ChartContentBuilder
  private func sessionMarks(_ scale: PriceScale) -> some ChartContent {
    ForEach(sessionBands) { band in
      RectangleMark(
        xStart: .value(Plot.time, band.start), xEnd: .value(Plot.time, band.end),
        yStart: .value(Plot.price, scale.domain.lowerBound), yEnd: .value(Plot.price, scale.domain.upperBound))
        .foregroundStyle(Palette.textPrimary.opacity(Tokens.Chart.extendedBandOpacity(colorScheme)))
        .annotation(position: .overlay, alignment: .topLeading) {
          if let caption = band.caption, fits(caption, from: band.start, to: band.end) {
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
    (times.sessions?.bands ?? []).compactMap { band in
      guard let start = times.slotTime(band.segment.first), let end = times.slotTime(band.end) else { return nil }
      return SessionBand(
        start: start, end: end, caption: SessionAxisText.caption(band.segment.session).map { String(localized: $0) })
    }
  }

  /// Where the parts of the day meet, at drawn times; none at the chart's left edge.
  private var sessionBoundaries: [Date] { (times.sessions?.boundaries ?? []).compactMap(times.slotTime) }

  /// Whether a band's caption fits inside it on screen, with its inset on both sides.
  private func fits(_ caption: String, from start: Date, to end: Date) -> Bool {
    let plot = Double(chartWidth - axisWidth)
    guard plot > 0, window > 0 else { return false }
    let font = UIFont.monospacedSystemFont(ofSize: Tokens.Chart.bandCaptionSize, weight: .semibold)
    let width = TextMeasure.width(caption, font: font, kern: Tokens.Chart.bandCaptionSize * Tokens.Chart.bandCaptionTracking)
    let room = width + Tokens.Chart.bandCaptionInset + Tokens.Chart.bandCaptionInset
    return plot * end.timeIntervalSince(start) / window >= Double(room)
  }

  /// Where a time label's top hangs from its tick.
  private static func unitPoint(_ anchor: ChartAxis.Anchor) -> UnitPoint {
    switch anchor {
    case .leading: .topLeading
    case .centre: .top
    case .trailing: .topTrailing
    }
  }

  /// A scale label of fixed width (see `axisLabelWidth`).
  private func axisLabel(_ price: Double, _ scaleText: (Double) -> String, _ colour: Color) -> some View {
    Text(scaleText(price))
      .font(Tokens.Typography.annotation)
      .foregroundStyle(colour)
      .frame(width: axisWidth, alignment: .leading)
  }

  // MARK: readout and zoom

  /// Pinch: spread to zoom in, pinch to zoom out down to the whole range, as the − and + do.
  private var pinch: some Gesture {
    MagnifyGesture()
      .updating($isPinched) { _, pinched, _ in pinched = true }
      .onChanged { value in
        // The first of the two fingers may have begun a drawing.
        if drawings.board.isHeld { drawings.board.cancel() }
        var pinch = pinching ?? ChartPinch(from: viewport, framed: framed)
        pinch.stand(framed: framed)
        pinching = pinch
        if let zoomed = pinch.window(magnification: value.magnification, anchor: value.startAnchor.x, series) {
          viewport = zoomed
        }
      }
  }

  /// The touched candle's open, high, low, close, volume and change, the newest candle's while
  /// nothing is touched (as a broker's chart reads it), or the chart's caption while there are no
  /// candles: one line at one height while scrubbing (the line broke in two and back as the
  /// volume grew a digit, and the chart jumped). Each figure keeps the width of the widest
  /// of its column on the whole chart (`SteadyFigure`), so the line's width holds while the
  /// finger moves; where it does not fit across, its gaps tighten, then its text steps down a size,
  /// and at the largest text sizes the volume and change take a second line.
  @ViewBuilder
  private var readout: some View {
    if let index = legendIndex {
      let candle = series.candles[index]
      let change = series.candles.change(at: index)
      Self.readoutRow(
        ReadoutFigures(
          open: Money.price(candle.open), high: Money.price(candle.high), low: Money.price(candle.low),
          close: Money.price(candle.close), volume: Volume.compact(candle.volume),
          change: change.map { Percent.signed(fraction: $0.fraction) },
          changeColour: change.map { Palette.result(Money.decimal($0.amount)) } ?? Palette.textSecondary),
        shapes: readoutShapes)
    } else {
      Self.caption
    }
  }

  /// A readout's figures as written.
  struct ReadoutFigures {
    let open, high, low, close, volume: String
    let change: String?
    let changeColour: Color

    /// Sample figures in the usual lengths (`SkeletonSample`), for the loading chart's line.
    static var sample: ReadoutFigures {
      let price = Money.price(SkeletonSample.price)
      return ReadoutFigures(open: price, high: price, low: price, close: price,
        volume: Volume.compact(SkeletonSample.volume), change: Percent.signed(fraction: SkeletonSample.change),
        changeColour: Palette.textSecondary)
    }
  }

  /// The readout's row (`OneLineFit`): one line while it fits across, its gaps tightening, then
  /// its text a size down; at the largest text sizes the volume and change take a second line
  /// rather than running past the edge. The loading chart lays out the same row with sample
  /// figures, so the chart does not move when the candles arrive.
  static func readoutRow(_ figures: ReadoutFigures, shapes: ReadoutShapes) -> some View {
    OneLineFit(font: Tokens.Typography.captionMono, compactFont: Tokens.Typography.annotation,
      spacing: Tokens.Space.s, tightSpacing: Tokens.Space.xs) { spacing in
      HStack(spacing: spacing) {
        readoutPrices(figures, shapes, spacing)
        readoutRest(figures, shapes, spacing)
      }
    } wrapped: { spacing in
      VStack(alignment: .leading, spacing: .zero) {
        readoutPrices(figures, shapes, spacing)
        readoutRest(figures, shapes, spacing)
      }
    }
  }

  /// The readout's open, high, low and close, `spacing` apart.
  private static func readoutPrices(_ figures: ReadoutFigures, _ shapes: ReadoutShapes, _ spacing: CGFloat) -> some View {
    HStack(spacing: spacing) {
      readoutFigure(ChartText.readoutOpen, figures.open, shapes.price)
      readoutFigure(ChartText.readoutHigh, figures.high, shapes.price)
      readoutFigure(ChartText.readoutLow, figures.low, shapes.price)
      readoutFigure(ChartText.readoutClose, figures.close, shapes.price)
    }
  }

  /// The readout's volume and change, `spacing` apart.
  private static func readoutRest(_ figures: ReadoutFigures, _ shapes: ReadoutShapes, _ spacing: CGFloat) -> some View {
    HStack(spacing: spacing) {
      readoutFigure(ChartText.readoutVolume, figures.volume, shapes.volume)
      if let change = figures.change {
        SteadyFigure(change, shapes: shapes.change)
          .foregroundStyle(figures.changeColour)
      }
    }
  }

  /// One readout figure: its letter, then the value in its steady slot.
  private static func readoutFigure(_ name: LocalizedStringResource, _ value: String, _ shapes: [String]) -> some View {
    HStack(spacing: Tokens.Space.xs) {
      Text(name)
      SteadyFigure(value, shapes: shapes)
    }
  }

  /// The chart's caption on one line while no candle is read (mockup IOSChart): how to move and
  /// read the chart, shorter where the whole does not fit across. The range and interval are on
  /// their own controls. The loading chart lays its line out with it.
  static var caption: some View {
    ViewThatFits(in: .horizontal) {
      Text(ChartText.caption).fixedSize()
      Text(ChartText.captionShort).fixedSize()
    }
  }

  // MARK: geometry

  /// The drawn time from the first candle's start to the last one's end, or on today's Day chart
  /// to the extended close, the rest of the day kept empty (mockup v113).
  /// A replay leaves the window's free room after its newest candle (`ChartViewport.room`), and
  /// with fewer candles than the window holds the rest of it, empty.
  private var timeDomain: ClosedRange<Date> {
    let drawn = Self.timeDomain(series, times)
    guard replaySlots != nil else { return drawn }
    return drawn.lowerBound...max(
      drawn.upperBound.addingTimeInterval(window * viewport.room), drawn.lowerBound.addingTimeInterval(window))
  }

  /// `timeDomain` of `series` with `times`. The reserved rest of today is `times`' only while
  /// `times` were made for these candles (the same first candle): times of another day's candles
  /// end before these begin, a range that cannot be drawn.
  static func timeDomain(_ series: ChartSeries, _ times: ChartTimes) -> ClosedRange<Date> {
    guard let first = series.candles.first, let last = series.candles.last else { return Date.now...Date.now }
    let reserved = times.origin == first.start ? times.reservedEnd : nil
    return first.start...max(reserved ?? last.end, last.end)
  }

  /// Seconds of the day on screen.
  private var window: TimeInterval { viewport.window(series) }

  /// Every pane's scrolling, its plot on `plot`.
  private func scrolling(on plot: Color = .clear) -> Scrolling {
    Scrolling(window: window, domain: timeDomain, still: turning ? shownStretch : nil, plot: plot, scroll: $viewport.scroll)
  }

  /// The stretch of time on screen.
  private var shownStretch: ClosedRange<Date> {
    let start = max(viewport.scroll, timeDomain.lowerBound)
    return start...start.addingTimeInterval(window)
  }

  /// VWAP is a session's line: drawn on intraday candles only.
  private var showsVWAP: Bool { lines.vwap && series.timeframe.isIntraday }

  private var selectedCandle: Candle? { selected.flatMap(candle(at:)) }

  private func candle(at time: Date) -> Candle? {
    series.candles.first { $0.start <= time && time < $0.end }
  }

  /// Indices of the candles on screen; all of them when none is.
  private var visibleIndices: Range<Int> {
    let end = viewport.scroll.addingTimeInterval(window)
    guard let first = series.candles.firstIndex(where: { $0.end > viewport.scroll }),
      let last = series.candles.lastIndex(where: { $0.start < end }), first <= last else {
      return series.candles.indices
    }
    return first..<(last + 1)
  }

  /// Whether the stretch on screen closed at or above where it opened.
  private var visibleTrendUp: Bool {
    let shown = visibleIndices
    guard let first = shown.first, let last = shown.last else { return true }
    return series.candles[last].close >= series.candles[first].open
  }

  /// Prices of the candles on screen, the open position's entry and stop and every line drawn
  /// over them (Bollinger bands, moving averages, VWAP, EMAs), so no line runs off the plot, with
  /// a little room above and below and room under them for the volume bars.
  private var priceScale: PriceScale {
    let shown = visibleIndices
    let prices = drawnCandles
    let candles = prices[shown]
    var drawn: [[Double?]] = []
    if lines.bollinger {
      drawn += [studies.bollinger.map { $0?.lower }, studies.bollinger.map { $0?.upper }]
    }
    if lines.movingAverages { drawn += studies.movingAverages }
    if showsVWAP { drawn.append(series.vwap) }
    if lines.fastEMA { drawn.append(series.fastEMA) }
    if lines.slowEMA { drawn.append(series.slowEMA) }
    drawn += compared.map(\.prices)
    let levels = [shownPosition?.entryPrice.value, shownPosition?.stop].compactMap { $0.map(ChartFormat.double) }
    let span = ChartPriceSpan.bounds(of: prices, shown: shown, lines: drawn, levels: levels)
    let low = span?.lowerBound ?? 0
    let high = span?.upperBound ?? 1
    let pad = max(high - low, high * Tokens.Chart.pricePadding) * Tokens.Chart.pricePadding
    let volumeHeight = lines.volume ? (high - low + pad + pad) * Tokens.Chart.volumeShare : 0
    let bottom = low - pad - volumeHeight
    return PriceScale(
      domain: bottom...(high + pad), volumeBase: bottom, volumeHeight: volumeHeight,
      volumeCeiling: candles.map(\.volume).max() ?? 0)
  }

  /// Where `candle` stands in the plot, in points from its top left: its body's left and right,
  /// and the prices of its high, open, close and low.
  private func growthFrame(_ candle: Candle, _ proxy: ChartProxy) -> GrowingCandle.Frame? {
    guard let left = proxy.position(forX: bodyStart(candle)), let right = proxy.position(forX: bodyEnd(candle)),
      let high = proxy.position(forY: candle.high), let low = proxy.position(forY: candle.low),
      let open = proxy.position(forY: candle.open), let close = proxy.position(forY: candle.close) else { return nil }
    return GrowingCandle.Frame(left: left, right: right, high: high, open: open, close: close, low: low)
  }

  /// Where the candles stand in the visible part of the plot, which begins `across` points after the
  /// plot itself, for the drawings; nil without candles.
  private func plane(_ proxy: ChartProxy, _ scale: PriceScale, across: CGFloat, size: CGSize) -> ChartPlane? {
    let shown = visibleIndices.lowerBound
    guard series.candles.indices.contains(shown), times.realCandles.count == series.candles.count else { return nil }
    let candle = series.candles[shown]
    guard let start = proxy.position(forX: candle.start), let end = proxy.position(forX: candle.end) else { return nil }
    let step = Double(end - start)
    let middle = Double(across + (start + end) / 2)
    return ChartPlane(candles: times.realCandles, origin: middle - Double(shown) * step, step: step,
      prices: scale.domain, size: size)
  }

  /// The candles as the chosen type draws them (Heikin Ashi's own, else the candles), which also
  /// set the price scale and the high and low labels.
  private var drawnCandles: [Candle] {
    lines.kind.drawn(series.candles)
  }

  private func middle(_ candle: Candle) -> Date {
    candle.start.addingTimeInterval(series.timeframe.seconds / 2)
  }

  private func bodyStart(_ candle: Candle) -> Date {
    candle.start.addingTimeInterval(series.timeframe.seconds * (1 - Self.bodyShare) / 2)
  }

  private func bodyEnd(_ candle: Candle) -> Date {
    candle.end.addingTimeInterval(-series.timeframe.seconds * (1 - Self.bodyShare) / 2)
  }
}

/// The price pane's value range and where its volume bars sit.
/// A new minute bar growing up from its low to its full height once, over the chart where its
/// mark will be (the board's `grow`: scale from nothing, fading in, `Motion.standard`); then it
/// calls `done` and the chart draws the bar itself.
private struct GrowingCandle: View {
  /// The candle's place in the plot, in points.
  struct Frame {
    let left: CGFloat
    let right: CGFloat
    let high: CGFloat
    let open: CGFloat
    let close: CGFloat
    let low: CGFloat
  }

  @State private var grown = false
  let candle: Candle
  let frame: Frame
  let done: () -> Void

  var body: some View {
    let colour = candle.isUp ? Palette.candleUp : Palette.candleDown
    let middle = (frame.left + frame.right) / 2
    let top = min(frame.open, frame.close)
    let isGrown = grown
    ZStack(alignment: .topLeading) {
      Rectangle()
        .fill(colour)
        .frame(width: Tokens.Stroke.thin, height: max(frame.low - frame.high, Tokens.Stroke.thin))
        .offset(x: middle - Tokens.Stroke.thin / 2, y: frame.high)
      Rectangle()
        .fill(colour)
        .frame(width: frame.right - frame.left, height: max(abs(frame.close - frame.open), Tokens.Stroke.regular))
        .offset(x: frame.left, y: top)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    // Drawn as a scale, not in layout: Core Animation plays it.
    .visualEffect { effect, proxy in
      effect
        .scaleEffect(x: 1, y: isGrown ? 1 : PopIn.hiddenScale,
          anchor: UnitPoint(x: middle / max(proxy.size.width, 1), y: frame.low / max(proxy.size.height, 1)))
        .opacity(isGrown ? 1 : 0)
    }
    .onAppear {
      withAnimation(Tokens.Motion.standard) { grown = true } completion: { done() }
    }
  }
}

/// Two charts are the same when they draw the same thing. The Chart tab's body runs on every status
/// read, and a chart holding closures always looks changed to SwiftUI: every candle, line and pane
/// was built again with nothing changed. `readoutShapes` follow from the candles of `series`; of
/// the buttons only whether they are there is drawn. `HeldChart` applies it.
extension CandleChart: @MainActor Equatable {
  static func == (lhs: CandleChart, rhs: CandleChart) -> Bool {
    lhs.series == rhs.series && lhs.times == rhs.times && lhs.studies == rhs.studies && lhs.atr == rhs.atr
      && lhs.trades == rhs.trades && lhs.position == rhs.position && lhs.events == rhs.events
      && lhs.lines == rhs.lines && lhs.livePrice == rhs.livePrice && lhs.viewport == rhs.viewport
      && lhs.replaySlots == rhs.replaySlots && lhs.growsBars == rhs.growsBars && lhs.drawings === rhs.drawings
      && lhs.comparison == rhs.comparison && lhs.link === rhs.link && lhs.half == rhs.half
      && lhs.closesAt == rhs.closesAt && lhs.botClockOffset == rhs.botClockOffset
      && lhs.heights == rhs.heights && lhs.framed == rhs.framed && lhs.chartWidth == rhs.chartWidth
      && (lhs.expand == nil) == (rhs.expand == nil) && (lhs.closePane == nil) == (rhs.closePane == nil)
  }
}

/// The candle chart, redrawn only when what it draws changes, and not at all behind another tab.
/// The tab view keeps the Chart tab built, and a new price, bar or trade drew the whole chart there
/// too, a stall in the scroll of the tab in front. Hidden, it keeps the chart it was left with;
/// shown again, it draws once what changed meanwhile.
struct HeldChart: View {
  let chart: CandleChart
  /// The Chart tab is in front.
  let shown: Bool
  /// The chart as the tab was left; nil while it is in front.
  @State private var held: CandleChart?

  var body: some View {
    Self.drawn(chart, held: held, shown: shown)
      .equatable()
      .onChange(of: shown, initial: true) { _, now in held = Self.kept(chart, shown: now) }
  }

  /// The chart on screen: the newest in front, behind another tab the one the tab was left with.
  static func drawn(_ chart: CandleChart, held: CandleChart?, shown: Bool) -> CandleChart {
    shown ? chart : held ?? chart
  }

  /// What is kept when the tab comes to the front (nothing) or leaves it (the chart of that moment).
  static func kept(_ chart: CandleChart, shown: Bool) -> CandleChart? { shown ? nil : chart }
}

/// What tells a new bar from another chart: the interval, the first candle and the newest one.
private struct GrowthKey: Equatable {
  let timeframe: Timeframe
  let first: Date?
  let last: Date?
}

/// The candle this chart points at, with the crosshair it is reported to: one just shared is told too.
private struct PointedKey: Equatable {
  let candle: Date?
  let link: ObjectIdentifier?
}

struct PriceScale {
  let domain: ClosedRange<Double>
  /// Price at the bottom of the volume bars.
  let volumeBase: Double
  /// Price range the tallest volume bar on screen spans.
  let volumeHeight: Double
  /// Largest volume on screen.
  let volumeCeiling: Double

  /// Price at the top of a bar of `volume`.
  func volumeTop(_ volume: Double) -> Double {
    guard volumeCeiling > 0 else { return volumeBase }
    return volumeBase + volume / volumeCeiling * volumeHeight
  }
}

/// A study pane's axes: no time axis (the price pane has it), a value scale on the right as wide
/// as the price scale so every pane's candles line up.
private struct PaneAxes: ViewModifier {
  /// Which values the scale labels.
  enum Marks {
    case automatic(desiredCount: Int)
    case values([Double])
  }

  let marks: Marks
  /// How a value on the scale is written.
  var format: (Double) -> String = Money.value
  @ScaledMetric(relativeTo: .caption2) private var axisWidth = CandleChart.axisLabelWidth

  func body(content: Content) -> some View {
    content
      .chartXAxis(.hidden)
      .chartYAxis {
        switch marks {
        case .automatic(let count):
          AxisMarks(position: .trailing, values: .automatic(desiredCount: count)) { value in label(value) }
        case .values(let values):
          AxisMarks(position: .trailing, values: values) { value in label(value) }
        }
      }
  }

  @AxisMarkBuilder
  private func label(_ value: AxisValue) -> some AxisMark {
    AxisGridLine(stroke: StrokeStyle(lineWidth: Tokens.Stroke.hairline))
      .foregroundStyle(Palette.separator)
    AxisValueLabel {
      Text(value.as(Double.self).map(format) ?? String())
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
        .frame(width: axisWidth, alignment: .leading)
    }
  }
}

/// An extended-hours band at drawn times, with its caption.
private struct SessionBand: Identifiable {
  let start: Date
  let end: Date
  let caption: String?

  var id: Date { start }
}

/// Names of the plotted values, read by VoiceOver; built once, not for every mark.
private enum Plot {
  static let time = String(localized: ChartText.axisTime)
  static let price = String(localized: ChartText.axisPrice)
  static let line = String(localized: ChartText.axisLine)
  static let value = String(localized: ChartText.axisValue)
  static let volume = String(localized: ChartText.volume)
  static let entry = String(localized: ChartText.entry)
  static let stop = String(localized: ChartText.stop)
  static let exit = String(localized: ChartText.exit)
  static let atr = String(localized: ChartText.atr(Indicators.atrPeriod))
}

/// Both panes scroll together through the day and show the same stretch of time.
private struct Scrolling: ViewModifier {
  let window: TimeInterval
  /// The whole day's time, the same on every pane, so a pane whose line starts later (ATR)
  /// still lines up under the candles.
  let domain: ClosedRange<Date>
  /// The stretch to show without scrolling, while the phone turns: a scrolling chart drawn in the
  /// turn slides from its start to its place with it, and shows no candle until then.
  let still: ClosedRange<Date>?
  /// The plot's colour.
  let plot: Color
  @Binding var scroll: Date

  func body(content: Content) -> some View {
    if let still {
      content
        .chartXScale(domain: still)
        .chartPlotStyle { $0.background(plot).clipped() }
    } else {
      content
        .chartXScale(domain: domain)
        .chartScrollableAxes(.horizontal)
        .chartXVisibleDomain(length: window)
        .chartScrollPosition(x: $scroll)
        .chartPlotStyle { $0.background(plot) }
    }
  }
}

/// Number and date formats of the Chart tab. Times are New York times, as the bot's sessions are.
enum ChartFormat {
  /// Shown where a value is missing.
  static let missing = Format.missing
  /// Between the parts of a check: measured, operator, threshold.
  static let space = " "
  /// Between a candle's time and its part of the day in the readout ("19:50 · after").
  static let separator = " · "
  /// 24-hour New York time of a bar ("14:05"): `.twoDigits(amPM: .omitted)` would drop the AM/PM
  /// of a 12-hour locale and show 02:05.
  static let time = Date.VerbatimFormatStyle(
    format: "\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
    timeZone: WireDate.newYork.timeZone, calendar: WireDate.newYork)
  static let day = newYork(Date.FormatStyle.dateTime.weekday(.abbreviated).month(.abbreviated).day())
  /// Dates of a chart beyond one day, in New York and the person's language: "Fri 13" (a
  /// session), "Nov 9" (a week), "Nov 2026" (a monthly candle), "Nov" and "2026" on a long axis.
  static let sessionDay = newYork(Date.FormatStyle.dateTime.weekday(.abbreviated).day())
  static let monthDay = newYork(Date.FormatStyle.dateTime.month(.abbreviated).day())
  static let monthYear = newYork(Date.FormatStyle.dateTime.month(.abbreviated).year())
  static let month = newYork(Date.FormatStyle.dateTime.month(.abbreviated))
  static let year = newYork(Date.FormatStyle.dateTime.year())

  private static func newYork(_ style: Date.FormatStyle) -> Date.FormatStyle {
    var style = style
    style.timeZone = WireDate.newYork.timeZone
    return style
  }

  /// A wire decimal as a number to draw.
  static func double(_ value: DecimalString) -> Double { double(value.value) }
  static func double(_ value: Decimal) -> Double { NSDecimalNumber(decimal: value).doubleValue }

  static func title(_ timeframe: Timeframe) -> LocalizedStringResource {
    switch timeframe {
    case .m1: ChartText.m1
    case .m5: ChartText.m5
    case .m30: ChartText.m30
    case .h1: ChartText.h1
    case .d1: ChartText.d1
    case .w1: ChartText.w1
    case .mo1: ChartText.mo1
    case .q1: ChartText.q1
    }
  }
}

/// An entry or exit mark: its arrow on a circle of its colour.
struct TradeMarkerFace: View {
  let image: Image
  let colour: Color

  var body: some View {
    arrow
      .foregroundStyle(Palette.onAccent)
      .frame(width: CandleChart.markerSide, height: CandleChart.markerSide)
      .background(colour, in: Circle())
  }

  /// The circle keeps its side at every text size, as the candles do: so does the arrow in it.
  var arrow: some View {
    image
      .font(Tokens.Typography.chevron)
      .dynamicTypeSize(.large)
  }
}

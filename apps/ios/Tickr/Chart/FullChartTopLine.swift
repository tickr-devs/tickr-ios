import SwiftUI
import TickrDesign
import TickrKit

/// Heights of the chart's panes, in points: the standard ones unless fitted to the screen.
struct PaneHeights: Equatable {
  /// The price pane's standard height.
  static let standardPrice: CGFloat = 300
  /// Each study pane's standard height.
  static let standardPane: CGFloat = 72

  var price = Self.standardPrice
  var pane = Self.standardPane

  /// Height a study pane needs for its names and two labels on its scale.
  static let roomyPane: CGFloat = 56
  /// The study panes are too low for their names above the lines and two labels on the scale.
  var isSmall: Bool { pane < Self.roomyPane }

  /// The price pane and `panes` study panes together.
  func total(panes: Int) -> CGFloat { price + pane * CGFloat(panes) }
}

/// The whole-screen chart's sizes from the screen's.
enum FullChartFit {
  /// Most of the panes' room the study panes take together: the price keeps the rest.
  static let paneShare = 0.4
  /// Least room the panes are fitted to, in points: a turn may offer none on its way, and the
  /// price scale divides by its pane's height.
  static let leastRoom: CGFloat = 1
  /// The side column opens by itself on a screen at least this long, in points: every iPhone but
  /// a folded Duo and the smallest, where it would take a third of the chart.
  static let sideLength: CGFloat = 700
  /// More than the tab slides while the phone turns (the upright screen's top safe area), in points.
  static let turnSlide: CGFloat = 200

  /// The heights of the price pane and `panes` study panes that together fill `room`, never more.
  static func heights(room: CGFloat, panes: Int) -> PaneHeights {
    let room = max(leastRoom, room)
    guard panes > 0 else { return PaneHeights(price: room) }
    let pane = min(PaneHeights.standardPane, (room * paneShare / CGFloat(panes)).rounded(.down))
    return PaneHeights(price: room - pane * CGFloat(panes), pane: pane)
  }

  /// Whether the side column is open on a screen `screenLength` points long until the person
  /// chooses.
  static func opensSide(screenLength: CGFloat) -> Bool { screenLength >= sideLength }
}

/// The whole-screen chart's top line on the iPhone: the ×, the symbol with its price (a tap opens
/// the day's symbols), the shown candles' figures and the live mark.
struct FullChartTopLine: View {
  @Environment(AppModel.self) private var app
  @Environment(\.readFailureContext) private var readContext
  @State private var choosing = false
  let chart: ChartModel
  let url: URL?
  let close: @MainActor () -> Void

  var body: some View {
    FullChartBar(
      symbol: chart.symbol,
      stats: FullChartStats(candles: chart.drawnCandles ?? [], previousClose: chart.previousClose, quote: chart.quote),
      choosing: $choosing, close: close
    ) {
      ChartQuote(chart: chart, figure: Tokens.Typography.calloutMono.bold())
    } symbols: { popover in
      FullChartSymbolList(symbols: chart.symbols, selected: chart.symbol, open: Set(chart.openSymbols),
        popover: popover, pick: { symbol in
        if let url { Task { await chart.show(symbol: symbol, from: url) } }
      }, close: { choosing = false })
    } status: {
      HStack(spacing: Tokens.Space.s) {
        // The link's state stands here, never over the chart, which is fitted to the height.
        ConnectionPrompt()
        BotDownPill(saysDetail: false)
        // Never "Live" while the link to the bot is down: the price then stands still.
        // Nor while no candle is drawn or the bot is stopped or silent: nothing on screen is live then.
        // An alarm takes its place.
        if chart.replay.isOpen {
          ChartReplayMark(chart: chart, url: url)
        } else if chart.isToday, chart.barsAreLive, !app.pricesStand, !app.alarmsEverywhere,
          readContext?.connectionDown != true {
          FullChartLive(event: chart.series?.candles.last?.start, botClockOffset: app.botClockOffset)
        }
        if app.connection.showsDemo { EnvironmentBadge.demoDay }
      }
    }
    .padding(.horizontal, Tokens.Space.s)
    .overlay(alignment: .bottom) { FullChartRule() }
  }
}

/// "● Live" while the shown day is today: one pulse per new minute bar of the shown symbol (a
/// real read), still in between.
struct ChartLiveMark: View {
  let chart: ChartModel

  var body: some View {
    HStack(spacing: Tokens.Space.xs) {
      PulseDot(Palette.accent, size: Tokens.Size.dotSmall, event: chart.series?.candles.last?.start)
      Text(ChartText.live)
    }
    .font(Tokens.Typography.annotation)
    .foregroundStyle(Palette.textTertiary)
    .fixedSize()
  }
}

/// The replayed day in the live mark's place; a tap chooses another one.
struct ChartReplayMark: View {
  let chart: ChartModel
  let url: URL?

  var body: some View {
    if let day = chart.replay.day {
      ReplayDayButton(day: day, days: chart.replayDays) { chosen in
        if let url { Task { await chart.playDay(chosen, from: url) } }
      }
    }
  }
}

/// The last price, its change and, with `saysPeriod`, the time that change covers (`ChartChange`).
struct ChartQuote: View {
  let chart: ChartModel
  /// The price's font.
  let figure: Font
  /// The words after the change; the whole-screen chart's one line has the period row under it.
  var saysPeriod = false

  var body: some View {
    if let (price, change) = chart.quoted {
      ChartFigures {
        Text(verbatim: Money.price(price))
          .font(figure)
          .contentTransition(.numericText(value: price))
        if let change {
          Text(verbatim: Percent.signed(fraction: change.fraction))
            .font(Tokens.Typography.captionMono)
        }
      }
      .foregroundStyle(Palette.result(change?.fraction ?? 0))
      .accessibilityElement(children: .combine)
      // At the largest text sizes the words take their own line (`RowStack`).
      if saysPeriod { ChartQuotePeriod(chart: chart) }
    } else {
      // The price and change in their own fonts, as skeleton: the same height and place.
      ChartFigures {
        Text(verbatim: Money.price(SkeletonSample.price))
          .font(figure)
          .skeleton(true, .value)
        Text(verbatim: Percent.signed(fraction: SkeletonSample.change))
          .font(Tokens.Typography.captionMono)
          .skeleton(true)
      }
      .opacity(chart.nothingToReplay ? 0 : 1)
      if saysPeriod {
        ChartPeriodWords(words: ChartChange.todayWords)
          .skeleton(true)
          .opacity(chart.nothingToReplay ? 0 : 1)
      }
    }
  }
}

/// The price and its change in one row; at the accessibility text sizes the change goes under the
/// price where both are wider than the page ("123.45 −12.34%").
struct ChartFigures<Figures: View>: View {
  @ViewBuilder let figures: Figures
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let row = HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) { figures }.fixedSize()
    if typeSize.isAccessibilitySize {
      ViewThatFits(in: .horizontal) {
        row
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) { figures }.fixedSize()
      }
    } else {
      row
    }
  }
}

/// The time the change beside the price covers ("today", "since Jun 22").
struct ChartQuotePeriod: View {
  let chart: ChartModel

  var body: some View {
    if let change = chart.quoted?.change {
      ChartPeriodWords(words: change.words())
        .foregroundStyle(Palette.textTertiary)
    }
  }
}

/// A change's period in words: on one line, and wrapped at the accessibility text sizes, where the
/// longest ("desde el 1 dic 2025") may be wider than the page.
struct ChartPeriodWords: View {
  let words: LocalizedStringResource
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    Text(words)
      .font(Tokens.Typography.caption)
      .fixedSize(horizontal: !typeSize.isAccessibilitySize, vertical: true)
  }
}

extension ChartModel {
  /// The replayed day has nothing to draw: its figures stay out instead of standing as skeleton
  /// for good.
  var nothingToReplay: Bool {
    switch replay.phase {
    case .failed, .empty: true
    case .closed, .loading, .open: false
    }
  }

  /// The last price and its change; nil while no candle is drawn.
  fileprivate var quoted: (price: Double, change: ChartChange?)? {
    guard let candles = drawnCandles, let first = candles.first, let last = candles.last else { return nil }
    let price = headerPrice(close: last.close)
    let day = range == .oneDay
      ? DayChange.fraction(price: Money.decimal(price), previousClose: previousClose) : nil
    return (price, ChartChange(price: price, first: first, day: day, oneDay: range == .oneDay))
  }
}

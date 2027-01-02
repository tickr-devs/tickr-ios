import SwiftUI
import TickrKit

/// The day, the result and the rules side by side: which part of the Backtest is on screen.
public struct BacktestPartSwitch: View {
  let model: BacktestModel
  let fit: Bool

  /// `fit`: as wide as its words instead of the width it is offered.
  public init(model: BacktestModel, fit: Bool) {
    self.model = model
    self.fit = fit
  }

  public var body: some View {
    SegmentSwitch(options: BacktestModel.Part.allCases.map { ($0, Text(Self.name($0))) },
      selection: Binding(get: { model.part }, set: { model.part = $0 }), fit: fit, identifier: BacktestID.part)
  }

  static func name(_ part: BacktestModel.Part) -> LocalizedStringResource {
    switch part {
    case .day: BacktestText.day
    case .result: BacktestText.result
    case .rules: BacktestText.rulesPart
    }
  }
}

/// The chosen days; a press opens the calendar.
public struct BacktestPeriodButton: View {
  let model: BacktestModel
  @State private var choosing = false

  /// Before the days.
  static let symbol = "calendar"

  public init(model: BacktestModel) {
    self.model = model
  }

  public var body: some View {
    if let first = model.first, let last = model.last {
      Button { choosing = true } label: {
        HStack(spacing: Tokens.Space.s) {
          Image(systemName: Self.symbol)
          Text(verbatim: BacktestFigures.period(first, last)).font(Tokens.Typography.callout.weight(.semibold))
        }
      }
      .buttonStyle(.chip(selected: false))
      .accessibilityLabel(Text(BacktestText.chooseDays))
      .accessibilityValue(Text(verbatim: BacktestFigures.period(first, last)))
      .accessibilityIdentifier(BacktestID.period)
      .choicePanel(isPresented: $choosing) { popover in
        ChoicePanel(title: BacktestText.chooseDays, popover: popover) { choosing = false } content: {
          BacktestCalendar(model: model) { choosing = false }
        }
      }
    }
  }
}

/// Opens the chat with the AI.
public struct BacktestAskButton: View {
  let chat: BacktestChat

  public init(chat: BacktestChat) {
    self.chat = chat
  }

  public var body: some View {
    Button { chat.shown = true } label: {
      Label { Text(BacktestText.askAI) } icon: { Image(systemName: BacktestAiPanel.symbol) }
    }
    .buttonStyle(.action(size: .compact, tone: .highlight))
    .accessibilityIdentifier(BacktestID.askAi)
  }
}

/// The Backtest's `content` once the bot said what there is to try; before that what is being read,
/// what failed, or why there is nothing.
public struct BacktestGate<Content: View>: View {
  let model: BacktestModel
  /// The app plays its demo day, which holds no other past day.
  let demo: Bool
  let content: Content

  public init(model: BacktestModel, demo: Bool, @ViewBuilder content: () -> Content) {
    self.model = model
    self.demo = demo
    self.content = content()
  }

  public var body: some View {
    if demo {
      nothing(BacktestText.notInDemo, BacktestText.notInDemoWhy)
    } else if let catalog = model.catalog {
      if catalog.days.isEmpty {
        nothing(BacktestText.noHistory, BacktestText.noHistoryWhy)
      } else {
        content
      }
    } else if let failure = model.catalogFailure {
      ReadFailureNote(BacktestText.catalogFailed, detail: failure, standsAlone: true)
    } else {
      Skeleton(BacktestText.title) {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          SkeletonTiles(Tokens.Loading.tiles)
          SkeletonLines(Tokens.Loading.lines)
        }
      }
      .padding(Tokens.Space.l)
      .tickrCard()
    }
  }

  private func nothing(_ title: LocalizedStringResource, _ why: LocalizedStringResource) -> some View {
    EmptyState(Text(title), detail: Text(why))
      .frame(maxWidth: .infinity)
      .padding(Tokens.Space.l)
      .tickrCard()
  }
}

/// The chosen stock's chart with its trade under it, what is being read, or why there is no chart.
public struct BacktestStockView: View {
  let model: BacktestModel
  let wide: Bool

  public init(model: BacktestModel, wide: Bool) {
    self.model = model
    self.wide = wide
  }

  public var body: some View {
    if let shown = model.chart, let rules = used {
      let chart = binding(shown)
      if wide {
        // The chart gives way first; where even its least height leaves no room, both scroll.
        ViewThatFits(in: .vertical) {
          cards(chart, rules)
          ScrollView { cards(chart, rules) }.scrollEdgeHints()
        }
      } else {
        cards(chart, rules)
      }
    } else if let failure = model.chartFailure {
      ReadFailureNote(BacktestText.chartFailed, detail: failure, standsAlone: true)
        .frame(maxWidth: .infinity, maxHeight: wide ? .infinity : nil, alignment: .top)
    } else {
      Skeleton(nil) { SkeletonBlock(.fill) }
        .frame(maxWidth: .infinity, minHeight: Tokens.Backtest.plotHeight, maxHeight: wide ? .infinity : nil)
    }
  }

  /// The chart to read and to change. Its cards are asked once more while another stock takes its
  /// place: they then read the one they were built with, and change nothing.
  private func binding(_ shown: BacktestChart) -> Binding<BacktestChart> {
    Binding(get: { model.chart ?? shown }, set: { if model.chart != nil { model.chart = $0 } })
  }

  private func cards(_ chart: Binding<BacktestChart>, _ rules: BacktestRules) -> some View {
    VStack(spacing: Tokens.Space.m) {
      BacktestChartCard(chart: chart, wide: wide, averages: rules.usesAverages)
      BacktestTradeCard(chart: chart, rules: rules, limits: model.catalog?.limits ?? [], wide: wide)
    }
  }

  /// The rules the day was calculated with; before a run, those on screen.
  private var used: BacktestRules? { model.run?.rules.map(BacktestRules.init) ?? model.rules }
}

import SwiftUI
import TickrDesign
import TickrKit

/// The Lab tab: rules of trading tried on past days. Its three parts share the chosen set of rules
/// and days: one day with its stocks, the money of all of them, and the rules themselves. A stock's
/// chart and the Model lab are pushed on it.
struct BacktestView: View {
  @Environment(AppModel.self) private var model
  @State private var backtest = Container.shared.backtest()
  @State private var chat = Container.shared.backtestChat()
  @State private var places = Container.shared.openPlaces()
  @State private var stockShown = false

  private var demo: Bool { model.connection.showsDemo }

  var body: some View {
    Screen(BacktestText.title, tab: .lab) {
      Button { places.labShown = true } label: {
        HStack(spacing: Tokens.Space.xs) {
          Text(L10n.Lab.title)
          Image(systemName: Symbols.next).font(Tokens.Typography.chevron)
        }
        .font(Tokens.Typography.callout.weight(.semibold))
        .foregroundStyle(Palette.infoText)
        .touchTarget()
      }
      .accessibilityIdentifier(AccessibilityID.modelLab)
    } content: {
      BacktestGate(model: backtest, demo: demo) {
        BacktestPartSwitch(model: backtest, fit: false)
        ViewThatFits(in: .horizontal) {
          HStack(spacing: Tokens.Space.s) { controls }
          VStack(alignment: .leading, spacing: Tokens.Space.s) { controls }
        }
        if backtest.part != .rules || backtest.sets.count > 1 { BacktestSetChips(model: backtest) }
        BacktestProgress(model: backtest)
        part
      }
    }
    .navigationDestination(isPresented: $stockShown) { BacktestStockScreen(backtest: backtest, chat: chat) }
    .sheet(isPresented: Bindable(chat).shown) {
      BacktestAiPanel(chat: chat, covers: true)
        .sheetFitsContent()
        .presentationSurface()
    }
    .onChange(of: backtest.part) { _, part in
      // Proposed rules opened from a stock's chart show their result, which is on this screen.
      if part != .day { stockShown = false }
    }
    .navigationDestination(isPresented: labShown) { LabView() }
    .task(id: model.connection.url) {
      guard let url = model.connection.url, !demo else { return }
      backtest.width = .narrow
      await backtest.open(url) { Container.shared.apiClient(model.connection.endpoint(for: url)) }
    }
    .onChange(of: model.selectedTab == .lab) { _, shown in
      if !shown { backtest.chart?.player.pause() }
    }
    .refreshable {
      guard let url = model.connection.url, !demo else { return }
      await backtest.open(url) { Container.shared.apiClient(model.connection.endpoint(for: url)) }
    }
  }

  @ViewBuilder private var controls: some View {
    BacktestPeriodButton(model: backtest)
    Spacer(minLength: .zero)
    BacktestAskButton(chat: chat)
  }

  @ViewBuilder private var part: some View {
    switch backtest.part {
    case .day:
      BacktestDayStrip(model: backtest)
      BacktestStockList(model: backtest, wide: false) { symbol in
        backtest.choose(symbol: symbol)
        stockShown = true
      }
    case .result:
      BacktestResult(model: backtest, wide: false) { trade in
        backtest.open(trade)
        stockShown = true
      }
    case .rules:
      BacktestRulesEditor(model: backtest, wide: false)
    }
  }

  /// The Model lab pushed here, kept across the layouts: the Mac screens show it as their section.
  private var labShown: Binding<Bool> {
    Binding(get: { places.labShown }, set: { if $0 || places.isShown(.phone) { places.labShown = $0 } })
  }
}

/// One stock's past day on the iPhone: its chart with what the rules did, and the trade under it.
private struct BacktestStockScreen: View {
  let backtest: BacktestModel
  let chat: BacktestChat

  var body: some View {
    // The card says the symbol; the bar only the way back to its day.
    Screen(LocalizedStringResource(stringLiteral: backtest.symbol ?? Format.missing),
      back: backtest.day.map { LocalizedStringResource(stringLiteral: DayText.day($0)) }) {
      BacktestAskButton(chat: chat)
    } content: {
      BacktestStockView(model: backtest, wide: false)
    }
    .namedByContent()
    .onDisappear { backtest.chart?.player.pause() }
  }
}

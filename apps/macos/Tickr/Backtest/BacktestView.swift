import SwiftUI
import TickrDesign
import TickrKit

/// Backtest: rules of trading tried on past days. Its three parts share the chosen set of rules and
/// days: one day with its stocks and their charts, the money of all of them, and the rules themselves.
struct BacktestView: View {
  @Environment(AppModel.self) private var model
  @State private var backtest = Container.shared.backtest()

  /// Width of the day's list of stocks and of the list of sets, in points (the design's).
  static let stocksWidth: CGFloat = 280
  static let setsWidth: CGFloat = 254

  /// Least height of the screen, in points: the day's strip and some of its chart, which scrolls.
  static let leastHeight: CGFloat = 480

  private var demo: Bool { DemoDay.isDemo(model.baseURL) }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      header
      BacktestGate(model: backtest, demo: demo) {
        if backtest.part != .rules { sets }
        BacktestProgress(model: backtest)
        part
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .padding(Tokens.Space.l)
    .task(id: model.endpoint) {
      guard !demo else { return }
      backtest.width = .wide
      await backtest.open(model.baseURL) { Container.shared.apiClient(model.endpoint) }
    }
    .onDisappear { backtest.leave() }
  }

  private var header: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Space.m) {
        title
        controls
      }
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        title
        HStack(spacing: Tokens.Space.m) { controls }
      }
    }
  }

  private var title: some View {
    Text(BacktestText.title)
      .font(Tokens.Typography.heading)
      .foregroundStyle(Palette.textPrimary)
      .accessibilityAddTraits(.isHeader)
  }

  @ViewBuilder private var controls: some View {
    if !demo, backtest.catalog?.days.isEmpty == false {
      BacktestPartSwitch(model: backtest, fit: true)
      BacktestPeriodButton(model: backtest)
    }
  }

  private var sets: some View {
    HStack(spacing: Tokens.Space.m) {
      // The chips slide under the line of money, never over it.
      BacktestSetChips(model: backtest).clipped()
      BacktestMoneyLink(model: backtest).fixedSize()
    }
    .fixedSize(horizontal: false, vertical: true)
  }

  @ViewBuilder private var part: some View {
    switch backtest.part {
    case .day:
      BacktestDayStrip(model: backtest).clipped()
      HStack(alignment: .top, spacing: Tokens.Space.m) {
        BacktestStockList(model: backtest, wide: true) { backtest.choose(symbol: $0) }
          .frame(width: Self.stocksWidth)
        BacktestStockView(model: backtest, wide: true)
      }
      .frame(maxHeight: .infinity)
    case .result:
      ScrollView {
        BacktestResult(model: backtest, wide: true) { backtest.open($0) }
      }
      .scrollEdgeHints()
    case .rules:
      HStack(alignment: .top, spacing: Tokens.Space.m) {
        BacktestSetList(model: backtest).frame(width: Self.setsWidth)
        ScrollView {
          BacktestRulesEditor(model: backtest, wide: true)
        }
        .scrollEdgeHints()
      }
      .frame(maxHeight: .infinity)
    }
  }
}

#if DEBUG
#Preview {
  BacktestView()
    .environment(PreviewAPI.model())
    .frame(width: PreviewAPI.windowWidth, height: PreviewAPI.windowHeight)
}
#endif

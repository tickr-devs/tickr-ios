import SwiftUI
import TickrDesign
import TickrKit

/// Backtest: rules of trading tried on past days. Its three parts share the chosen set of rules and
/// days: one day with its stocks and their charts, the money of all of them, and the rules themselves.
struct BacktestView: View {
  @Environment(AppModel.self) private var model
  @State private var backtest = Container.shared.backtest()
  @State private var chat = Container.shared.backtestChat()
  /// The screen has room for the chat beside it.
  @State private var beside = true

  /// Width of the day's list of stocks and of the list of sets, in points (the design's).
  static let stocksWidth: CGFloat = 280
  static let setsWidth: CGFloat = 254

  /// Least height of the screen, in points: the day's strip and some of its chart, which scrolls.
  static let leastHeight: CGFloat = 480

  /// Least height of the chat where it opens over the screen, in points.
  static let chatHeight: CGFloat = 560

  private var demo: Bool { DemoDay.isDemo(model.baseURL) }
  /// There are past days to try rules on.
  private var usable: Bool { !demo && backtest.catalog?.days.isEmpty == false }

  var body: some View {
    HStack(spacing: Tokens.Space.m) {
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        header
        BacktestGate(model: backtest, demo: demo) {
          if backtest.part != .rules { sets }
          BacktestProgress(model: backtest)
          part
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      if chat.shown, beside, usable { panel }
    }
    .padding(Tokens.Space.l)
    .onGeometryChange(for: Bool.self) { $0.size.width >= Tokens.Backtest.chatBeside } action: { beside = $0 }
    .sheet(isPresented: Binding(get: { chat.shown && !beside && usable }, set: { if !$0, !beside { chat.shown = false } })) {
      BacktestAiPanel(chat: chat, covers: true)
        .frame(minWidth: Tokens.Backtest.chatWidth, minHeight: Self.chatHeight)
        .presentationSurface()
    }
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
    if usable {
      BacktestPartSwitch(model: backtest, fit: true)
      BacktestPeriodButton(model: backtest)
      if !chat.shown {
        Spacer(minLength: .zero)
        BacktestAskButton(chat: chat)
      }
    }
  }

  private var panel: some View {
    BacktestAiPanel(chat: chat, covers: false)
      .frame(width: Tokens.Backtest.chatWidth)
      .frame(maxHeight: .infinity)
      .tickrCard()
      .overlay {
        RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
          .strokeBorder(Palette.highlight.opacity(Tokens.Opacity.border), lineWidth: Tokens.Stroke.thin)
          .allowsHitTesting(false)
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

import SwiftUI
import TickrDesign
import TickrKit

/// Five tabs, ordered by use during a trading day. Settings live behind the gear on Home.
struct RootView: View {
  @Environment(AppModel.self) private var model
  /// The first-run tour: each tip opens the tab it shows on.
  @State private var tour = Container.shared.tour()
  /// How many times each tab was chosen: the tab view keeps its screens, so each choice replays
  /// the screen's entrance (`riseVisit`), as on its first look.
  @State private var visits: [AppTab: Int] = [:]

  /// The iPhone screens (compact width); pairing links and notices are the app root's
  /// (`AdaptiveRoot`).
  var body: some View {
    @Bindable var model = model
    // The design's own tab bar (`TickrTabBar`) sits under each tab's screen; the system bar is
    // hidden on every screen of every tab.
    GeometryReader { proxy in
      TabView(selection: $model.selectedTab) {
        ForEach(AppTab.ordered, id: \.self) { tab in
          Tab(value: tab) {
            NavigationStack { screen(tab) }
              .toolbarVisibility(.hidden, for: .tabBar)
              .environment(\.riseVisit, visits[tab, default: 0])
              .modifier(HeldWhileHidden(shown: model.selectedTab == tab))
          } label: {
            // The system bar is hidden: its label only names the tab.
            Text(tab.title)
          }
        }
      }
      .environment(\.screenBottomInset, proxy.safeAreaInsets.bottom)
      .environment(\.windowButtons, Self.windowButtons(proxy))
      .environment(\.titleInBarRow, ScreenLayout.titleInBarRow(proxy.size, insets: proxy.safeAreaInsets))
    }
    // Settings' reads live here, over the navigation stack: a screen pushed over another ends the
    // tasks of the one it covers.
    .task(id: SettingsReads(shown: model.readsSettings, bot: model.connection.url)) {
      if model.readsSettings { await model.followSettings() }
    }
    .onChange(of: model.selectedTab) { _, tab in visits[tab, default: 0] += 1 }
    .onChange(of: tour.screen, initial: true) { _, screen in
      if let screen { model.selectedTab = AppTab(screen) }
    }
    // An alarm takes the screen from the tour at once, and a first tour waits until it clears. The
    // demo day's own alarms are an example, never the bot's.
    .onChange(of: model.headline.severity == .alarm && !model.connection.showsDemo, initial: true) { _, alarm in
      tour.hold(.alarm, alarm)
    }
  }

  /// The corner an iPad window's buttons take. Only an iPad has them there: an iPhone reports its
  /// screen's round corner. The corner is measured from the window's top, the screens start under
  /// the safe area, which covers a part of it.
  private static func windowButtons(_ proxy: GeometryProxy) -> CGSize {
    guard UIDevice.current.userInterfaceIdiom == .pad else { return .zero }
    let corner = proxy.containerCornerInsets.topLeading
    return CGSize(width: corner.width, height: max(corner.height - proxy.safeAreaInsets.top, 0))
  }

  @ViewBuilder
  private func screen(_ tab: AppTab) -> some View {
    switch tab {
    case .home: HomeView()
    case .positions: PositionsView()
    case .chart: ChartTab()
    case .activity: ActivityView()
    case .lab: BacktestView()
    }
  }
}

/// What starts Settings' reads: its screens showing, or another bot.
private struct SettingsReads: Equatable {
  let shown: Bool
  let bot: URL?
}

/// A tab's screen reads the size classes and the bottom inset as they were when it was last
/// shown while another tab is in front, and the current ones again when it comes back. A hidden
/// tab is kept, and a turn of the phone changed these values for every kept tab: Home (two
/// columns in landscape) laid itself out again behind Chart on each turn, which made the turn
/// wait. Coming back, it lays out once at the size it is shown at.
private struct HeldWhileHidden: ViewModifier {
  let shown: Bool
  @Environment(\.verticalSizeClass) private var vertical
  @Environment(\.horizontalSizeClass) private var horizontal
  @Environment(\.screenBottomInset) private var bottomInset
  /// The values while the tab was last in front.
  @State private var held: Traits?

  private struct Traits: Equatable {
    var vertical: UserInterfaceSizeClass?
    var horizontal: UserInterfaceSizeClass?
    var bottomInset: CGFloat
  }

  func body(content: Content) -> some View {
    let current = Traits(vertical: vertical, horizontal: horizontal, bottomInset: bottomInset)
    let read = shown ? current : held ?? current
    content
      .environment(\.verticalSizeClass, read.vertical)
      .environment(\.horizontalSizeClass, read.horizontal)
      .environment(\.screenBottomInset, read.bottomInset)
      .onChange(of: current, initial: true) { _, new in
        if shown { held = new }
      }
      .onChange(of: shown) { _, now in
        if now { held = current }
      }
  }
}

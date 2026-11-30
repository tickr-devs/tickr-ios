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
          } label: {
            // The system bar is hidden: its label only names the tab.
            Text(tab.title)
          }
        }
      }
      .environment(\.screenBottomInset, proxy.safeAreaInsets.bottom)
    }
    .onChange(of: model.selectedTab) { _, tab in visits[tab, default: 0] += 1 }
    .onChange(of: tour.step, initial: true) { _, step in
      if let step { model.selectedTab = AppTab(step.screen) }
    }
    // An alarm takes the screen from the tour at once, and a first tour waits until it clears. The
    // demo day's own alarms are an example, never the bot's.
    .onChange(of: model.headline.severity == .alarm && !model.connection.showsDemo, initial: true) { _, alarm in
      tour.hold(.alarm, alarm)
    }
  }

  @ViewBuilder
  private func screen(_ tab: AppTab) -> some View {
    switch tab {
    case .home: HomeView()
    case .positions: PositionsView()
    case .chart: ChartTab()
    case .activity: ActivityView()
    case .lab: LabView()
    }
  }
}

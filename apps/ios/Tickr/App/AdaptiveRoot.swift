import SwiftUI
import TickrDesign
import TickrKit
import TickrScreens

/// Which screens the app shows (mockup v156): an iPad in regular width shows the Mac screens
/// (`RegularScreens`), but for the accessibility text sizes; compact width (iPad Slide Over and a
/// third of the screen) shows the iPhone screens. An iPhone in landscape can be regular width too (Pro Max) and keeps
/// its own landscape layout; only the unfolded iPhone Duo in landscape shows the Mac screens
/// (sidebar and content, the IOSDuo board). Folded, or unfolded and upright, the Duo shows the
/// iPhone screens.
///
/// The Duo is told apart by its window, both ways: wider than the folded Duo is long and taller
/// than any other iPhone is in landscape. Width alone did not do it: unfolded it is 951 points
/// wide, narrower than a Pro Max in landscape (956), but 669 tall against the Pro Max's 440.
enum ScreenLayout: Equatable {
  case compact, regular

  /// Height of the tallest iPhone that does not fold, in landscape, in points: a Pro Max's short
  /// side (440 × 956, iPhone 16 Pro Max and later). Read by `pick`.
  static let phoneLandscapeHeight: CGFloat = 440
  /// Long side of the folded iPhone Duo, in points (466 × 678 in the Simulator, 2026-11-26): its
  /// folded landscape is no wider than this. Read by `pick`.
  static let foldedDuoLength: CGFloat = 678

  /// The kept tab bar top (`tabBarTopKept`) a pushed screen's tour bar room ends at in this
  /// layout: only the iPhone screens draw a tab bar under their pushed screens; the Mac screens
  /// have none, whatever top a compact window left behind.
  func tabBarTop(kept: CGFloat?) -> CGFloat? {
    self == .compact ? kept : nil
  }

  /// The layout for a device of `idiom` in a window of `window` points, of size class `width`;
  /// the Mac screens also need a connection to show (the iPhone screens hold the pairing that
  /// makes one). At the accessibility text sizes (`largeText`) the iPhone screens show: they are
  /// built to stack and wrap for those sizes, the Mac screens' columns are not.
  static func pick(
    idiom: UIUserInterfaceIdiom, width: UserInterfaceSizeClass?, window: CGSize, configured: Bool,
    largeText: Bool = false
  ) -> ScreenLayout {
    guard width == .regular, configured, !largeText else { return .compact }
    switch idiom {
    case .pad: return .regular
    case .phone:
      let unfolded = window.width > foldedDuoLength && window.height > phoneLandscapeHeight
      return unfolded ? .regular : .compact
    default: return .compact
    }
  }

  /// Whether the system keeps a page's large title in the bar's row: on the folded Duo, told apart by the
  /// clock beside its screens in a window no longer than it is. Any other iPhone with a safe area at its
  /// side is longer and lies in landscape. `size` is the room inside the safe area.
  static func titleInBarRow(_ size: CGSize, insets: EdgeInsets) -> Bool {
    let sides = insets.leading + insets.trailing
    let length = max(size.width + sides, size.height + insets.top + insets.bottom).rounded()
    return sides > 0 && length <= foldedDuoLength
  }

  /// Whether the iPhone screens' model (`AppModel`) reads the bot: while the app is in front and
  /// its screens show. The Mac screens, their Settings included, read their own model.
  func readsAppModel(active: Bool) -> Bool {
    active && self == .compact
  }
}

/// Whether the page on screen came from the other layout (a Duo folded or unfolded, an iPad window
/// resized) and is still the one it came with: its figures then stand (`figuresStand`).
struct CarriedPage: Equatable {
  /// A page of one of the layouts: a tab of the iPhone screens, a section of the Mac's, or the Symbols
  /// screen, which takes the place of Home and of the Overview.
  enum Page: Equatable {
    case tab(AppTab)
    case section(AppSection)
    case symbols(ScreenLayout)

    /// The page in `layout`. `symbolsOpen` is told of every page: a Symbols screen left open on Home stays
    /// so behind the other tabs, where it is not on screen.
    init(_ layout: ScreenLayout, tab: AppTab, section: AppSection, symbolsOpen: Bool) {
      let home = layout == .regular ? section == .overview : tab == .home
      if home, symbolsOpen {
        self = .symbols(layout)
      } else {
        self = layout == .regular ? .section(section) : .tab(tab)
      }
    }

    var layout: ScreenLayout {
      switch self {
      case .tab: .compact
      case .section: .regular
      case .symbols(let layout): layout
      }
    }
  }

  /// The layout last on screen; nil until the window has its size, which picks the first one.
  private var shown: ScreenLayout?
  /// The page the other layout handed over, until another one opens.
  private var carried: Page?

  /// Whether `page` stands. Already true while the new layout is first built, before `opens`.
  func stands(_ page: Page) -> Bool {
    guard let shown else { return false }
    return shown != page.layout || carried == page
  }

  /// `page` is on screen in a window that has its size.
  mutating func opens(_ page: Page) {
    if let shown, shown != page.layout {
      carried = page
    } else if carried != page {
      carried = nil
    }
    shown = page.layout
  }
}

/// What one set of screens hands to the other as the layout changes (a Duo folds or unfolds, an
/// iPad window is resized), each side with its own names for it.
struct CarriedPlaces: Equatable {
  /// The iPhone screens' tab, shown day (nil: today) and symbol.
  var tab: AppTab
  var tabDay: WireDate?
  var tabSymbol: String?
  /// The Mac screens' section, shown day and chart symbol (empty: none picked yet).
  var section: AppSection
  var sectionDay: WireDate?
  var sectionSymbol: String
  /// Open in either: Settings, the Symbols screen, a closed trade.
  var settingsShown: Bool
  var symbolsTab: SymbolsTab?
  var trade: OpenPlaces.TradeKey?
  /// Risk is pushed on the iPhone's Home: the Mac screens' Risk section.
  var riskShown = false
  /// The Model lab is pushed on the iPhone's Backtest: the Mac screens' Model lab section.
  var labShown = false

  /// The same once `layout` shows: its own side set from the other's, and closed what it has no
  /// place for.
  func carried(to layout: ScreenLayout) -> CarriedPlaces {
    var next = self
    switch layout {
    case .regular:
      // Risk is pushed on Home, and only today has it. Left on Home, it gives way to the Overview.
      next.section = tab == .home && riskShown && tabDay == nil ? .risk : AppSection(tab)
      if tab == .lab, labShown { next.section = .lab }
      if let tabSymbol { next.sectionSymbol = tabSymbol }
      next.sectionDay = tabDay
      // Pushed on Home behind another tab, Settings closes rather than cover the section shown.
      if tab != .home { next.settingsShown = false }
    case .compact:
      // The iPhone's Settings is pushed on Home, alone.
      if settingsShown {
        next.section = .overview
        next.symbolsTab = nil
      }
      // A trade is open on its own screen only, never later on another visit to it.
      if next.section != .trades { next.trade = nil }
      if AppSection(tab) != next.section { next.tab = AppTab(next.section) }
      next.tabDay = sectionDay
      if !sectionSymbol.isEmpty { next.tabSymbol = sectionSymbol }
    }
    next.riskShown = next.section == .risk
    next.labShown = next.section == .lab
    return next
  }
}

/// The app's root: the iPhone screens or the Mac screens by `ScreenLayout`, with what both need
/// (pairing links, notices). Only the layout shown reads the bot, and only while the app is in
/// front: the bot never depends on the phone or the iPad.
struct AdaptiveRoot: View {
  @Environment(AppModel.self) private var model
  @Environment(\.horizontalSizeClass) private var width
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.dynamicTypeSize) private var typeSize
  /// The launch's opening (`TickrApp`): the cards wait until its wordmark flies, the Overview's own
  /// wordmark until it has landed.
  @Environment(\.risesHeld) private var risesHeld
  @Environment(\.launchMarkHeld) private var markHeld
  @State private var tour = Container.shared.tour()
  @State private var places = Container.shared.openPlaces()
  /// The window's size, which tells an unfolded iPhone Duo in landscape from a Pro Max.
  @State private var window: CGSize = .zero
  /// Where the shown tab bar starts, for the notice to float above it (`TickrTabBar`).
  @State private var tabBarTops: [AppTab: CGFloat] = [:]
  /// Where the last tab bar shown started, for the tour's bar on a pushed screen.
  @State private var tabBarTopKept: CGFloat?
  /// The Mac screens' section. Each time they come back it is set from the iPhone's tab, and from
  /// Risk where that is open on Home (`CarriedPlaces`), so a round trip (fold and unfold) returns to it.
  @State private var section: AppSection = .overview
  /// The Mac screens' Chart fills the whole screen (an iPad's by its button, the unfolded Duo's
  /// also by turning it to landscape on Chart).
  @State private var fullChart = false
  /// The Mac screens' shown day (nil: today), carried between the layouts like the section.
  @State private var day: WireDate?
  /// The page the other layout handed over: its figures stand.
  @State private var carriedPage = CarriedPage()
  /// The Mac screens' chart symbol; the iPhone screens keep theirs in the model.
  @AppStorage(RegularScreens.chartSymbolKey) private var regularSymbol = ""

  private var layout: ScreenLayout {
    ScreenLayout.pick(idiom: UIDevice.current.userInterfaceIdiom, width: width, window: window,
      configured: model.connection.url != nil, largeText: typeSize.isAccessibilitySize)
  }

  /// The page on screen in `layout`.
  private func page(in layout: ScreenLayout) -> CarriedPage.Page {
    CarriedPage.Page(layout, tab: model.selectedTab, section: section, symbolsOpen: places.symbolsTab != nil)
  }

  var body: some View {
    let layout = layout
    let active = scenePhase == .active
    Group {
      switch layout {
      case .compact:
        RootView()
      case .regular:
        if let url = model.connection.url {
          RegularScreens(
            endpoint: model.connection.endpoint(for: url), section: $section, day: $day, fullChart: $fullChart,
            active: active,
            opening: (flying: !risesHeld, landed: !markHeld),
            markMoved: { centre in
              model.homeMarkCentre = centre
              model.homeMarkHeight = Tokens.Size.wordmark
            },
            ownerCheck: (name: Biometrics.name, ask: { title in await Self.confirmOwner(title) }),
            rulesOwner: RulesOwner(look: TradingRulesScreen.owner) { await Biometrics.confirm($0) },
            demoDay: Binding(get: { model.connection.demo }, set: { model.connection = model.connection.demo($0) }),
            settingsShown: settingsSheet)
        }
      }
    }
    // The appearance chosen in the Mac screens' Settings holds in both layouts.
    .onChange(of: active, initial: true) { _, on in if on { DeviceAppearance.apply() } }
    // Without the keyboard: with it counted, an unfolded Duo's window fell to a Pro Max's height as
    // a search field opened its keyboard, the iPhone screens took the place of the Mac screens, and
    // the field and what was typed were gone.
    .background {
      Color.clear
        .onGeometryChange(for: CGSize.self) { $0.size } action: { window = $0 }
        .ignoresSafeArea(.keyboard)
    }
    .environment(\.figuresStand, carriedPage.stands(page(in: layout)))
    .modifier(NoticeOverlay(barTops: tabBarTops))
    .environment(\.tabBarTops, $tabBarTops)
    .environment(\.tabBarTopsShown, tabBarTops)
    .environment(\.tabBarTopKept, layout.tabBarTop(kept: tabBarTopKept))
    .onChange(of: tabBarTops) { _, tops in
      if let top = tops[model.selectedTab] { tabBarTopKept = top }
    }
    // A top from another window size would put the tour's bar off a pushed screen.
    .onChange(of: window) { tabBarTopKept = tabBarTops[model.selectedTab] }
    // The first-run tour's tips over the screens, under the sheets, in the words of the layout
    // shown (the Mac's screens step between days with arrows).
    .tourHost(layout == .regular ? .screens : .everywhere)
    .tourRegularScreens(layout == .regular)
    // The tour's Settings tips open Settings in either layout, and the tips after them close it.
    .onChange(of: tour.screen == .settings) { _, inSettings in model.settingsShown = inSettings }
    // One screen across the two layouts: folding or unfolding a Duo, or resizing an iPad window,
    // keeps the section, the shown day, the chart's symbol and an open Settings.
    // So do the open calendar, Symbols screen, Risk and trade (`OpenPlaces`).
    .onChange(of: layout, initial: true) { _, new in
      places.layout = new == .regular ? .wide : .phone
      carry(to: new)
      fullChart = new == .regular
        && Self.opensFullChart(idiom: UIDevice.current.userInterfaceIdiom, section: section)
      if window != .zero { carriedPage.opens(page(in: new)) }
    }
    .onChange(of: page(in: layout)) { old, new in
      if old.layout == new.layout, window != .zero { carriedPage.opens(new) }
    }
    // The first size picks the layout the app opens in, which is no fold.
    .onChange(of: window == .zero) { carriedPage.opens(page(in: layout)) }
    // The tour's tips stand on the screens with their bars.
    .onChange(of: tour.screen) { _, screen in
      if screen != nil { fullChart = false }
    }
    // The iPhone screens' model reads the bot only while its screens are shown and the app is in
    // front (`RegularScreens` does the same for its own).
    .onChange(of: layout.readsAppModel(active: active), initial: true) { _, on in
      if on { model.start() } else { model.stop() }
    }
  }

  /// Whether coming to the Mac screens opens the Chart on the whole screen: on the unfolded Duo,
  /// turned to landscape on Chart, as every iPhone does. An iPad's window that grows does not.
  static func opensFullChart(idiom: UIUserInterfaceIdiom, section: AppSection) -> Bool {
    idiom == .phone && section == .chart
  }

  /// Hands what is open to the screens of `layout` (`CarriedPlaces`).
  private func carry(to layout: ScreenLayout) {
    let next = CarriedPlaces(
      tab: model.selectedTab, tabDay: model.selectedDay, tabSymbol: model.selectedSymbol,
      section: section, sectionDay: day, sectionSymbol: regularSymbol,
      settingsShown: model.settingsShown, symbolsTab: places.symbolsTab, trade: places.trade, riskShown: places.riskShown,
      labShown: places.labShown
    ).carried(to: layout)
    section = next.section
    day = next.sectionDay
    regularSymbol = next.sectionSymbol
    model.settingsShown = next.settingsShown
    places.symbolsTab = next.symbolsTab
    places.riskShown = next.riskShown
    places.labShown = next.labShown
    places.trade = next.trade
    // Setting the tab marks a ticker's line as seen, so only a change of it is set.
    if model.selectedTab != next.tab { model.selectedTab = next.tab }
    model.selectedDay = next.tabDay
    model.selectedSymbol = next.tabSymbol
  }

  /// Settings as the Mac screens' sheet. Leaving their layout takes the sheet away without closing
  /// Settings, which the iPhone screens then show on Home.
  private var settingsSheet: Binding<Bool> {
    Binding(get: { model.settingsShown }, set: { if layout == .regular { model.settingsShown = $0 } })
  }

  /// Face ID or the passcode for a command from the Mac screens, which ask only where the iPhone
  /// and the Mac do (`protect`): resuming entries or starting the bot while it trades live.
  static func confirmOwner(_ title: String) async -> Bool {
    await Biometrics.confirm(String(localized: L10n.Control.reason(title))) == .confirmed
  }
}

/// The Mac screens' section for an iPhone tab: positions live on the Overview, and the Lab opens on
/// the Backtest.
extension AppSection {
  init(_ tab: AppTab) {
    switch tab {
    case .home, .positions: self = .overview
    case .chart: self = .chart
    case .activity: self = .trades
    case .lab: self = .backtest
    }
  }
}

/// The iPhone tab for a Mac screens' section: risk and account live on Home, the Backtest and the
/// Model lab in the Lab.
extension AppTab {
  init(_ section: AppSection) {
    switch section {
    case .overview, .risk: self = .home
    case .chart: self = .chart
    case .trades: self = .activity
    case .backtest, .lab: self = .lab
    }
  }
}

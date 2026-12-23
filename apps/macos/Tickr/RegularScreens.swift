#if os(iOS)
import SwiftUI
import TickrDesign
import TickrKit

/// The Mac screens on an iPad in regular width (mockup v156, boards IPadLandscape, IPadPortrait
/// and IPadSplit): the Mac sidebar and screens in a `NavigationSplitView`, and in the navigation
/// bar the connection status, the day, the bot's power button and the gear. Touch, not a
/// pointer: no title-bar line, no window sizes (the screens scroll in the room they get).
///
/// The iOS app shows it in regular width and its iPhone screens in compact width. It owns the
/// connection (address, token, demo day) and gives it here as `endpoint`; the model follows each
/// change. Only the layout on screen reads the bot: `active` starts and stops this model.
public struct RegularScreens: View {
  @State private var model = Container.shared.appModel()
  @State private var chart = Container.shared.chartModel()
  /// Whether the sidebar shows; the system's sidebar button switches it. Automatic where it fits
  /// beside the screens (`roomy`), else closed until asked (IPadPortrait, the unfolded Duo), so a
  /// screen gets the whole width there. Closed until the width is known.
  @State private var columns = NavigationSplitViewVisibility.detailOnly
  @Environment(\.dynamicTypeSize) private var typeSize
  /// The width the screens get, which decides whether the sidebar may sit beside them.
  @State private var width: CGFloat = 0
  /// Whether this model is reading the bot now (`active`); never started twice.
  @State private var polling = false

  let endpoint: APIClient.Endpoint
  /// The shown section, kept by the app across its layouts: folding a Duo or narrowing an iPad
  /// window and back shows the same screen.
  @Binding var section: AppSection
  /// Settings key of the Chart screen's symbol, for the iOS app to carry the shown symbol between
  /// its layouts.
  public static let chartSymbolKey = ChartView.Keys.symbol
  /// The Dynamic Type size nearest to the Mac's fixed type sizes (callout 13 against the Mac's 12,
  /// body 14 against 13), the one the Mac screens are drawn at on the iPad.
  static let macLikeTypeSize = DynamicTypeSize.xSmall
  let active: Bool
  /// The iOS launch's opening: its wordmark flies (the cards may rise) and has landed on the
  /// Overview's (whose own shows from then on).
  let opening: (flying: Bool, landed: Bool)
  /// Where the Overview's wordmark stands on screen, for the opening to land on.
  let markMoved: (CGPoint) -> Void
  let ownerCheck: @MainActor (OperatorCommand?, String) async -> Bool
  /// The iPad's "Demo day" switch, which its connection keeps.
  let demoDay: Binding<Bool>
  @State private var showsSettings = false

  /// - Parameters:
  ///   - endpoint: the iPad's connection: where to read and send, with its token.
  ///   - section: the shown section, shared with the iPhone screens' tab.
  ///   - active: the scene is in front and this layout is the one shown.
  ///   - opening: whether the launch's wordmark flies, and whether it has landed.
  ///   - markMoved: told where the Overview's wordmark stands, while the opening may land on it.
  ///   - ownerCheck: Face ID or the passcode before a command (`AppModel.ownerCheck`).
  ///   - demoDay: the "Demo day" switch of the iPad's connection.
  public init(
    endpoint: APIClient.Endpoint, section: Binding<AppSection>, active: Bool,
    opening: (flying: Bool, landed: Bool), markMoved: @escaping (CGPoint) -> Void,
    ownerCheck: @escaping @MainActor (OperatorCommand?, String) async -> Bool,
    demoDay: Binding<Bool>
  ) {
    self.endpoint = endpoint
    _section = section
    self.active = active
    self.opening = opening
    self.markMoved = markMoved
    self.ownerCheck = ownerCheck
    self.demoDay = demoDay
  }

  public var body: some View {
    @Bindable var model = model
    NavigationSplitView(columnVisibility: $columns) {
      Sidebar(selection: $model.section)
        .navigationSplitViewColumnWidth(min: RootView.sidebarMin, ideal: RootView.sidebarIdeal, max: RootView.sidebarMax)
    } detail: {
      ScreenColumn()
        .navigationTitle(Text(model.section.title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { RegularToolbar(settings: gear) }
    }
    .modifier(SidebarOverScreen(over: !roomy))
    .modifier(SettingsOverScreens(shown: $showsSettings, demoDay: demoDay,
      typeSize: typeSize.isAccessibilitySize ? typeSize : Self.macLikeTypeSize))
    .environment(\.openAppSettings, OpenAppSettingsAction { openSettings($0) })
    // The Mac screens are laid out for the Mac's type sizes (their least widths are measured in
    // them); iOS's default sizes are 1 to 4 points larger and cut them in portrait. The smallest
    // standard size is the nearest to the Mac's; an accessibility size chosen in Settings stays.
    .dynamicTypeSize(typeSize.isAccessibilitySize ? typeSize : Self.macLikeTypeSize)
    // Narrower than the sidebar beside the widest least screen (the unfolded Duo, an iPad in
    // portrait or in Split View), the sidebar starts closed and its button opens it: open beside
    // the screen, it cut the Chart's rail at 951 points.
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    .onChange(of: roomy) { _, room in columns = room ? .automatic : .detailOnly }
    .onChange(of: section, initial: true) { _, new in
      if model.section != new { model.section = new }
    }
    .onChange(of: model.section) { _, new in
      if section != new { section = new }
    }
    .botCommandQuestions(in: .window)
    .hintHost()
    .readFailureContext(model)
    .environment(model)
    .environment(chart)
    .tint(Palette.info)
    // The iOS launch's opening lands on the Overview's wordmark: hidden until it has landed, the
    // cards held until it flies, as on the Mac.
    .onChange(of: opening.flying, initial: true) { _, flying in model.openingFlying = flying }
    .onChange(of: opening.landed, initial: true) { _, landed in model.openingPlayed = landed }
    .onChange(of: model.overviewMarkCentre, initial: true) { _, centre in
      if let centre { markMoved(centre) }
    }
    .onAppear { model.ownerCheck = ownerCheck }
    .onChange(of: endpoint, initial: true) { _, new in model.connect(to: new) }
    .onChange(of: active, initial: true) { _, on in poll(on) }
    .onDisappear { poll(false) }
  }

  /// Whether the sidebar fits beside the screens: at its widest, beside the widest least screen.
  private var roomy: Bool { width >= RootView.sidebarMax + RootView.screenMinWidth }

  /// The navigation bar's gear; nil while the sidebar with its own is open.
  private var gear: (@MainActor () -> Void)? {
    guard columns == .detailOnly else { return nil }
    return { openSettings(.status) }
  }

  /// Settings over the screens at a page.
  private func openSettings(_ tab: SettingsTab) {
    model.settingsTabRequest = tab
    showsSettings = true
  }

  private func poll(_ on: Bool) {
    guard on != polling else { return }
    polling = on
    if on { model.start() } else { model.stop() }
  }
}

/// Where the screen has no room for the sidebar beside it (an iPad in portrait or Split View, the
/// unfolded Duo), the sidebar opened by hand floats over the screen instead of pushing it past
/// the window's edge (iPad portrait cut the Lab's cards, 2026-11-26) or under the Duo's floating
/// pill.
private struct SidebarOverScreen: ViewModifier {
  let over: Bool

  func body(content: Content) -> some View {
    if over {
      content.navigationSplitViewStyle(.prominentDetail)
    } else {
      content.navigationSplitViewStyle(.balanced)
    }
  }
}

/// The Settings sheet over the Mac screens: opened by the sidebar's foot, the gear, the headline or
/// the tour's Settings tips.
private struct SettingsOverScreens: ViewModifier {
  @Environment(AppModel.self) private var model
  @State private var tour = Container.shared.tour()
  @State private var notifications = Container.shared.notificationPermission()
  @Binding var shown: Bool
  let demoDay: Binding<Bool>
  /// The Dynamic Type size the screens are drawn at.
  let typeSize: DynamicTypeSize

  func body(content: Content) -> some View {
    content
      .sheet(isPresented: $shown) {
        SettingsSheet(demoDay: demoDay)
          .dynamicTypeSize(typeSize)
          .readFailureContext(model)
          .environment(model)
          .tint(Palette.info)
      }
      // The sheet closes itself after the tour's Settings tips.
      .onChange(of: tour.screen == .settings) { _, inSettings in
        if inSettings { shown = true }
      }
      // The screen that asks for notifications is a sheet of its own, one at a time.
      .onChange(of: notifications.asking) { _, asking in
        if asking { shown = false }
      }
  }
}

/// The navigation bar's items on iPad, trailing: the DEMO badge on the demo day, how old the
/// status is, the day's calendar and, while the sidebar with its own gear is hidden, the gear, each at
/// least a touch target large (boards PCalIPad, PAccIPad). Pausing entries and stopping the bot live
/// in Settings.
private struct RegularToolbar: ToolbarContent {
  /// Opens Settings; nil while the sidebar's foot has the gear.
  let settings: (@MainActor () -> Void)?

  /// SF Symbol of the gear that opens the iPad's settings.
  static let settingsSymbol = "gearshape"

  var body: some ToolbarContent {
    ToolbarItem(placement: .topBarTrailing) { TitleBarDemoBadge() }
      .sharedBackgroundVisibility(.hidden)
    ToolbarItem(placement: .topBarTrailing) { ConnectionStatus() }
      .sharedBackgroundVisibility(.hidden)
    ToolbarItem(placement: .topBarTrailing) { DayCalendarButton() }
    if let settings {
      ToolbarItem(placement: .topBarTrailing) {
        Button(action: settings) {
          Label { Text(L10n.Toolbar.settings) } icon: { Image(systemName: Self.settingsSymbol) }
        }
        .tint(Palette.textTertiary)
      }
    }
  }
}

/// The shown day's calendar in the iPad's bar (board PCalIPad, variant A): it opens the trading
/// days' popover. Its glyph is in the title bar's colour on the live day (never the system's blue:
/// iPadOS draws a toolbar item's symbols in the tint), in the highlight colour while a recorded day
/// is shown, and off on the demo day, which has no other day.
private struct DayCalendarButton: View {
  @Environment(AppModel.self) private var model
  @State private var open = false

  /// SF Symbol of the calendar.
  static let calendarSymbol = "calendar"

  var body: some View {
    Button { open = true } label: {
      Label { Text(L10n.Toolbar.pickDayHelp) } icon: { Image(systemName: Self.calendarSymbol) }
    }
    .tint(model.isLive ? Palette.textTertiary : Palette.highlightText)
    .disabled(model.dayLocked)
    .accessibilityValue(Text(verbatim: DayText.day(model.isLive ? model.today : model.shownDay)))
    // Under the bar item, its arrow on the popover's top edge pointing up at the button (with the
    // arrow at the bottom the popover had to stand above the bar and was laid over the button).
    .popover(isPresented: $open, arrowEdge: .top) {
      TradingDaysPopover { open = false }
        .presentationCompactAdaptation(.popover)
    }
    .tourTarget(.daySwitch)
  }
}
#endif

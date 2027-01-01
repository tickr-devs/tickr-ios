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
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// The width the screens get, which decides whether the sidebar may sit beside them.
  @State private var width: CGFloat = 0
  /// The width of an iPad window's own buttons in its top leading corner (zero without them).
  @State private var windowButtonsWidth: CGFloat = .zero
  /// Whether this model is reading the bot now (`active`); never started twice.
  @State private var polling = false

  let endpoint: APIClient.Endpoint
  /// The shown section, kept by the app across its layouts: folding a Duo or narrowing an iPad
  /// window and back shows the same screen.
  @Binding var section: AppSection
  /// The shown day (nil: today), kept by the app across its layouts like the section.
  @Binding var day: WireDate?
  /// The Chart fills the whole screen, without the sidebar and the bar.
  @Binding var fullChart: Bool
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
  let ownerCheck: (name: String, ask: @MainActor (String) async -> Bool)
  let rulesOwner: RulesOwner
  /// The iPad's "Demo day" switch, which its connection keeps.
  let demoDay: Binding<Bool>
  /// Whether Settings is open, kept by the app across its layouts like the section.
  @Binding var settingsShown: Bool

  /// - Parameters:
  ///   - endpoint: the iPad's connection: where to read and send, with its token.
  ///   - section: the shown section, shared with the iPhone screens' tab.
  ///   - day: the shown day, shared with the iPhone screens' day; nil is today.
  ///   - fullChart: whether the Chart fills the whole screen; the app opens it on a turn.
  ///   - active: the scene is in front and this layout is the one shown.
  ///   - opening: whether the launch's wordmark flies, and whether it has landed.
  ///   - markMoved: told where the Overview's wordmark stands, while the opening may land on it.
  ///   - ownerCheck: Face ID or the passcode, as a card names it and the check (`AppModel.protect`).
  ///   - rulesOwner: the same check before a looser trading rule.
  ///   - demoDay: the "Demo day" switch of the iPad's connection.
  ///   - settingsShown: whether Settings is open over the screens, shared with the iPhone screens'.
  public init(
    endpoint: APIClient.Endpoint, section: Binding<AppSection>, day: Binding<WireDate?>,
    fullChart: Binding<Bool>, active: Bool,
    opening: (flying: Bool, landed: Bool), markMoved: @escaping (CGPoint) -> Void,
    ownerCheck: (name: String, ask: @MainActor (String) async -> Bool), rulesOwner: RulesOwner,
    demoDay: Binding<Bool>, settingsShown: Binding<Bool>
  ) {
    self.endpoint = endpoint
    _section = section
    _day = day
    _fullChart = fullChart
    self.active = active
    self.opening = opening
    self.markMoved = markMoved
    self.ownerCheck = ownerCheck
    self.rulesOwner = rulesOwner
    self.demoDay = demoDay
    _settingsShown = settingsShown
  }

  public var body: some View {
    @Bindable var model = model
    NavigationSplitView(columnVisibility: $columns) {
      Sidebar(selection: $model.section, picked: closeOverScreen)
        .navigationSplitViewColumnWidth(min: RootView.sidebarMin, ideal: RootView.sidebarIdeal, max: RootView.sidebarMax)
    } detail: {
      ScreenColumn()
        .navigationTitle(Text(model.section.title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { RegularToolbar(settings: gear) }
        .environment(\.fullChart, $fullChart)
        .environment(\.windowButtonsWidth, windowButtonsWidth)
    }
    .modifier(SidebarOverScreen(over: !roomy))
    .modifier(SettingsOverScreens(shown: $settingsShown, demoDay: demoDay,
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
    // Read on the whole window: `containerCornerOffset` finds no corner from inside the screens'
    // scroll view. Only an iPad's window has buttons there: the unfolded Duo reports its screen's
    // round corner.
    .onGeometryChange(for: CGFloat.self) { $0.containerCornerInsets.topLeading.width } action: { corner in
      windowButtonsWidth = UIDevice.current.userInterfaceIdiom == .pad ? corner : .zero
    }
    // The whole-screen chart has no sidebar; it comes back as it stood by the width.
    .onChange(of: roomy && !fullChart) { _, room in columns = room ? .automatic : .detailOnly }
    .onChange(of: section, initial: true) { _, new in
      if model.section != new { model.section = new }
    }
    .onChange(of: model.section) { _, new in
      if section != new { section = new }
      if new != .chart { fullChart = false }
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
    .onAppear {
      model.protect(name: ownerCheck.name, ask: ownerCheck.ask)
      model.rulesOwner = rulesOwner
    }
    .onChange(of: endpoint, initial: true) { _, new in model.connect(to: new) }
    // After the connection: a new one starts on today.
    .onChange(of: day, initial: true) { _, new in
      if model.selectedDay != new { model.selectedDay = new }
    }
    .onChange(of: model.selectedDay) { _, new in
      if day != new { day = new }
    }
    .onChange(of: active, initial: true) { _, on in poll(on) }
    .onDisappear { poll(false) }
  }

  /// Whether the sidebar fits beside the screens: at its widest, beside the widest least screen.
  private var roomy: Bool { width >= RootView.sidebarMax + RootView.screenMinWidth }

  /// Closes the sidebar that lies over the screen once a screen is picked: it covered a third of it.
  /// Beside the screen it stays.
  private func closeOverScreen() {
    guard !roomy else { return }
    withAnimation(reduceMotion ? nil : Tokens.Motion.standard) { columns = .detailOnly }
  }

  /// The navigation bar's gear; nil while the sidebar with its own is open.
  private var gear: (@MainActor () -> Void)? {
    guard columns == .detailOnly else { return nil }
    return { openSettings(.status) }
  }

  /// Settings over the screens at a page.
  private func openSettings(_ tab: SettingsTab) {
    model.settingsTabRequest = tab
    settingsShown = true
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
/// the app (the tour's Settings tips, an unfolded Duo with Settings open).
private struct SettingsOverScreens: ViewModifier {
  @Environment(AppModel.self) private var model
  @State private var notifications = Container.shared.notificationPermission()
  @Environment(\.guestSignIn) private var guestSignIn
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
          .environment(\.guestSignIn, guestSignIn)
          .tint(Palette.info)
      }
      // The screen that asks for notifications is a sheet of its own, one at a time.
      .onChange(of: notifications.asking) { _, asking in
        if asking { shown = false }
      }
  }
}

extension View {
  /// The iPad's Settings over the sign-in screen, at this app's page: what an iPad without an account
  /// can set.
  public func guestSettings(shown: Binding<Bool>, demoDay: Binding<Bool>) -> some View {
    modifier(GuestSettings(shown: shown, demoDay: demoDay))
  }
}

private struct GuestSettings: ViewModifier {
  @State private var model = Container.shared.appModel()
  @Environment(\.dynamicTypeSize) private var typeSize
  @Binding var shown: Bool
  let demoDay: Binding<Bool>

  func body(content: Content) -> some View {
    content
      .modifier(SettingsOverScreens(shown: $shown, demoDay: demoDay,
        typeSize: typeSize.isAccessibilitySize ? typeSize : RegularScreens.macLikeTypeSize))
      .environment(model)
      .onChange(of: shown) { _, on in
        if on { model.settingsTabRequest = .app }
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
          Label { Text(L10n.Toolbar.settings) } icon: { BarSymbol(name: Self.settingsSymbol) }
        }
        .tint(Palette.textTertiary)
      }
    }
  }
}

/// A symbol of the iPad's bar at one size of its own. The bar draws a bare symbol larger while no text
/// stands beside it, so the calendar and the gear shrank whenever the status's age came. It takes only
/// the image out of a label and passes over its font and frame; the size an image itself carries it keeps.
struct BarSymbol: View {
  let name: String

  /// The size the bar gives a symbol that stands alone: the body text's, in points, at the large scale.
  static let pointSize: CGFloat = 17

  /// The symbol with its size; nil when the system has no symbol of that name.
  static func image(_ name: String) -> UIImage? {
    UIImage(
      systemName: name,
      withConfiguration: UIImage.SymbolConfiguration(pointSize: pointSize, weight: .regular, scale: .large))
  }

  var body: some View {
    if let image = Self.image(name) { Image(uiImage: image) } else { Image(systemName: name) }
  }
}

/// The shown day's calendar in the iPad's bar (board PCalIPad, variant A): it opens the trading
/// days' popover. Its glyph is in the title bar's colour on the live day (never the system's blue:
/// iPadOS draws a toolbar item's symbols in the tint), in the highlight colour while a recorded day
/// is shown, and off on the demo day, which has no other day.
private struct DayCalendarButton: View {
  @Environment(AppModel.self) private var model
  @State private var places = Container.shared.openPlaces()

  /// SF Symbol of the calendar.
  static let calendarSymbol = "calendar"

  var body: some View {
    Button { open.wrappedValue = true } label: {
      Label { Text(L10n.Toolbar.pickDayHelp) } icon: { BarSymbol(name: Self.calendarSymbol) }
    }
    .tint(model.isLive ? Palette.textTertiary : Palette.highlightText)
    .disabled(model.dayLocked)
    .accessibilityValue(Text(verbatim: DayText.day(model.isLive ? model.today : model.shownDay)))
    // Under the bar item, its arrow on the popover's top edge pointing up at the button (with the
    // arrow at the bottom the popover had to stand above the bar and was laid over the button).
    .popover(isPresented: open, arrowEdge: .top) {
      TradingDaysPopover { open.wrappedValue = false }
        .presentationCompactAdaptation(.popover)
        .onAppear { places.calendarIs(up: true, in: .wide) }
        .onDisappear { places.calendarIs(up: false, in: .wide) }
    }
    .tourTarget(.daySwitch)
  }

  /// Leaving the Mac screens takes the popover away without closing the calendar: the iPhone screens
  /// then show theirs (`OpenPlaces`).
  private var open: Binding<Bool> {
    Binding(get: { places.showsCalendar(.wide) }, set: { places.setCalendar($0, from: .wide) })
  }
}
#endif

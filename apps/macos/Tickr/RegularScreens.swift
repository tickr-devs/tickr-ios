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
  let settings: () -> Void

  /// - Parameters:
  ///   - endpoint: the iPad's connection: where to read and send, with its token.
  ///   - section: the shown section, shared with the iPhone screens' tab.
  ///   - active: the scene is in front and this layout is the one shown.
  ///   - opening: whether the launch's wordmark flies, and whether it has landed.
  ///   - markMoved: told where the Overview's wordmark stands, while the opening may land on it.
  ///   - ownerCheck: Face ID or the passcode before a command (`AppModel.ownerCheck`).
  ///   - settings: opens the iPad's settings.
  public init(
    endpoint: APIClient.Endpoint, section: Binding<AppSection>, active: Bool,
    opening: (flying: Bool, landed: Bool), markMoved: @escaping (CGPoint) -> Void,
    ownerCheck: @escaping @MainActor (OperatorCommand?, String) async -> Bool,
    settings: @escaping () -> Void
  ) {
    self.endpoint = endpoint
    _section = section
    self.active = active
    self.opening = opening
    self.markMoved = markMoved
    self.ownerCheck = ownerCheck
    self.settings = settings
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
        .toolbar { RegularToolbar(settings: settings) }
    }
    .modifier(SidebarOverScreen(over: !roomy))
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

/// The navigation bar's items on iPad, trailing: the DEMO badge on the demo day, how old the
/// status is, the day, the bot's power button and the gear, each at least a touch target large.
private struct RegularToolbar: ToolbarContent {
  let settings: () -> Void

  var body: some ToolbarContent {
    ToolbarItem(placement: .topBarTrailing) { TitleBarDemoBadge() }
      .sharedBackgroundVisibility(.hidden)
    ToolbarItem(placement: .topBarTrailing) { ConnectionStatus() }
      .sharedBackgroundVisibility(.hidden)
    // The bar's glyphs in the title bar's colour (`TitleBarButtonStyle`), never the system's
    // blue: iPadOS draws a toolbar item's symbols in the tint, not in a button style's colour.
    ToolbarItem(placement: .topBarTrailing) { DayControls().tint(Palette.textTertiary) }
      .sharedBackgroundVisibility(.hidden)
    ToolbarItem(placement: .topBarTrailing) { PowerButton() }
    ToolbarItem(placement: .topBarTrailing) {
      Button(action: settings) {
        Label { Text(L10n.Toolbar.settings) } icon: { Image(systemName: PowerButton.settingsSymbol) }
      }
      .tint(Palette.textTertiary)
    }
  }
}

/// Starts the bot when it is stopped, or asks to stop it while it runs (the same question as
/// Overview's Stop bot); dimmed when neither can be done now, and while a start is on its way.
private struct PowerButton: View {
  @Environment(AppModel.self) private var model

  /// SF Symbol of the power button.
  static let powerSymbol = "power"
  /// SF Symbol of the gear that opens the iPad's settings.
  static let settingsSymbol = "gearshape"

  var body: some View {
    Button {
      if model.canStopBot {
        model.press(.stopBot, in: .window)
      } else if model.canStartBot {
        Task { await model.startBot() }
      }
    } label: {
      Label {
        Text(model.canStopBot ? L10n.Settings.stopBotAction : L10n.Settings.startBotAction)
      } icon: {
        Image(systemName: Self.powerSymbol)
      }
    }
    .tint(model.canStopBot ? Palette.profitText : Palette.textTertiary)
    .disabled(!model.canStopBot && !model.canStartBot)
  }
}
#endif

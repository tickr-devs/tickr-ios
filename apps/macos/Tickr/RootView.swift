import SwiftUI
import TickrDesign
import TickrKit
#if canImport(UIKit)
import UIKit
#endif

/// Sidebar sections, ordered by how often they are used during a trading day. Public for the iOS
/// app, which keeps the shown section across its two layouts (`RegularScreens(section:)`).
public enum AppSection: String, CaseIterable, Identifiable, Sendable {
  case overview, chart, trades, risk, lab

  public var id: String { rawValue }

  public var title: LocalizedStringResource {
    switch self {
    case .overview: return L10n.Section.overview
    case .chart: return L10n.Section.chart
    case .trades: return L10n.Section.trades
    case .risk: return L10n.Section.risk
    case .lab: return L10n.Section.lab
    }
  }

  /// SF Symbol of the Overview's button that opens Trades & days (the sidebar draws its own
  /// `glyph`s).
  static let tradesSymbol = "text.alignleft"

  /// The section a tour tip's screen is on: positions live on the Overview.
  init(_ screen: TourScreen) {
    switch screen {
    // Settings has its own window, over Overview.
    case .home, .positions, .settings: self = .overview
    case .activity: self = .trades
    case .chart: self = .chart
    }
  }

  /// The tour's name of the screen whose own row this is; nil for a row no tip points at.
  var tourScreen: TourScreen? {
    switch self {
    case .trades: return .activity
    case .chart: return .chart
    case .overview, .risk, .lab: return nil
    }
  }

  /// Accessibility ids of a section's sidebar row and its screen (the UI tests find them by these).
  static let rowIDPrefix = "sidebar-"
  static let screenIDPrefix = "screen-"
  var rowID: String { Self.rowIDPrefix + rawValue }
  var screenID: String { Self.screenIDPrefix + rawValue }

  /// The section's line icon in the sidebar, as the design draws it.
  var glyph: ShellGlyph.Kind {
    switch self {
    case .overview: return .overview
    case .chart: return .chart
    case .trades: return .trades
    case .risk: return .risk
    case .lab: return .lab
    }
  }
}

struct RootView: View {
  @Environment(AppModel.self) private var model

  /// Sidebar width: least, preferred and most, in points. The design's sidebar is 237 wide: a
  /// 212-point column of rows, 12 points of padding on each side and its hairline.
  static let sidebarMin: CGFloat = 200
  static let sidebarIdeal: CGFloat = 237
  nonisolated static let sidebarMax: CGFloat = 260
  /// Width of the sidebar as an icon rail in a narrow window (`WindowWidthFit.rail`), in points
  /// (MainNarrow v110, 640-point board: `width:56px`).
  static let railWidth: CGFloat = 56
  /// Least size of a screen, in points. The width is the widest any screen needs at its narrowest,
  /// Trades & days' table with every column whole (`TradesView.leastScreenWidth`); the others,
  /// the Chart with its rail open included, need less. With the sidebar at its widest it makes the
  /// window's least width (TickrMacApp.screensMinWidth), so a screen never asks for more than the window
  /// leaves it.
  static let screenMinWidth: CGFloat = TradesView.leastScreenWidth
  /// The height is the tallest any screen needs at its least: the Chart with every study pane
  /// (`ChartView.leastHeight`). Overview, Trades & days, Risk & account and Strategy lab scroll as
  /// a whole, their card rows at least as tall as their cards, so none of their cards scrolls
  /// inside; the sidebar's rows and bot card need far less (about 360 points).
  static let screenMinHeight: CGFloat = ChartView.leastHeight

  /// Whether the sidebar shows: the title bar's sidebar button and View > Hide Sidebar (⌃⌘S)
  /// switch it.
  @State private var columns = NavigationSplitViewVisibility.all
  /// The window's width as last laid out (nil before the first layout), for its narrow-width fit
  /// (`WindowWidthFit`): what the title bar holds and whether the sidebar is an icon rail.
  @State private var windowWidth: CGFloat?
  /// In a window narrow enough for the icon rail, the sidebar button shows the full sidebar
  /// instead, until it is pressed again.
  @State private var railExpanded = false

  /// The first-run tour: its day tip shows the day controls in Overview's header, as a narrow
  /// window does, since a tip can light only what the window's content draws, not the title bar.
  @State private var tour = Container.shared.tour()

  private var fit: WindowWidthFit {
    var fit = WindowWidthFit.make(width: windowWidth, model: model)
    if tour.step == .days { fit.titleBar.stepper = false }
    return fit
  }

  /// In a window narrow enough for the icon rail, what the sidebar button switches: the full
  /// sidebar in place of the rail.
  private var railToggle: Binding<NavigationSplitViewVisibility> {
    Binding { railExpanded ? .all : .detailOnly } set: { railExpanded = $0 != .detailOnly }
  }

  var body: some View {
    @Bindable var model = model
    let fit = fit
    // The window's own size, whatever the view inside asks for: a view made anew when the rail
    // comes or goes first lays out at a size of its own.
    WindowFrame(minSize: .zero) {
      if fit.rail {
        // No split view in the rail's window: a split view collapses and expands its sidebar by
        // the width itself, which fought the rail for good (UI test at 640 points, 2026-11-17).
        HStack(spacing: 0) {
          if railExpanded {
            Sidebar(selection: $model.section).frame(width: Self.sidebarIdeal)
          } else {
            SidebarRail(selection: $model.section)
          }
          screen
        }
        .modifier(WindowChrome(fit: fit, sidebarButton: railToggle))
      } else {
        NavigationSplitView(columnVisibility: $columns) {
          Sidebar(selection: $model.section)
            // The design's own sidebar button right after the window buttons replaces the system's.
            .toolbar(removing: .sidebarToggle)
            .toolbar {
              ToolbarItem(placement: .automatic) { SidebarButton(columns: $columns) }
                .sharedBackgroundVisibility(.hidden)
              ToolbarSpacer(.flexible)
            }
            .navigationSplitViewColumnWidth(min: Self.sidebarMin, ideal: Self.sidebarIdeal, max: Self.sidebarMax)
        } detail: {
          screen.modifier(WindowChrome(fit: fit, sidebarButton: nil))
        }
      }
    }
    // The window's width, for its narrow-width fit; only a crossing of a threshold changes what
    // is drawn, and no fit changes the window's least size. A width under any real window's
    // (`WindowWidthFit.leastMeasured`) is the window's first layout passes.
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
      if width >= WindowWidthFit.leastMeasured { windowWidth = width }
    }
    // The window's bot command questions (Overview's Safety card), on the view that lives as long
    // as the window: never on the card, which a layout change or a section switch rebuilds.
    .botCommandQuestions(in: .window)
  }

  /// The shown screen (`ScreenColumn`).
  private var screen: some View { ScreenColumn() }
}

/// The shown section's screen under the event strip and the positions' alarm, with the
/// command toast over it: the Mac window's detail column, and the
/// iPad's (`RegularScreens`).
struct ScreenColumn: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(AppModel.self) private var model
  /// The first-run tour: each tip opens the section it shows on.
  @State private var tour = Container.shared.tour()
  /// Where the command toasts stand and the finger on them (iPad).
  @State private var toastTouch = NoticeTouch()
  #if os(macOS)
  @Environment(\.openSettings) private var openSettings
  #endif

  @Environment(\.fullChart) private var fullChart
  @Environment(\.windowButtonsWidth) private var windowButtonsWidth

  private var section: AppSection { model.section }
  /// The chart fills the whole screen: nothing else stands in the column with it.
  private var full: Bool { section == .chart && fullChart?.wrappedValue == true }

  var body: some View {
    ZStack(alignment: .bottom) {
      TickrBackground()
      // The strip stacked above the screen rather than a top safe-area inset whose content
      // comes and goes, which made the screen's safe area change during layout.
      VStack(spacing: 0) {
        if section != .overview && !full { EventStrip() }
        // Stacked too: over the screen it covered a position's result and the bot's buttons, just
        // when both are needed.
        positionsAlarm.padding(.leading, full ? windowButtonsWidth : .zero)
        // The link to the bot is said in the title bar's status line (`ConnectionStatus`): the
        // section keeps its last known data, dimmed while the link is down (board PSockConn,
        // variant D).
        detail
          .linkDownDimmed()
          // One container element per screen.
          .accessibilityElement(children: .contain)
          .accessibilityIdentifier(section.screenID)
          // A fixed least size for every screen, scrolled to when the window leaves less (a
          // window capped to a small display, `WindowFit`): a screen whose least size
          // followed its content (a row of controls wider than the column, a layout that
          // switches with the width) asked for more than the window beside the sidebar and
          // the inspector, the split view shifted it inside its layout pass, and on macOS 27
          // AppKit threw ("needs another Update Constraints in Window pass"). The room asks
          // for nothing; the least size is a constant of the section.
          .modifier(ScreenRoomFrame(least: screenLeast))
          // "Show all" of the Overview's Watching closely opens its full list over the screen: outside
          // the room's scroll view, where the dimming reaches an iPad's lower edge.
          .watchingAllPanel()
          // A new section replaces the screen at once, as a sidebar does in Apple's apps; the
          // screen's own cards then rise in, on every visit. Sliding whole screens in and out kept
          // two of them (one maybe the chart) laid out and animating together, and stuttered.
          .id(section)
      }
      // A refused hold's notice over the command toast, at the bottom centre (the iPad's comes
      // with the phone's notices, over every layout).
      VStack(spacing: Tokens.Space.s) {
        #if os(macOS)
        HoldRefusalNotice()
        #endif
        if let toast = model.toast {
          CommandToast(command: toast)
            .transition(.moving(from: .bottom, reduceMotion: reduceMotion))
        }
        if let sold = model.soldNotice {
          SoldToast(notice: sold)
            .transition(.moving(from: .bottom, reduceMotion: reduceMotion))
        }
      }
      #if os(iOS)
      .floatingNotice($toastTouch)
      #else
      .clickableNotice { model.dismissToasts() }
      #endif
      .padding(.bottom, Tokens.Space.xl)
    }
    .noticeTouches($toastTouch) { model.dismissToasts() }
    // The title bar's hairline over the screen (the sidebar draws its own).
    .overlay(alignment: .top) { Hairline(axis: .horizontal) }
    #if os(iOS)
    // On the iPad the tour's bar stands in the screen beside the sidebar; the Mac's is centred
    // in the window.
    .tourBarRoom()
    #endif
    .animation(Tokens.Motion.standard, value: model.toast)
    .animation(Tokens.Motion.standard, value: model.soldNotice)
    .animation(Tokens.Motion.standard, value: model.screenAlarm)
    .animation(Tokens.Motion.standard, value: model.connectionState)
    #if os(macOS)
    // The tour's Settings tips open the Settings window; it closes itself after them. The iPad's
    // Settings sheet opens from its own root.
    .onChange(of: tour.screen == .settings) { _, inSettings in
      if inSettings { openSettings() }
    }
    #endif
    .onChange(of: tour.screen, initial: true) { _, screen in
      guard let screen else { return }
      model.section = AppSection(screen)
      // A tip on the Overview shows the Overview itself, not the Symbols screen over it.
      model.symbolsTab = nil
    }
    // An alarm takes the screen from the tour at once, and a first tour waits until it clears. The
    // demo day's own alarms are an example, never the bot's.
    .onChange(of: model.headline.severity == .alarm && !DemoDay.isDemo(model.baseURL), initial: true) { _, alarm in
      tour.hold(.alarm, alarm)
    }
    // Hints of the screen, the banner and the toast, drawn above all of them.
    .hintHost()
  }

  /// Positions no running bot watches, or one without a stop (`AppModel.screenAlarm`).
  @ViewBuilder private var positionsAlarm: some View {
    if let alarm = model.screenAlarm {
      PositionsAlarm(alarm, headline: model.headline)
        .padding([.top, .horizontal], Tokens.Space.l)
        .transition(.moving(from: .top, reduceMotion: reduceMotion))
    }
  }

  /// Least size of the shown screen, in points: Overview stacks its cards down to one column
  /// (`OverviewView.leastSize`); every other screen, the Symbols screen in Overview's place
  /// included, needs the screens' least size (`screenMinWidth`, `screenMinHeight`).
  private var screenLeast: CGSize {
    // Fitted to the room: its panes give way, and it never scrolls.
    if full { return .zero }
    if section == .overview && model.symbolsTab == nil { return OverviewView.leastSize }
    return CGSize(width: RootView.screenMinWidth, height: RootView.screenMinHeight)
  }

  @ViewBuilder private var detail: some View {
    switch section {
    case .overview:
      // A funnel stage or the fast movers' "Show all" opens the Symbols screen in its place.
      if model.symbolsTab != nil {
        SymbolsView()
      } else {
        #if os(macOS)
        OverviewView()
          .environment(\.openAppSettings, OpenAppSettingsAction {
            // The headline's press asks for the card it names: General, whatever tab was shown.
            model.settingsTabRequest = .general
            openSettings()
          })
        #else
        OverviewView()
        #endif
      }
    case .chart: ChartView()
    case .trades: TradesView()
    case .risk: RiskView()
    case .lab: LabView()
    }
  }
}

/// The sidebar as the design draws it: the "OPERATOR" label, the sections and the bot's state at
/// the bottom, on the sidebar's own fill. Settings opens the standard way (⌘, and the app menu).
struct Sidebar: View {
  @Environment(AppModel.self) private var model
  @Binding var selection: AppSection
  /// Whether the section rows have the keyboard focus (the arrow keys then move the selection).
  @FocusState private var rowsFocused: Bool

  var body: some View {
    // No label over the list (mockup v191, page p-machead: "Operator" is gone everywhere).
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        ForEach(AppSection.allCases) { item in
          Button {
            selection = item
            rowsFocused = true
          } label: {
            SidebarRow(title: item.title, glyph: item.glyph, badge: badge(for: item), selected: selection == item)
          }
          .buttonStyle(.plain)
          .accessibilityIdentifier(item.rowID)
          .accessibilityAddTraits(selection == item ? .isSelected : [])
          .background { if let screen = item.tourScreen { Color.clear.tourTarget(.tab(screen)) } }
        }
      }
      // ↑ and ↓ move between the sections, as in a sidebar list; a click on a row (or Tab) gives
      // the rows the focus. The selected row's tint already shows where the focus is.
      .focusable()
      .focused($rowsFocused)
      .focusEffectDisabled()
      #if os(macOS)
      .onMoveCommand(perform: move)
      #endif
      Spacer(minLength: 0)
      BotStateCard()
    }
    .padding(.horizontal, Tokens.Space.m)
    .padding(.vertical, Tokens.Space.l)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .background(Palette.sidebar)
    // The design's hairlines: under the title bar and between the sidebar and the screen.
    .overlay(alignment: .top) { Hairline(axis: .horizontal) }
    .overlay(alignment: .trailing) { Hairline(axis: .vertical) }
  }

  #if os(macOS)
  /// Selects the section above or below the selected one; the ends stay where they are.
  private func move(_ direction: MoveCommandDirection) {
    let sections = AppSection.allCases
    guard let index = sections.firstIndex(of: selection) else { return }
    switch direction {
    case .up where index > sections.startIndex: selection = sections[sections.index(before: index)]
    case .down where sections.index(after: index) < sections.endIndex: selection = sections[sections.index(after: index)]
    default: break
    }
  }
  #endif

  /// The Trades row counts the shown day's trades; no other row has a number behind it.
  private func badge(for item: AppSection) -> Int? {
    guard item == .trades, model.shownTradeCount > 0 else { return nil }
    return model.shownTradeCount
  }
}

/// The sidebar as an icon rail in a narrow window (MainNarrow v110, 640-point board): each
/// section's line icon, the selected one on the sidebar's tint, its name in the tooltip and for
/// VoiceOver, and the bot's state as a dot at the bottom. The rows keep the sidebar's
/// accessibility ids, so the UI tests find them in either form.
private struct SidebarRail: View {
  @Environment(AppModel.self) private var model
  @Binding var selection: AppSection

  /// Side of a section's square button, in points: the rail less its padding.
  static let button: CGFloat = RootView.railWidth - Tokens.Space.m * CardArrangement.paddedEdges

  var body: some View {
    VStack(spacing: Tokens.Space.xs) {
      ForEach(AppSection.allCases) { item in
        Button { selection = item } label: {
          ShellIcon(kind: item.glyph, size: Tokens.Size.rowSymbol)
            .foregroundStyle(selection == item ? Palette.textPrimary : Palette.textTertiary)
            .frame(width: Self.button, height: Self.button)
            .background {
              if selection == item {
                let shape = RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
                shape.fill(Palette.selection)
                  .overlay(shape.strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin))
              }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .tip(Text(item.title))
        .accessibilityLabel(Text(item.title))
        .accessibilityIdentifier(item.rowID)
        .accessibilityAddTraits(selection == item ? .isSelected : [])
        .background { if let screen = item.tourScreen { Color.clear.tourTarget(.tab(screen)) } }
      }
      Spacer(minLength: 0)
      PulseDot(BotStateCard.color(model), pulsing: model.isLive, event: model.status?.botState)
        .plainTip(BotStateCard.stateText(model))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: BotStateCard.stateText(model)))
    }
    .padding(.vertical, Tokens.Space.l)
    .frame(width: RootView.railWidth)
    .frame(maxHeight: .infinity, alignment: .top)
    .background(Palette.sidebar)
    .overlay(alignment: .top) { Hairline(axis: .horizontal) }
    .overlay(alignment: .trailing) { Hairline(axis: .vertical) }
  }
}

/// A `separator` line one point thick along the edge it is placed on.
private struct Hairline: View {
  let axis: Axis

  var body: some View {
    Rectangle()
      .fill(Palette.separator)
      .frame(width: axis == .vertical ? Tokens.Stroke.thin : nil, height: axis == .horizontal ? Tokens.Stroke.thin : nil)
      .accessibilityHidden(true)
  }
}

/// One sidebar row: a line icon and the title in the row's colour, a count on the right; the
/// selected row on a soft tint with a hairline.
private struct SidebarRow: View {
  let title: LocalizedStringResource
  let glyph: ShellGlyph.Kind
  let badge: Int?
  let selected: Bool

  @State private var hovered = false

  /// Gap between the icon and the title, and the row's top and bottom padding, in points.
  static let iconGap: CGFloat = 10
  static let verticalPadding: CGFloat = 9

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
    HStack(spacing: Self.iconGap) {
      ShellIcon(kind: glyph, size: Tokens.Size.rowSymbol)
      Text(title)
        .frame(maxWidth: .infinity, alignment: .leading)
      if let badge {
        Text(verbatim: badge.formatted())
          .font(Tokens.Typography.captionMono)
          .foregroundStyle(Palette.textQuaternary)
      }
    }
    .font(Tokens.Typography.body.weight(.medium))
    .foregroundStyle(selected || hovered ? Palette.textPrimary : Palette.textTertiary)
    .padding(.horizontal, Tokens.Space.m)
    .padding(.vertical, Self.verticalPadding)
    .background {
      if selected {
        shape.fill(Palette.selection)
          .overlay(shape.strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin))
      } else if hovered {
        shape.fill(Palette.selection)
      }
    }
    .contentShape(shape)
    .onHover { hovered = $0 }
  }
}

/// Bot state at the foot of the sidebar: a pulsing dot and the state, how long the bot has been
/// up (GET /jobs `bot_started_at`, read again when the run changes) and the run it is in.
private struct BotStateCard: View {
  @Environment(AppModel.self) private var model

  /// Gap between the card's lines, in points.
  static let lineGap: CGFloat = 6

  var body: some View {
    VStack(alignment: .leading, spacing: Self.lineGap) {
      CardLabel(L10n.Common.bot)
      HStack(spacing: Tokens.Space.s) {
        PulseDot(color, pulsing: model.isLive, event: model.status?.botState)
        Text(verbatim: stateText)
          .font(Tokens.Typography.body.weight(.semibold))
          .foregroundStyle(Palette.textPrimary)
      }
      if let started = startedAt {
        TimelineView(.periodic(from: .now, by: Tokens.Motion.clockTickSeconds)) { context in
          Text(L10n.Root.uptime(Self.uptime(since: started, now: model.botTime(context.date))))
        }
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textTertiary)
      }
      // The run's id is a code for the logs, not for reading here: it stays
      // on hover only.
    }
    .plainTip(model.status?.runId.map { String(localized: L10n.Root.run($0)) } ?? String())
    .padding(Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tickrCard(radius: Tokens.Radius.large)
    // The start time changes only with a new run: read it once per run.
    .task(id: model.status?.runId) { await model.refreshJobs() }
  }

  /// When the running bot started; nil while it is not running or the time is unknown.
  private var startedAt: Date? {
    guard let response = model.response, let status = response.status, !response.stale,
      status.botState == .running else { return nil }
    return model.jobs?.botStartedAt?.date
  }

  /// "15h 54m" in the person's language: hours and minutes, never a clock reading ("15:54:21").
  static func uptime(since start: Date, now: Date) -> String {
    let seconds = max(0, Int(now.timeIntervalSince(start)))
    return Duration.seconds(seconds).formatted(.units(allowed: [.days, .hours, .minutes], width: .narrow))
  }

  private var stateText: String { Self.stateText(model) }
  private var color: Color { Self.color(model) }

  /// The bot's state in words, as the card and the icon rail's dot say it.
  static func stateText(_ model: AppModel) -> String {
    if model.fetchError != nil { return String(localized: L10n.Root.apiUnreachable) }
    guard let response = model.response else { return String(localized: L10n.Root.connecting) }
    guard let status = response.status else { return String(localized: L10n.Common.unavailable) }
    // Off by the schedule (mockup v190, page p-off): "Off · until Mon 04:00", in grey.
    if model.isLive, let calm = model.botRun?.shortText { return calm }
    if response.silent { return String(localized: L10n.Root.stale(status.botState.title)) }
    return switch status.entriesHold {
    case .paused: String(localized: L10n.Root.statePaused(status.botState.title))
    case .stopsRefused: String(localized: L10n.Root.stateBlocked(status.botState.title))
    case nil: status.botState.title
    }
  }

  /// The colour of the bot's state dot.
  static func color(_ model: AppModel) -> Color {
    // No connection says nothing about the bot: a quiet grey, never the red of danger.
    guard model.fetchError == nil else { return Palette.textQuaternary }
    if model.isLive, model.botRun?.calm == true { return Palette.textQuaternary }
    guard let response = model.response, let status = response.status, !response.silent else { return Palette.loss }
    switch status.botState {
    case .running: return status.entriesHold == nil ? Palette.profit : Palette.warning
    // A state newer than the app is never read as calm or running.
    case .starting, .stopping, .other: return Palette.warning
    case .stopped: return Palette.textQuaternary
    }
  }
}

/// The window's name and title bar around the shown screen. The window is named "tickr.bot" for
/// the Window menu and Mission Control, and the title bar shows no title text: only the window
/// buttons, the sidebar button and, at the trailing edge, the connection status, the day stepper
/// ‹ day › and Today (`WindowToolbar`). In the rail's window, where no split view holds it, the
/// title bar also holds the sidebar button. The window is never narrower than the trailing group
/// whole (`TitleBarWidth`), so it is never cut nor moved into the toolbar's overflow menu.
private struct WindowChrome: ViewModifier {
  let fit: WindowWidthFit
  let sidebarButton: Binding<NavigationSplitViewVisibility>?

  func body(content: Content) -> some View {
    content
      .environment(\.windowFit, fit)
      // The window keeps its name (Window menu, Mission Control); the title bar shows no title.
      .navigationTitle(Text(BrandText.name))
      #if os(macOS)
      .toolbar(removing: .title)
      .toolbar { WindowToolbar(fit: fit.titleBar, sidebarButton: sidebarButton) }
      .toolbarBackground(Palette.titleBar, for: .windowToolbar)
      .toolbarBackgroundVisibility(.visible, for: .windowToolbar)
      #endif
  }
}

private struct WindowToolbar: ToolbarContent {
  /// What the title bar holds in a window narrower than its comfortable width (`TitleBarFit`).
  let fit: TitleBarFit
  /// The sidebar button, in the rail's window (elsewhere the sidebar column holds it).
  var sidebarButton: Binding<NavigationSplitViewVisibility>?

  var body: some ToolbarContent {
    if let sidebarButton {
      ToolbarItem(placement: .navigation) { SidebarButton(columns: sidebarButton) }
        .sharedBackgroundVisibility(.hidden)
    }
    ToolbarSpacer(.flexible)
    // The demo day says so at the top of every section; Overview's header badge says it there.
    ToolbarItem(placement: .primaryAction) {
      TitleBarDemoBadge()
    }
    .sharedBackgroundVisibility(.hidden)
    ToolbarItem(placement: .primaryAction) {
      DayStepper(fit: fit)
    }
    .sharedBackgroundVisibility(.hidden)
  }
}

/// The design's sidebar button: a window outline with the sidebar's edge, in the title bar's
/// small bordered square; hides the sidebar or shows it again. An item of the sidebar column's
/// toolbar, ahead of a flexible space, so it sits right after the window buttons, and stays there
/// while the sidebar is hidden.
struct SidebarButton: View {
  @Binding var columns: NavigationSplitViewVisibility
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Accessibility id of the button, for the UI tests.
  static let id = "toolbar-sidebar"
  /// Size of the glyph, in points: a toolbar glyph's size on macOS (Apple HIG).
  static let glyphSize: CGFloat = 16

  var body: some View {
    let hidden = columns == .detailOnly
    Button {
      // With Reduce Motion the sidebar goes or comes at once (design rule 5).
      withAnimation(reduceMotion ? nil : Tokens.Motion.standard) { columns = hidden ? .all : .detailOnly }
    } label: {
      Label {
        Text(hidden ? L10n.Toolbar.showSidebar : L10n.Toolbar.hideSidebar)
      } icon: {
        ShellIcon(kind: .sidebar, size: Self.glyphSize)
      }
    }
    .buttonStyle(.titleBar(square: true))
    .tip(Text(hidden ? L10n.Toolbar.showSidebar : L10n.Toolbar.hideSidebar))
    .accessibilityIdentifier(Self.id)
  }
}

/// The right side of the title bar: the connection status, then ‹ day › with the trading days' popover
/// and Today (`DayControls`). In a window narrower than the title bar's comfortable width
/// the day controls sit in Overview's header instead, and in the narrowest the status is its dot
/// alone (`TitleBarFit`).
struct DayStepper: View {
  /// What the title bar holds (`TitleBarFit`).
  var fit = TitleBarFit.whole

  /// Gap between the connection status and the stepper, in points (added to the items' gap).
  static let connectionGap: CGFloat = 10

  var body: some View {
    HStack(spacing: Tokens.Space.s) {
      ConnectionStatus(compact: !fit.statusText)
        .padding(.trailing, fit.stepper ? Self.connectionGap : 0)
      if fit.stepper { DayControls() }
    }
  }

  /// The group's width, in points, with the day controls at the widest of their three forms
  /// (`DayControls.width`). Used for the window's least width.
  static func width(today: String, demoDay: String) -> CGFloat {
    ConnectionStatus.width + connectionGap + Tokens.Space.s + DayControls.width(today: today, demoDay: demoDay)
  }
}

/// ‹ day › with the trading days' popover (`TradingDaysPopover`), and Today: in the title bar (`DayStepper`), or in
/// Overview's header in a narrow window.
struct DayControls: View {
  @Environment(AppModel.self) private var model
  /// The trading days' popover under the day (`TradingDaysPopover`).
  @State private var daysOpen = false

  /// Least width of the day label, in points, so the arrows keep their place from day to day:
  /// holds the widest live-day label in 11.5-point mono (`Typography.dayStepper`): 22 characters
  /// (157 points), more than the English "Wed Jan 28 · today" (128) and the Spanish
  /// "mié 30 sept · hoy" (at most 20 characters with the abbreviation dots).
  static let dayMinWidth: CGFloat = 158
  /// The stepper's arrows (‹ and ›), and its items `s` apart: ‹, the day, › and Today.
  static let arrowCount = 2
  static let stepperItems = 4

  var body: some View {
    Group {
      // On the demo day there is one day: no arrows, no days' popover and no Today that would do
      // nothing (they also pushed the stepper into the toolbar's overflow in a narrow window).
      // The day alone, dimmed as a control that is off: the header's DEMO badge says why.
      if model.dayLocked {
        Text(verbatim: DayText.day(model.today))
          .font(Tokens.Typography.dayStepper)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize()
      } else if arrows.visible {
        stepper
      } else {
        // No other recorded day: no arrows, days' popover or Today that would do nothing.
        Text(L10n.Toolbar.dayToday(DayText.day(model.today)))
          .font(Tokens.Typography.dayStepper)
          .foregroundStyle(Palette.textPrimary)
          .frame(minWidth: Self.dayMinWidth)
          .fixedSize()
      }
    }
    .tourTarget(.daySwitch)
  }

  /// The controls' width, in points, the widest of their three forms: ‹ day › and Today (`today`
  /// its title), the demo day (`demoDay`; its DEMO is the header's environment badge), or the day
  /// alone. The day label and the buttons have fixed widths; the texts are measured in the fonts
  /// they are drawn in (`TitleBarWidth.Fonts`).
  static func width(today: String, demoDay: String) -> CGFloat {
    let stepper = stepperWidth(today: today)
    let demo = TextMeasure.width(demoDay, font: TitleBarWidth.Fonts.day)
    return max(stepper, demo, dayMinWidth)
  }

  /// Width of ‹ day › and Today (`today` its title), in points.
  static func stepperWidth(today: String) -> CGFloat {
    let gap = Tokens.Space.s
    let edges = CardArrangement.paddedEdges
    let todayButton = max(TitleBarButtonStyle.width, TextMeasure.width(today, font: TitleBarWidth.Fonts.button) + gap * edges)
    let arrows = TitleBarButtonStyle.width * CGFloat(arrowCount)
    return arrows + dayMinWidth + todayButton + gap * CGFloat(stepperItems - 1)
  }

  /// Which of ‹ › step somewhere; neither while the day is locked or no other day is recorded.
  private var arrows: DayArrows {
    DayArrows(locked: model.dayLocked, canGoBack: model.previousDay != nil, canGoForward: !model.isLive)
  }

  /// ‹ day › (opening the trading days' popover) and Today.
  @ViewBuilder private var stepper: some View {
    HStack(spacing: Tokens.Space.s) {
      Button { model.showPreviousDay() } label: {
        Label { Text(L10n.Toolbar.previousDay) } icon: { Image(systemName: Symbols.previous) }
      }
      .buttonStyle(.titleBar(square: true))
      .disabled(!arrows.canGoBack)
      .tip(Text(L10n.Toolbar.previousDayHelp))
      Button { daysOpen = true } label: {
        Group {
          if model.isLive {
            Text(L10n.Toolbar.dayToday(DayText.day(model.today)))
          } else {
            Text(verbatim: DayText.day(model.shownDay))
          }
        }
        .font(Tokens.Typography.dayStepper)
        .foregroundStyle(Palette.textPrimary)
        .frame(minWidth: Self.dayMinWidth)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .fixedSize()
      .tip(Text(L10n.Toolbar.pickDayHelp))
      .popover(isPresented: $daysOpen, arrowEdge: .bottom) {
        TradingDaysPopover { daysOpen = false }
          #if os(iOS)
          .presentationCompactAdaptation(.popover)
          #endif
      }
      Button { model.showNextDay() } label: {
        Label { Text(L10n.Toolbar.nextDay) } icon: { Image(systemName: Symbols.next) }
      }
      .buttonStyle(.titleBar(square: true))
      .disabled(!arrows.canGoForward)
      .tip(Text(L10n.Toolbar.nextDayHelp))
      // Today is where the day already is while it is live: dimmed then, as ⌘T in the menu.
      TodayButton(L10n.Common.today) { model.showToday() }
        .disabled(model.isLive)
        .tip(Text(L10n.Toolbar.todayHelp))
    }
  }
}

/// How old the bot's status is ("updated 3 s ago"), with a dot in the connection's colour (green
/// while fresh statuses arrive); the tooltip says what the headline says. While the link is not
/// fine it says its state instead (board ConnState: "Reconnecting · as of 12:23" on the Mac, the
/// capsule in the iPad's navigation bar), and a click opens the Connection popover.
struct ConnectionStatus: View {
  @Environment(AppModel.self) private var model
  #if canImport(UIKit)
  @Environment(\.openURL) private var openURL
  #endif
  /// The dot alone, its text in the tooltip and the accessibility label (the narrowest window,
  /// MainNarrow v110).
  var compact = false

  /// Accessibility id of the item, for the UI tests.
  static let id = "toolbar-connection"
  /// Width of the item, in points: fixed, so the age ticking from "9 s" to "10 s" or to "1 min"
  /// never changes the toolbar's width, which AppKit would answer with a new layout of the whole
  /// window every second. Holds 26 characters of 11-point mono with the dot, more than "updated
  /// 59 min ago" in English and "actualizado hace 59 min" in Spanish, right-aligned so the text
  /// keeps to the stepper.
  static let width: CGFloat = 196
  /// Gap between the dot and the text, in points.
  static let dotGap: CGFloat = 6

  var body: some View {
    ConnectionPresenter(model.connectionMessage, popover: true, tryNow: { await model.tryNow() },
      signIn: { await DeviceSignOut.run() }, openSettings: openSettings, face: { stateFace($0) }, idle: { idle })
  }

  /// Where the device's network is set: this app's page in Settings on the iPad; none on the Mac.
  private var openSettings: (@MainActor () -> Void)? {
    #if canImport(UIKit)
    let open = openURL
    return {
      guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
      open(url)
    }
    #else
    return nil
    #endif
  }

  /// The link's state: the dot and "Reconnecting…" or "No connection since 10:42" (the dot alone
  /// in the narrowest window, its words in the tooltip).
  @ViewBuilder private func stateFace(_ message: ConnectionMessage) -> some View {
    // The same line on the Mac and the iPad (board PSockConn, variant D): "Reconnecting…",
    // "No connection since 10:42"; a click opens the Connection popover with Try now.
    let words = String(localized: message.statusLine)
    if compact {
      PulseDot(message.health.tint, size: Tokens.Size.dot)
        .plainTip(words)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: words))
        .accessibilityIdentifier(ConnectionTitle.id)
    } else {
      HStack(spacing: Self.dotGap) {
        PulseDot(message.health.tint, size: Tokens.Size.dot, pulsing: message.reconnectsItself)
        Text(verbatim: words)
          .font(Tokens.Typography.subheadlineMono)
          .foregroundStyle(message.health.text)
          .multilineTextAlignment(.trailing)
          .fixedSize(horizontal: false, vertical: true)
      }
      #if os(macOS)
      .frame(width: Self.width, alignment: .trailing)
      #else
      .fixedSize()
      #endif
      .contentShape(Rectangle())
      .linkPointer()
      .plainTip(message.title)
      .accessibilityElement(children: .combine)
      .accessibilityIdentifier(ConnectionTitle.id)
    }
  }

  /// While the link is fine the line says nothing (board PSockConn, variant D), unless the bot's
  /// status is old: then its age ("updated 41 s ago").
  @ViewBuilder private var idle: some View {
    // Nor while the bot is off by its schedule: the headline says until when.
    if (model.response?.silent != true || model.restsBySchedule) && model.status != nil {
      EmptyView()
    } else if compact {
      // The text as of the latest status read: no ticking clock redraws the title bar.
      dot
        .plainTip(text(now: model.botTime(.now)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: text(now: model.botTime(.now))))
        .accessibilityIdentifier(Self.id)
    } else {
      whole
    }
  }

  /// Pulses only while a fresh status keeps arriving; a down or silent bot's dot holds still.
  private var dot: some View {
    PulseDot(Self.color(hasStatus: model.status != nil, stale: model.response?.stale, failed: model.fetchError != nil),
      size: Tokens.Size.dot, pulsing: isFresh, event: model.headline.pulse)
  }

  private var whole: some View {
    #if os(macOS)
    TimelineView(.periodic(from: .now, by: Tokens.Motion.clockTickSeconds)) { context in
      HStack(spacing: Self.dotGap) {
        dot
        Text(verbatim: text(now: model.botTime(context.date)))
          .font(Tokens.Typography.subheadlineMono)
          .foregroundStyle(Palette.textQuaternary)
          .multilineTextAlignment(.trailing)
          .fixedSize(horizontal: false, vertical: true)
      }
      .frame(width: Self.width, alignment: .trailing)
    }
    .plainTip(model.headline.text)
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier(Self.id)
    #else
    // Any SwiftUI update inside the iPad's navigation bar items makes UIKit lay out the whole
    // window again (UINavigationController recomputes its children's content insets): a text
    // ticking in a TimelineView there kept the main thread busy 500-700 ms of every second on
    // Overview. The age is a UIKit label that sets its own text each second instead, so
    // SwiftUI updates the item only when the model changes. The label is the item's
    // accessibility element (the dot is hidden), so VoiceOver reads the age as it is now.
    HStack(spacing: Self.dotGap) {
      dot
      NavigationBarAge { [model] in Self.text(model, now: model.botTime(.now)) }
        .fixedSize()
        .accessibilityIdentifier(Self.id)
    }
    .plainTip(model.headline.text)
    #endif
  }

  private var isFresh: Bool { model.response?.stale == false && model.fetchError == nil }

  /// The dot sits next to the status's age, so it tells the connection's health, not the
  /// headline's: green for a fresh status, amber for a stale one and before the first answer, quiet
  /// grey for a failed read (the connection banner says why), red for an answer without a status.
  static func color(hasStatus: Bool, stale: Bool?, failed: Bool) -> Color {
    guard !failed else { return Palette.textQuaternary }
    guard hasStatus else { return stale == nil ? Palette.warning : Palette.loss }
    return stale == false ? Palette.profit : Palette.warning
  }

  /// "updated 3 s ago" (mockup Main: no address); until its first status, whether the bot
  /// has answered.
  private func text(now: Date) -> String { Self.text(model, now: now) }

  /// The same for `model`, read where no view holds it (the iPad's ticking label).
  private static func text(_ model: AppModel, now: Date) -> String {
    guard let written = model.status?.writtenAt.date else {
      return String(localized: words(answered: model.response != nil, failed: model.fetchError != nil))
    }
    return String(localized: L10n.Toolbar.updated(Format.age(since: written, now: now)))
  }

  /// The line without a status, by the same facts as the dot's `color`: a failed read, no answer
  /// yet, or an answer that carries no status.
  static func words(answered: Bool, failed: Bool) -> LocalizedStringResource {
    guard !failed else { return LinkStatusText.noAnswer }
    return answered ? LinkStatusText.noStatus : LinkStatusText.connecting
  }
}

/// Open positions with no running bot behind them, or one without a stop: a row above every screen
/// for as long as the status says so.
struct PositionsAlarm: View {
  private let title: Text
  private let detail: Text?

  /// A missing stop is said in the words of Overview's `headline`.
  init(_ alarm: AppModel.ScreenAlarm, headline: Headline) {
    switch alarm {
    case .unattended(let unattended):
      title = Text(Self.title(unattended))
      detail = Text(Self.detail(unattended))
    case .missingStop:
      title = Text(verbatim: headline.text)
      detail = headline.detail.map { Text(verbatim: $0) }
    }
  }

  /// SF Symbol of the banner.
  static let symbol = "exclamationmark.octagon.fill"

  var body: some View {
    HStack(alignment: .top, spacing: Tokens.Space.m) {
      Image(systemName: Self.symbol)
        .font(Tokens.Typography.symbol)
        .foregroundStyle(Palette.loss)
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        title
          .font(Tokens.Typography.callout.weight(.semibold))
          .fixedSize(horizontal: false, vertical: true)
        detail?
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      Spacer(minLength: 0)
    }
    .padding(Tokens.Space.m)
    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Tokens.Radius.medium))
    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.medium).strokeBorder(Palette.loss.opacity(Tokens.Opacity.border)))
    .accessibilityElement(children: .combine)
  }

  private static func title(_ unattended: Unattended) -> LocalizedStringResource {
    switch unattended.reason {
    case .stopped: return L10n.Bot.stoppedTitle
    case .silent: return L10n.Bot.silentTitle
    case .unknown: return L10n.Bot.unknownTitle
    }
  }

  private static func detail(_ unattended: Unattended) -> LocalizedStringResource {
    switch unattended.reason {
    case .stopped: return L10n.Bot.stoppedOpen(unattended.count)
    case .silent: return L10n.Bot.silentOpen(unattended.count)
    case .unknown: return L10n.Bot.unknownOpen(unattended.count)
    }
  }
}

/// The result of a command the operator sent, shown at the bottom of the window.
/// A close that sold everything: what it sold at and made, in the command toast's capsule.
struct SoldToast: View {
  let notice: SoldNotice

  var body: some View {
    HStack(spacing: Tokens.Space.m) {
      Image(systemName: Symbols.passed).foregroundStyle(Palette.profitText)
      Text(verbatim: notice.text).font(Tokens.Typography.callout.weight(.semibold))
    }
    .padding(.horizontal, Tokens.Space.l)
    .padding(.vertical, Tokens.Space.m)
    .glassEffect(.regular, in: Capsule())
    .overlay(Capsule().strokeBorder(Palette.profit.opacity(Tokens.Opacity.border)))
    .accessibilityElement(children: .combine)
  }
}

struct CommandToast: View {
  let command: SentCommand

  /// Accessibility id of the toast, for the UI tests: a sent command always shows it.
  static let id = "command-toast"

  var body: some View {
    HStack(spacing: Tokens.Space.m) {
      Image(systemName: symbol).foregroundStyle(color)
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        Text(verbatim: headline).font(Tokens.Typography.callout.weight(.semibold))
        if let detail {
          Text(verbatim: detail).font(Tokens.Typography.caption).foregroundStyle(Palette.textTertiary)
        }
      }
    }
    .padding(.horizontal, Tokens.Space.l)
    .padding(.vertical, Tokens.Space.m)
    .glassEffect(.regular, in: Capsule())
    .overlay(Capsule().strokeBorder(color.opacity(Tokens.Opacity.border)))
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier(Self.id)
  }

  private var headline: String {
    if command.unknown { return String(localized: L10n.Toast.unknown(command.title)) }
    switch command.outcome {
    case nil: return String(localized: L10n.Toast.queued(command.title))
    case .done: return String(localized: L10n.Toast.done(command.title))
    case .refused: return String(localized: L10n.Toast.refused(command.title))
    }
  }

  private var detail: String? {
    if command.unknown { return String(localized: L10n.Toast.unknownDetail(command.cause ?? ApiText.missing)) }
    if let cause = command.cause { return cause }
    if let warning = command.warning { return String(localized: L10n.Toast.warning(warning)) }
    return command.outcome == nil ? String(localized: L10n.Toast.resultLater) : nil
  }

  /// SF Symbol of a queued command (a done one draws `Symbols.passed`, a refused one `Symbols.failed`).
  static let queuedSymbol = "clock.arrow.circlepath"

  /// SF Symbol of a send whose answer was lost.
  static let unknownSymbol = "questionmark.circle.fill"

  private var symbol: String {
    if command.unknown { return Self.unknownSymbol }
    switch command.outcome {
    case nil: return Self.queuedSymbol
    case .done: return Symbols.passed
    case .refused: return Symbols.failed
    }
  }

  private var color: Color {
    if command.unknown { return Palette.warningText }
    switch command.outcome {
    case nil: return Palette.infoText
    case .done: return Palette.profitText
    case .refused: return Palette.lossText
    }
  }
}

#if DEBUG
#Preview {
  RootView()
    .environment(PreviewAPI.model())
    .environment(ChartModel())
    .frame(width: PreviewAPI.windowWidth, height: PreviewAPI.windowHeight)
}
#endif

/// The title bar's DEMO badge while the window shows the demo day (the Demo day switch or the
/// tour), on every section but Overview, whose header shows the environment badge. The Mac's
/// title bar and the iPad's navigation bar (`RegularScreens`) both show it.
struct TitleBarDemoBadge: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    if model.demoDay && model.section != .overview {
      EnvironmentBadge.demoDay
    }
  }
}

#if os(iOS)
/// The status's age in the iPad's navigation bar (`ConnectionStatus`): a UIKit label that asks
/// `text` for its words every `Tokens.Motion.clockTickSeconds` and sets them itself, outside
/// SwiftUI's updates. It is as wide as the words' shape (`FigureShapes`), so its width changes
/// only when the age gains or loses a digit or a unit, not on every tick.
private struct NavigationBarAge: UIViewRepresentable {
  let text: @MainActor () -> String

  func makeUIView(context: Context) -> NavigationBarAgeLabel {
    NavigationBarAgeLabel(text: text)
  }

  func updateUIView(_ label: NavigationBarAgeLabel, context: Context) {
    label.source = text
    label.refresh()
  }
}

/// The label of `NavigationBarAge`: the subheadline's monospaced type at the reader's text size,
/// in the quaternary text colour.
private final class NavigationBarAgeLabel: UILabel {
  /// The words now.
  var source: @MainActor () -> String
  /// The words with every digit as one digit: what the label's width follows.
  private var shape = ""
  /// The loop that sets the words each tick, while the label is in a window.
  private var ticking: Task<Void, Never>?

  init(text: @escaping @MainActor () -> String) {
    source = text
    super.init(frame: .zero)
    let base = UIFont.monospacedSystemFont(ofSize: TextMeasure.pointSize(.subheadline, at: .large), weight: .regular)
    font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: base)
    adjustsFontForContentSizeCategory = true
    textColor = Palette.uiKit(Palette.textQuaternary)
    textAlignment = .right
    registerForTraitChanges([UITraitPreferredContentSizeCategory.self]) { (label: Self, _) in
      label.invalidateIntrinsicContentSize()
    }
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  override var intrinsicContentSize: CGSize {
    guard let font else { return .zero }
    return CGSize(width: TextMeasure.width(shape, font: font), height: TextMeasure.lineHeight(font))
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    ticking?.cancel()
    ticking = nil
    guard window != nil else { return }
    refresh()
    ticking = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(Tokens.Motion.clockTickSeconds))
        guard let self else { return }
        self.refresh()
      }
    }
  }

  /// Sets the words now; a new shape sets a new width.
  func refresh() {
    let words = source()
    guard words != text else { return }
    text = words
    let newShape = FigureShapes.shapes([words]).first ?? words
    guard newShape != shape else { return }
    shape = newShape
    invalidateIntrinsicContentSize()
  }
}
#endif

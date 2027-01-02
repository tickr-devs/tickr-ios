import SwiftUI
import TickrDesign
import TickrKit
import UIKit

extension Board.Event.Tone {
  var ticker: TickerItem.Tone {
    switch self {
    case .teal: return .teal
    case .green: return .green
    case .blue: return .blue
    case .amber: return .amber
    case .violet: return .violet
    case .red: return .red
    case .muted: return .muted
    }
  }

  /// The tone's fill (dots, bars), from the shared map (`Tone(_:)` in TickrDesign).
  var color: Color { TickrDesign.Tone(self).fill }

  /// The tone as a text colour, readable on `surface` (docs/design-system.md, colour roles).
  var textColor: Color { TickrDesign.Tone(self).text }
}

extension BotState {
  /// The bot's state as a person reads it.
  var title: LocalizedStringResource {
    switch self {
    case .starting: return L10n.BotState.starting
    case .running: return L10n.BotState.running
    case .stopping: return L10n.BotState.stopping
    case .stopped: return L10n.BotState.stopped
    case .other: return BotState.otherTitle
    }
  }
}

extension StreamHealth {
  /// The quote stream's health as a person reads it.
  var title: LocalizedStringResource {
    switch self {
    case .fresh: return L10n.Stream.fresh
    case .quiet: return L10n.Stream.quiet
    case .lost: return L10n.Stream.lost
    case .off: return L10n.Stream.off
    }
  }
}

/// Money and time formatting used across screens.
enum Format {
  /// Shown where a value is missing.
  static let missing = ApiText.missing
  /// Between the two times of a trade.
  static let timeRange = "–"
  /// Between a trade's entry and its exit price.
  static let arrow = " → "
  /// Between two facts on one line.
  static let separator = " · "
  /// Between two figures of one tile, such as MAE and MFE.
  static let slash = " / "

  /// "14:06": the shared clock (TickrKit `ClockText`), 24-hour New York time.
  static func time(_ date: Date) -> String { ClockText.minutes(date) }

  /// "14:06:09", the same with seconds.
  static func clock(_ date: Date) -> String { ClockText.seconds(date) }

  static func timeOrDash(_ time: WireTime?) -> String {
    time.map { clock($0.date) } ?? missing
  }

  /// "updated 3 s ago": the API's age of the status document when it was read at `readAt`, plus
  /// the time since then up to `now` (this device's clock), so it keeps counting while no read
  /// answers. `stale`: whether an old status says so ("· stale"), as the bot marked it or once the
  /// reads fail (`failed`); not while the bot rests by its schedule or said it stopped, when an old
  /// status is expected.
  static func age(
    _ response: StatusResponseV1?, readAt: Date?, now: Date, stale: Bool = true, failed: Bool = false
  ) -> LocalizedStringResource {
    guard let response, let age = response.ageSeconds, let readAt else { return L10n.Age.none }
    let since = max(0, Int(now.timeIntervalSince(readAt)))
    let text = Elapsed.text(seconds: NSDecimalNumber(decimal: age.value).intValue + since)
    return stale && (response.silent || failed) ? L10n.Age.stale(text) : L10n.Age.updated(text)
  }
}

/// A row at ordinary text sizes that becomes a leading-aligned column when the text size
/// `stacksRows`; alignment and spacing as an `HStack`'s.
struct RowStack<Content: View>: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  let alignment: VerticalAlignment
  let spacing: CGFloat?
  let content: Content

  init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
    self.alignment = alignment
    self.spacing = spacing
    self.content = content()
  }

  var body: some View {
    let layout = typeSize.stacksRows
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: spacing))
      : AnyLayout(HStackLayout(alignment: alignment, spacing: spacing))
    layout { content }
  }
}

/// Every screen draws on the same background, under the system navigation bar (`ScreenBar`): a
/// tab's own screen (`tab` set) with a native large title (Home: its wordmark) and the design's
/// tab bar, a screen pushed onto a tab with the app's own "‹ Home" in the bar.
struct Screen<Leading: View, Actions: View, Content: View>: View {
  let title: LocalizedStringResource
  let tab: AppTab?
  /// A pushed screen's way back: the name of the screen under it ("‹ Home").
  let back: LocalizedStringResource?
  let leading: Leading
  let actions: Actions
  let content: Content
  /// The bar shows the title; false where `leading` is the brand (Home's wordmark), and the title
  /// is only the screen's name for VoiceOver and the app switcher.
  private var titleShown = true
  /// The content says what the screen is called, so the bar keeps its centre empty (`namedByContent`).
  private var contentNames = false
  /// The content dims while the link is down (`linkDownDimmed`); false where the screen dims its
  /// own parts, so a control that is not a figure (a pane picker) keeps its look.
  private var dimsContent = true
  /// A pushed screen repeats Home's alarm about the bot too (`repeatsAlarm`).
  private var alarmsPushed = false
  /// The line under the title in the bar of a screen on its side (`sideSubtitle`).
  private var subtitle: String?
  @Environment(AppModel.self) private var model
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.titleInBarRow) private var titleInBarRow
  /// The page's width, once it is laid out.
  @State private var width: CGFloat?
  private var titleWraps: Bool {
    titleShown && !contentNames && tab == nil
      && ScreenBarMetrics.titleWraps(title, page: width, at: typeSize, inRow: titleInBarRow)
  }

  init(
    _ title: LocalizedStringResource, tab: AppTab? = nil, back: LocalizedStringResource? = nil,
    @ViewBuilder leading: () -> Leading, @ViewBuilder actions: () -> Actions, @ViewBuilder content: () -> Content
  ) {
    self.title = title
    self.tab = tab
    self.back = back
    self.leading = leading()
    self.actions = actions()
    self.content = content()
  }

  /// The same screen whose bar shows `leading` (the wordmark) in place of the title.
  func brandTitle() -> Self {
    var screen = self
    screen.titleShown = false
    return screen
  }

  /// The same pushed screen whose first card says its name: the bar has the way back and the actions
  /// alone, and the title is the screen's name for VoiceOver.
  func namedByContent() -> Self {
    var screen = self
    screen.contentNames = true
    return screen
  }

  /// The same screen whose content dims its own parts while the link is down.
  func dimsOwnContent() -> Self {
    var screen = self
    screen.dimsContent = false
    return screen
  }

  /// The same pushed screen repeating Home's alarm about the bot, as the tabs do: its figures come
  /// from the bot's status.
  func repeatsAlarm() -> Self {
    var screen = self
    screen.alarmsPushed = true
    return screen
  }

  /// The same screen with `text` under its title in the bar while the iPhone is on its side; empty for
  /// none. The bar cuts a longer text and drops it with its title, so the content shows it wherever the
  /// environment's `subtitleInBar` is false.
  func sideSubtitle(_ text: String) -> Self {
    var screen = self
    screen.subtitle = text
    return screen
  }

  /// Every tab but Home repeats Home's alarm about the bot; a pushed screen only when it asks to.
  var alarms: Bool { tab.map { $0 != .home } ?? alarmsPushed }

  var body: some View {
    let scroll = ScrollView {
      // The reader inside the scroll view: the scroll modifiers below need the view itself.
      ScrollViewReader { reader in
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          if titleWraps {
            ContentTitle(title)
          }
          // What the bar says of the link and of the bot (`ScreenBar`), where the bar has no room.
          if titleShown { PageLinkMessage(alarms: alarms) }
          content
            .linkDownDimmed(enabled: dimsContent)
        }
        // The whole width, whatever is in it: with nothing to show yet the screen's background
        // would otherwise shrink to the content.
        .frame(maxWidth: .infinity, alignment: .leading)
        // The gap from the bar to the first card: never less than under the old title row.
        .padding(.top, ScreenBarMetrics.gapBelow)
        .padding(.horizontal, Tokens.Space.l)
        .padding(.bottom, Tokens.Space.xl)
        // The first-run tour's tip brings its target into view.
        .tourScroll(reader, on: tab?.tourScreen)
        // A journal line a ticker tap picked brings itself into view.
        .environment(\.pageScroll, reader)
      }
    }
    .scrollEdgeHints()
    .pullRefreshRing()
    .scrollContentBackground(.hidden)
    .background(TickrBackground())
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    .modifier(ScreenBar(brand: !titleShown, titleInContent: titleWraps || contentNames,
      back: tab == nil ? back ?? L10n.Common.back : nil, alarms: alarms, subtitle: subtitle,
      leading: leading, actions: actions))
    if let tab {
      scroll.tabRoot(tab, title: titleShown ? title : nil)
    } else {
      scroll.pushedScreen(title)
    }
  }
}

extension EnvironmentValues {
  /// The screen's `sideSubtitle` stands whole in its bar; else the content shows it.
  @Entry var subtitleInBar = false
}

/// The bar's line under the title; no change at all for a screen that never has one (nil).
private struct BarSubtitle: ViewModifier {
  let text: String?

  func body(content: Content) -> some View {
    if let text { content.navigationSubtitle(Text(verbatim: text)) } else { content }
  }
}

/// The measures of a screen's top under the system bar.
enum ScreenBarMetrics {
  /// What the content adds to the system's own margin under the bar, in points. The system leaves
  /// 12 under a large title and 17 under Home's inline bar (measured on the iPhone 17 Pro
  /// simulator, 2026-11-28, with a 16 pt pad: 28 and 33); with this the first card sits 16 and 21
  /// below the bar, never closer than the old title row's 13.
  static let gapBelow = Tokens.Space.xs
  /// The system's margin under a large title, in points (measured as above).
  static let systemMargin: CGFloat = 12
  /// The gap the old title row left above the first card, in points (measured as above).
  static let oldGap: CGFloat = 13

  /// How far a page scrolls until its large title has gone into the bar, in points: the height the
  /// system gives a large title's row.
  static let titleFold: CGFloat = 52

  /// Whether the bar's centre stays empty, as it `was` before: while a message `says` something in the
  /// bar, and after it until the page's large title has `folded` into the bar. Given its centre back
  /// over an unscrolled page, the system shows the small title there with the large one under it.
  static func keepsCentreEmpty(_ was: Bool, says: Bool, folded: Bool) -> Bool { says || (was && !folded) }

  /// How the system shows a page's title. A page with no title of the system's (`own`) has it inline: Home,
  /// and every page that shows its name over its content, as all pushed pages do where a large title
  /// stands in the bar's row (`inRow`, the folded Duo). A large title over an empty centre never came to
  /// rest there on a page pushed from a scrolled Home, whose bar has slid away: UIKit laid the bar out for
  /// ever. A tab whose bar keeps its centre `empty` in that row is inline too: no title shows there either
  /// way, and the bar is never left in the state that did not come to rest.
  static func titleMode(own: Bool, empty: Bool, inRow: Bool) -> NavigationBarItem.TitleDisplayMode {
    own || (empty && inRow) ? .inline : .large
  }

  /// The bar's height may stand this far from whole points when the title has folded.
  static let foldRounding: CGFloat = 1

  /// Whether `subtitle` stands whole under a title in the middle of a bar with `room` points between its
  /// margins (nil before it is laid out), beside what the bar's `ends` hold.
  static func subtitleFits(_ subtitle: String, beside ends: [CGFloat], room: CGFloat?) -> Bool {
    guard let room else { return true }
    let font = UIFont.systemFont(ofSize: TextMeasure.pointSize(.caption1, at: .large))
    let end = (ends.max() ?? 0) + Tokens.Space.s
    return TextMeasure.width(subtitle, font: font) <= room - end - end
  }

  /// What a bar has between its margins on a page `page` points wide inside the screen's safe area,
  /// with `insets` points of the screen beside it: the bar keeps a margin of its own where the screen
  /// has no insets.
  static func barRoom(page: CGFloat, insets: CGFloat) -> CGFloat {
    min(page, page + insets - Tokens.Space.l - Tokens.Space.l)
  }

  /// Whether a pushed screen shows its title over the content: where it wraps, and always on the folded Duo. The bar keeps a large
  /// title on one line and cuts one wider than the `page` (nil before it is laid out); at an
  /// accessibility text size every pushed screen's title wraps. A tab's name is one short word.
  /// Where the title would stand in the bar's own row (`inRow`, the folded Duo) it is over the content
  /// too: beside a message about the link or the bot the row has no room for it, and nothing else on
  /// the page may say its name.
  static func titleWraps(
    _ title: LocalizedStringResource, page: CGFloat?, at size: DynamicTypeSize, inRow: Bool = false
  ) -> Bool {
    if inRow || size.isAccessibilitySize { return true }
    guard let page else { return false }
    let font = UIFont.systemFont(ofSize: TextMeasure.pointSize(.largeTitle, at: size), weight: .bold)
    return TextMeasure.width(String(localized: title), font: font) > page - Tokens.Space.l - Tokens.Space.l
  }
}

/// Whether a page's large title has folded into the bar. The bar gets shorter by the title's row while
/// the page moves up under it, so how far the page has moved says it only a title's height later, and
/// not at all where it comes to rest just folded. Held in `@State` only to keep one per screen.
@MainActor final class TitleFold {
  private var page: CGFloat?
  private var tallest: CGFloat = 0
  private var bar: CGFloat = 0
  private var past = false

  var folded: Bool { past || tallest - bar >= ScreenBarMetrics.titleFold - ScreenBarMetrics.foldRounding }

  /// The bar ends `bar` points below the top of a page `page` points wide; a turned page starts anew.
  func measured(bar: CGFloat, page: CGFloat) {
    tallest = page == self.page ? max(tallest, bar) : bar
    self.page = page
    self.bar = bar
  }

  /// The page has moved up by more than the title's height beside what the bar gave way.
  func moved(past: Bool) { self.past = past }
}

/// A screen's top in the system navigation bar (mockup p-refresh, option A). With
/// the bar hidden and a title row of our own, SwiftUI's pull-to-refresh showed no spinner, jumped
/// the content 34 pt under the finger when the refresh began (38 pt back when it ended) and never
/// held while the data loaded (measured on the iPhone 17 Pro simulator); with the bar shown the
/// spinner shows under the Dynamic Island and holds. A tab has a native large title, Home its
/// wordmark at the leading edge instead (no centred title); a pushed screen has the app's own
/// "‹ Home" (`BackButton`) in place of the system's; the actions are the design's own glass
/// circles (`HeaderIcon`) at the trailing edge, with no shared bar glass behind them.
struct ScreenBar<Leading: View, Actions: View>: ViewModifier {
  /// `leading` (the wordmark) stands in for the title.
  let brand: Bool
  /// The screen shows its title itself, over its content.
  var titleInContent = false
  /// The name of the screen under a pushed one ("‹ Home"); nil on a tab.
  let back: LocalizedStringResource?
  /// The bar repeats Home's alarm about the bot (`LinkMessage`).
  var alarms = false
  /// The line under the title while the iPhone is on its side; nil for a screen that has none.
  var subtitle: String?
  let leading: Leading
  let actions: Actions
  @Environment(AppModel.self) private var model
  @Environment(\.openURL) private var openURL
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.windowButtons) private var windowButtons
  @Environment(\.titleInBarRow) private var titleInBarRow
  /// The widths of the page, of the bar between its margins, of what the bar holds at its two ends and of the message, laid out.
  @State private var page: CGFloat?
  @State private var room: CGFloat?
  @State private var backWidth: CGFloat = 0
  @State private var actionsWidth: CGFloat = 0
  @State private var message: CGFloat = 0
  /// The page is scrolled past its large title, and the bar's centre is empty (`keepsCentreEmpty`).
  @State private var scrolled = false
  @State private var centreEmpty = false
  @State private var fold = TitleFold()
  /// Where the message stood when the Connection sheet opened (`LinkMessagePlace`); nil while it is closed.
  @State private var held: Bool?
  @Environment(\.verticalSizeClass) private var verticalSizeClass

  /// The title belongs in the bar: scrolled there, or always so in landscape and on the folded Duo.
  private var folded: Bool { scrolled || verticalSizeClass == .compact || titleInBarRow }

  /// The message stands in the bar, and the page under it does not move.
  private var fits: Bool {
    held ?? LinkMessage.fits(message, beside: [backWidth, actionsWidth], in: page, besides: windowButtons.width, at: typeSize)
  }

  /// The subtitle where the bar shows it whole; nil where its centre is empty or too narrow.
  private func barSubtitle(centreEmpty: Bool) -> String? {
    guard let subtitle, !subtitle.isEmpty, verticalSizeClass == .compact, !brand, !titleInContent, !centreEmpty,
      ScreenBarMetrics.subtitleFits(subtitle, beside: [backWidth, actionsWidth], room: room) else { return nil }
    return subtitle
  }

  func body(content: Content) -> some View {
    let says = !brand && fits && LinkMessage.Said.of(model, alarms: alarms) != nil
    let empty = ScreenBarMetrics.keepsCentreEmpty(centreEmpty, says: says, folded: folded)
    let opened: @MainActor (Bool) -> Void = { held = $0 ? fits : nil }
    let line = barSubtitle(centreEmpty: empty)
    content
      .modifier(BarSubtitle(text: subtitle == nil ? nil : line ?? ""))
      .environment(\.subtitleInBar, line != nil)
      .onGeometryChange(for: CGFloat.self) {
        ScreenBarMetrics.barRoom(page: $0.size.width, insets: $0.safeAreaInsets.leading + $0.safeAreaInsets.trailing)
      } action: { room = $0 }
      .environment(\.linkMessagePlace, LinkMessagePlace(inBar: fits, sheetOpen: held != nil, opened: opened))
      .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { page = $0 }
      .onScrollGeometryChange(for: Bool.self) {
        $0.contentOffset.y + $0.contentInsets.top > ScreenBarMetrics.titleFold
      } action: {
        fold.moved(past: $1)
        scrolled = fold.folded
      }
      .onGeometryChange(for: [CGFloat].self) { [$0.safeAreaInsets.top, $0.size.width] } action: {
        fold.measured(bar: $0[0], page: $0[1])
        scrolled = fold.folded
      }
      .onChange(of: empty, initial: true) { centreEmpty = $1 }
      .background {
        if !brand {
          LinkMessage.Room(alarms: alarms)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { message = $0 }
            .frame(width: 0, height: 0)
        }
      }
      .navigationBarTitleDisplayMode(
        ScreenBarMetrics.titleMode(own: brand || titleInContent, empty: empty, inRow: titleInBarRow))
      .navigationBarBackButtonHidden(back != nil)
      .toolbar {
        if !brand {
          // The way back and, in the row's empty place beside it, the link's state or the alarm
          // about the bot: it comes and goes without moving the page.
          ToolbarItem(placement: .topBarLeading) {
            HStack(spacing: Tokens.Space.s) {
              if let back {
                BackButton(title: back)
                  .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { backWidth = $0 }
              }
              // Its own size: a bar item is offered almost no width.
              if fits { LinkMessage(alarms: alarms, opened: opened).fixedSize() }
            }
          }
          .sharedBackgroundVisibility(.hidden)
        }
        if brand {
          // The wordmark, or the link's state in its place while the link is not fine (board
          // PSockConn, variant D).
          ToolbarItem(placement: .topBarLeading) {
            ConnectionPresenter(model.connectionMessage, popover: false, tryNow: { await model.tryNow() },
              signIn: { await model.signOut() }, openSettings: { ConnectionPrompt.openSettings(openURL) },
              face: {
                // Its own size both ways: a bar item is offered almost no width, and words that
                // wrapped there stood letter by letter up past the status bar.
                ConnectionTitle($0).fixedSize()
              }, idle: { leading })
          }
            .sharedBackgroundVisibility(.hidden)
        }
        // While the bar speaks of the link its centre stays empty: the title, once it folds into the
        // bar, would be cut between the message and the actions.
        if brand || titleInContent || empty {
          ToolbarItem(placement: .principal) { NoBarTitle() }
          .sharedBackgroundVisibility(.hidden)
        }
        ToolbarItem(placement: .topBarTrailing) {
          HStack(spacing: Tokens.Space.xs) {
            // The demo day says so at the top of every screen; Home's own badge says it there.
            if model.connection.showsDemo && !brand {
              EnvironmentBadge.demoDay
            }
            actions
          }
            .buttonStyle(.glyph)
            .foregroundStyle(Palette.infoText)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { actionsWidth = $0 }
        }
        .sharedBackgroundVisibility(.hidden)
      }
  }
}

/// What a tab shows in place of its content while it has no bot status.
enum NoStatusContent: Equatable {
  /// The first read is still on its way.
  case skeleton
  /// The link is down: the connection's own state speaks, the tab keeps the quiet outline.
  case outline
  /// The API answers without a status: why, in Home's words.
  case cause

  /// `answered`: a read of the status has answered; `failed`: the last one failed.
  static func of(answered: Bool, failed: Bool) -> NoStatusContent {
    if failed { return .outline }
    return answered ? .cause : .skeleton
  }
}

/// A tab without a bot status to show anything from (`NoStatusContent`). `placeholder` is the
/// skeleton in the shape of the tab's first content.
struct NoStatusCard<Placeholder: View>: View {
  @Environment(AppModel.self) private var model
  private let title: LocalizedStringResource
  private let placeholder: Placeholder

  init(title: LocalizedStringResource, @ViewBuilder placeholder: () -> Placeholder) {
    self.title = title
    self.placeholder = placeholder()
  }

  var body: some View {
    Group {
      switch model.noStatusContent {
      case .skeleton: Skeleton(L10n.Common.loading) { placeholder }
      case .outline: OfflineOutline()
      case .cause: UnavailableState(title, message: L10n.Control.unknown, cause: model.headline.text)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(Tokens.Space.l)
    .tickrCard()
    .rise()
  }
}

extension AppModel {
  var noStatusContent: NoStatusContent { .of(answered: response != nil, failed: fetchError != nil) }
  /// The first read answered or failed: a tab's skeleton has gone (`loadsInPlace`).
  var firstReadDone: Bool { noStatusContent != .skeleton }
}

/// What stands in the bar's centre where no title shows (Home beside its wordmark, Chart under
/// its symbol bar): nothing to see or read.
struct NoBarTitle: View {
  var body: some View {
    Color.clear
      .frame(width: 0, height: 0)
      .accessibilityHidden(true)
  }
}

/// "‹ Home": the way back from a pushed screen, the app's own control rather than the system's, as
/// on the design: the shared glass `BackCapsule` (chevron and name in the label's colour) with the
/// name of the screen under it. Its touch target covers `Size.touchTarget` (Apple HIG). VoiceOver
/// reads "Back, Home"; the edge swipe still goes back (`EdgeSwipeBack`). Every pushed screen shows
/// it in the system bar (`ScreenBar`).
struct BackButton: View {
  @Environment(\.dismiss) private var dismiss
  let title: LocalizedStringResource

  var body: some View {
    Button {
      dismiss()
    } label: {
      BackCapsule(title)
    }
    .buttonStyle(.backCapsule)
    // A bar item is offered only the room of a round button: without its own width the name was
    // laid out at zero width and only the chevron showed. The names are short ("Home", "Settings").
    .fixedSize(horizontal: true, vertical: false)
    .accessibilityLabel(Text(L10n.Common.back))
    .accessibilityValue(Text(title))
    .accessibilityIdentifier(AccessibilityID.back)
  }
}

/// A header's icon button face, the same on every screen, as on the design (the boards' `.gbtn`):
/// a round glass button, 40 points across, with the glyph (the design's own or a symbol) at the
/// size of the system's bar-button glyphs, both growing with the text size, inside a touch target
/// of at least `Size.touchTarget` (Apple HIG). `glass: false` leaves the glyph bare (the calendar's
/// month arrows, inside a card); a `tint` washes the glass in a colour and rings it (the calendar on
/// a recorded day). Wrap it in a `Button` or a `NavigationLink`.
struct HeaderIcon: View {
  /// What the button shows.
  enum Glyph {
    case design(DesignGlyph)
    case symbol(String)
  }

  /// Diameter of the glass circle at the default text size, in points (the boards' `.gbtn`).
  static let glassSide: CGFloat = 40

  /// The glyph and the glass grow with the text, as the system's own bar buttons do.
  @ScaledMetric(relativeTo: .title3) private var side = Tokens.Size.headerGlyph
  @ScaledMetric(relativeTo: .title3) private var circle = HeaderIcon.glassSide
  let glyph: Glyph
  var glass = true
  var tint: Color?

  init(_ glyph: DesignGlyph, tint: Color? = nil) {
    self.glyph = .design(glyph)
    self.tint = tint
  }

  init(symbol: String, glass: Bool = true, tint: Color? = nil) {
    self.glyph = .symbol(symbol)
    self.glass = glass
    self.tint = tint
  }

  var body: some View {
    Group {
      switch glyph {
      case .design(let glyph): DesignGlyphView(glyph, side: side)
      case .symbol(let name): Image(systemName: name).font(Tokens.Typography.headerSymbol)
      }
    }
    .frame(width: glass ? circle : nil, height: glass ? circle : nil)
    .background {
      if glass {
        Circle().fill(.clear)
          .glassSurface(in: Circle())
        if let tint {
          Circle().fill(tint.opacity(Tokens.Opacity.wash))
            .overlay(Circle().strokeBorder(tint.opacity(Tokens.Opacity.border), lineWidth: Tokens.Stroke.thin))
        }
      }
    }
    .frame(minWidth: Tokens.Size.touchTarget, minHeight: Tokens.Size.touchTarget)
    .contentShape(Rectangle())
  }
}

extension View {
  /// A pushed screen: the screen's name as its title, no tab bar, and the edge swipe back, the
  /// system's back button replaced by the app's (`ScreenBar`).
  func pushedScreen(_ title: LocalizedStringResource) -> some View {
    navigationTitle(Text(title))
      .background { EdgeSwipeBack() }
      // The tour's bar stands in the pushed screen, which has no tab bar, from the moment it comes,
      // at the height it has over the tab bar.
      .modifier(PushedTourRoom())
  }

  /// Gives a form's cards the side margins a `Screen` gives its own. Left to itself a form measures from
  /// the display's edge, so on the folded Duo its cards end closer to the clock beside them.
  func formMargins() -> some View { modifier(FormMargins()) }

  /// A pushed form's bar (Settings, Configuration): its large title and the app's "‹ `back`". With
  /// `titleInContent` the form shows the title itself (`FormTitle`).
  func formBar(back: LocalizedStringResource, titleInContent: Bool) -> some View {
    modifier(ScreenBar(brand: false, titleInContent: titleInContent, back: back, leading: EmptyView(),
      actions: EmptyView()))
  }
}

/// A form's side margins (`formMargins()`): the safe area's inset and `Space.l`. A margin set on a form
/// takes the place of the one the system adds for the safe area, so the inset (the clock's column on the
/// folded Duo) is part of it. Only the sides are kept: the top changes on every frame while a large
/// title folds under a scroll, and would run this again each time.
private struct FormMargins: ViewModifier {
  @State private var sides = EdgeInsets()

  func body(content: Content) -> some View {
    content
      .contentMargins(.leading, sides.leading + Tokens.Space.l, for: .scrollContent)
      .contentMargins(.trailing, sides.trailing + Tokens.Space.l, for: .scrollContent)
      .onGeometryChange(for: EdgeInsets.self) { page in
        EdgeInsets(top: 0, leading: page.safeAreaInsets.leading, bottom: 0, trailing: page.safeAreaInsets.trailing)
      } action: { sides = $0 }
  }
}

/// A screen's title over its content, where it wraps and always on the folded Duo (`ScreenBarMetrics.titleWraps`).
struct ContentTitle: View {
  let title: LocalizedStringResource
  @Environment(\.dynamicTypeSize) private var typeSize

  init(_ title: LocalizedStringResource) { self.title = title }

  var body: some View {
    Text(title)
      // As large as the bar's own titles on the pages beside it, until the text is an accessibility size.
      .font(typeSize.isAccessibilitySize ? Tokens.Typography.heading : Tokens.Typography.largeTitle)
      .foregroundStyle(Palette.textPrimary)
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityAddTraits(.isHeader)
  }
}

/// The same as a pushed form's first row, on the screen's own ground.
struct FormTitle: View {
  let title: LocalizedStringResource

  init(_ title: LocalizedStringResource) { self.title = title }

  var body: some View {
    Section {
      ContentTitle(title)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }
  }
}

extension Screen where Leading == EmptyView {
  init(
    _ title: LocalizedStringResource, tab: AppTab? = nil, back: LocalizedStringResource? = nil,
    @ViewBuilder actions: () -> Actions, @ViewBuilder content: () -> Content
  ) {
    self.init(title, tab: tab, back: back, leading: { EmptyView() }, actions: actions, content: content)
  }
}

extension Screen where Leading == EmptyView, Actions == EmptyView {
  init(
    _ title: LocalizedStringResource, tab: AppTab? = nil, back: LocalizedStringResource? = nil,
    @ViewBuilder content: () -> Content
  ) {
    self.init(title, tab: tab, back: back, leading: { EmptyView() }, actions: { EmptyView() }, content: content)
  }
}

extension View {
  /// A tab's own screen: `title`, or the tab's name, as its title (and as the name a pushed screen's back shows,
  /// "‹ Home"), and the design's tab bar under it. Pushed screens have no tab bar, as on the
  /// design's Settings. With `barHidden` the screen has none either: the chart on the whole screen.
  func tabRoot(_ tab: AppTab, title: LocalizedStringResource? = nil, barHidden: Bool = false) -> some View {
    navigationTitle(Text(title ?? tab.title))
      // The tour's bar stands in the room above the tab bar, which ends at the bar's own top.
      .modifier(TabTourRoom(tab: tab))
      // A bar, not a plain inset: the scroll view under it gets the system's soft scroll edge.
      // Only the bar's room and that edge: the bar itself reaches into the home indicator's strip,
      // where nothing drawn in this inset gets a touch.
      .safeAreaBar(edge: .bottom, spacing: 0) {
        // The system counts only something drawn as a bar: with nothing but the hidden copy there, the
        // rows ran sharp under the tab bar down to the screen's edge.
        if !barHidden {
          TickrTabBar(fromEdge: false).hidden()
            .background(Palette.background.opacity(TickrTabBar.roomWash))
        }
      }
      // The bar sits lower than the space it reserves (it reaches into the home indicator's
      // strip): a gap more, so the last card ends clear of the bar instead of under its edge.
      .contentMargins(.bottom, barHidden ? .zero : Tokens.Space.l, for: .scrollContent)
      // The bar in the same place, in a layer that reaches the screen's edge: each tab takes a
      // touch over its whole height.
      .overlay {
        // Gone, not folded: a folded bar's buttons stay in the accessibility tree.
        if !barHidden {
          TickrTabBar(fromEdge: true)
            .reportsTop(of: tab)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .ignoresSafeArea(.container, edges: .bottom)
        }
      }
  }
}

extension AppTab {
  /// All tabs, in the order of the tab bar.
  static var ordered: [AppTab] { [.home, .positions, .chart, .activity, .lab] }

  /// The tab bar's tabs: every one while today is shown (`live`); a recorded day has no Positions,
  /// which are open now.
  static func shown(live: Bool) -> [AppTab] { live ? ordered : ordered.filter { $0 != .positions } }

  /// The tab's name in the tab bar.
  var title: LocalizedStringResource {
    switch self {
    case .home: return L10n.App.home
    case .positions: return L10n.App.positions
    case .chart: return L10n.App.chart
    case .activity: return L10n.App.activity
    case .lab: return L10n.App.lab
    }
  }

  /// The tab's outline glyph, the design's own drawing.
  var glyph: DesignGlyph {
    switch self {
    case .home: return .home
    case .positions: return .positions
    case .chart: return .chart
    case .activity: return .activity
    case .lab: return .lab
    }
  }

  /// The tab of a screen the tour's tips show on.
  init(_ screen: TourScreen) {
    switch screen {
    case .home: self = .home
    case .positions: self = .positions
    case .activity: self = .activity
    case .chart: self = .chart
    // Settings opens from Home.
    case .settings: self = .home
    }
  }

  /// The tour's name of this tab's screen; nil for a tab no tip shows on.
  var tourScreen: TourScreen? {
    switch self {
    case .home: return .home
    case .positions: return .positions
    case .activity: return .activity
    case .chart: return .chart
    case .lab: return nil
    }
  }

  /// The tab button's accessibility identifier (`AccessibilityID`).
  var identifier: String {
    switch self {
    case .home: return AccessibilityID.tabHome
    case .positions: return AccessibilityID.tabPositions
    case .chart: return AccessibilityID.tabChart
    case .activity: return AccessibilityID.tabActivity
    case .lab: return AccessibilityID.tabLab
    }
  }
}

/// The phone's bottom safe-area inset (the home indicator's strip), read once at the root: the tab
/// bar floats at the design's distance from the screen's edge rather than from the safe area.
extension EnvironmentValues {
  @Entry var screenBottomInset: CGFloat = 0
  /// The room the system's window buttons take in the top leading corner of an iPad window, under
  /// its safe area, in points; zero without them (`RootView`).
  @Entry var windowButtons: CGSize = .zero
  /// The system keeps a page's large title in the bar's own row: the folded Duo, whose clock stands
  /// beside the screens (`ScreenLayout.titleInBarRow`).
  @Entry var titleInBarRow = false
  /// Where each tab's bar's top edge is while it is on screen, kept by the app's root so that the
  /// command notice (`NoticeOverlay`) floats above the bar.
  @Entry var tabBarTops: Binding<[AppTab: CGFloat]> = .constant([:])
  /// The same tops as values, set by the root on each change, for views that follow them (the
  /// tour bar's room).
  @Entry var tabBarTopsShown: [AppTab: CGFloat] = [:]
  /// Where the last tab bar shown started, kept while a pushed screen covers it.
  @Entry var tabBarTopKept: CGFloat?
}

private struct TabBarTopReport: ViewModifier {
  let tab: AppTab
  @Environment(\.tabBarTops) private var tops
  /// Where the bar was last drawn: a tab shown again, or uncovered by a pushed screen, keeps its
  /// bar's place, so no geometry change reports it again.
  @State private var top: CGFloat?
  /// The bar is on screen: a tab switched away stays built, and its bar's moves report nothing.
  @State private var shown = false

  func body(content: Content) -> some View {
    content
      .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: {
        top = $0
        if shown { tops.wrappedValue[tab] = $0 }
      }
      .onAppear {
        shown = true
        guard let top else { return }
        tops.wrappedValue[tab] = top
      }
      // A pushed screen covers the tab's own screen and its bar.
      .onDisappear {
        shown = false
        tops.wrappedValue[tab] = nil
      }
  }
}

/// The tour bar's room on a pushed screen: its whole frame, down to where the tab bar it covers
/// last started, so the bar stands where it did over the tab bar.
private struct PushedTourRoom: ViewModifier {
  @Environment(\.tabBarTopKept) private var top

  func body(content: Content) -> some View {
    content.tourBarRoom(whole: true, bottom: top)
  }
}

/// The tour bar's room on a tab's own screen: down to where the tab's bar starts.
private struct TabTourRoom: ViewModifier {
  let tab: AppTab
  @Environment(\.tabBarTopsShown) private var tops

  func body(content: Content) -> some View {
    content.tourBarRoom(bottom: tops[tab])
  }
}

extension View {
  /// Takes the view off the screen while `folded` without taking it apart: no height, nothing
  /// drawn, tapped or read out.
  func folded(_ folded: Bool) -> some View {
    frame(height: folded ? .zero : nil, alignment: .top)
      .opacity(folded ? 0 : 1)
      .allowsHitTesting(!folded)
      .accessibilityHidden(folded)
  }

  /// Reports where this tab's bar starts while it is on screen (`EnvironmentValues.tabBarTops`).
  func reportsTop(of tab: AppTab) -> some View { modifier(TabBarTopReport(tab: tab)) }
}

/// The design's tab bar: a floating capsule on a blurred surface with a hairline and a soft shadow;
/// each tab an outline symbol over its name, the selected one in `textPrimary` on a quiet grey pill
/// that spans the tab's width, stays inside the bar and slides to the tab chosen next.
struct TickrTabBar: View {
  /// Height of the capsule, its distance from the screen's sides and bottom edge, in points.
  static let height: CGFloat = 58
  static let sideInset: CGFloat = 20
  static let bottomGap: CGFloat = 22
  /// Largest text size of the tab names.
  static let largestText = DynamicTypeSize.xLarge
  /// Least width of one tab, in points.
  static let tabWidth: CGFloat = 56
  /// The selected tab's pill: a share of `textPrimary`, a neutral grey in light and dark.
  static let selectedWash = 0.08
  /// The pill's identity in `pill`.
  static let pillID = "selected"
  /// The least opacity of a fill the system draws its soft scroll edge for (`tabRoot`); the eye does
  /// not see it.
  static let roomWash = 0.02
  /// At a compact height (an iPhone in landscape, IOS2Landscape board): the capsule's height and
  /// width, its distance from the screen's bottom edge, in points; each glyph beside its name.
  static let compactHeight: CGFloat = 46
  static let compactWidth: CGFloat = 440
  static let compactBottomGap: CGFloat = 4

  @Environment(AppModel.self) private var model
  /// Laid out down to the screen's edge, the bar a person sees; false for the hidden copy that keeps
  /// its room above the home indicator's strip and is nothing for the tour to point at.
  let fromEdge: Bool

  @Environment(\.screenBottomInset) private var bottomInset
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  /// The pill's one identity across the tabs, so a switch slides it instead of fading.
  @Namespace private var pill

  /// An iPhone in landscape: a shorter capsule in the middle, each glyph beside its name.
  private var compact: Bool { verticalSizeClass == .compact }

  var body: some View {
    let tabs = AppTab.shown(live: model.isLive)
    HStack(spacing: 0) {
      ForEach(tabs, id: \.self) { tab in
        button(tab).frame(maxWidth: .infinity)
      }
    }
    // The bar is as tall as its tallest tab, never taller: each tab's pill fills that height
    // (`maxHeight: .infinity` below), but the bar takes its own height, not the height
    // `safeAreaInset` offers. Without this the bar grew to the whole screen at large text sizes,
    // and the screen above it went wide, pushing the first tab off the left edge (layout sweep).
    .fixedSize(horizontal: false, vertical: true)
    // Only the bar animates a switch (the pill springs across, overshooting a little as the
    // system's does); the screens change at once.
    .animation(Tokens.Motion.pill, value: model.selectedTab)
    .animation(Tokens.Motion.pill, value: tabs)
    // The pill keeps this margin from the bar's edge on every side.
    .padding(Tokens.Space.xxs)
    .frame(minHeight: compact ? Self.compactHeight : Self.height)
    // In landscape a capsule in the middle, as on the board; a name that needs more than its
    // tab's width wraps to a second line beside its glyph, never cut.
    .frame(maxWidth: compact ? Self.compactWidth : .infinity)
    // The system's Liquid Glass, as the system tab bar: it bends and lights the screen under it.
    .glassEffect(.regular, in: Capsule())
    .padding(.horizontal, Self.sideInset)
    // From the screen's bottom edge, not from the top of the home indicator's strip.
    .padding(.bottom, (compact ? Self.compactBottomGap : Self.bottomGap) - (fromEdge ? 0 : bottomInset))
    // As the system tab bar: its names keep the tab label's fixed size (`Typography.tabLabel`),
    // and a long press shows a tab's name in the large-content viewer at accessibility sizes.
    .dynamicTypeSize(...Self.largestText)
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isTabBar)
  }

  private func button(_ tab: AppTab) -> some View {
    let selected = model.selectedTab == tab
    return Button {
      model.selectedTab = tab
    } label: {
      let layout = compact ? AnyLayout(HStackLayout(spacing: Tokens.Space.xs))
        : AnyLayout(VStackLayout(spacing: Tokens.Space.xs))
      layout {
        DesignGlyphView(tab.glyph, side: Tokens.Size.tabGlyph)
        Text(tab.title)
          .font(Tokens.Typography.tabLabel)
      }
      .foregroundStyle(selected ? Palette.textPrimary : Palette.textSecondary)
      .padding(.vertical, Tokens.Space.xs)
      // The name gets the tab's whole width (no side padding inside it), so the longest name
      // ("Posiciones" in Spanish) stays on one line; the pill spans the tab, at least `tabWidth` wide,
      // and the bar's own padding keeps it inside the bar.
      .frame(minWidth: Self.tabWidth, maxWidth: .infinity, maxHeight: .infinity)
      .background {
        if selected {
          Capsule().fill(Palette.textPrimary.opacity(Self.selectedWash))
            .matchedGeometryEffect(id: Self.pillID, in: pill)
        }
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityShowsLargeContentViewer {
      Label { Text(tab.title) } icon: { DesignGlyphView(tab.glyph, side: Tokens.Size.tabGlyph) }
    }
    .accessibilityAddTraits(selected ? [.isSelected] : [])
    .accessibilityIdentifier(tab.identifier)
    .background { if fromEdge, let screen = tab.tourScreen { Color.clear.tourTarget(.tab(screen)) } }
  }
}

/// The command notice floating at the bottom centre of the screen, above the design's tab bar when
/// one shows and above the home indicator on a pushed screen, with haptics: where the app's other
/// toasts are (the Mac and iPad command toast, the tour's), clear of the navigation bar, its back
/// button and the title; VoiceOver reads it out. Every notice leaves by itself after
/// `Tokens.Hold.noticeSeconds`. A swipe down dismisses it, following the finger; a touch holds it
/// while the finger is on it; a tap dismisses it too. A swipe that begins on it still scrolls the
/// list under it (`noticeTouches(_:dismiss:)`).
struct NoticeOverlay: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  /// Largest text size of the notice.
  static let largestText = DynamicTypeSize.accessibility1

  /// Top edge of the tab bar of each tab, in global coordinates, while that bar is on screen
  /// (`TickrTabBar` reports it; a pushed screen has none).
  let barTops: [AppTab: CGFloat]

  @Environment(AppModel.self) private var model
  @State private var refusals = Container.shared.holdRefusals()
  /// Where the notices stand and the finger on one (its timer waits meanwhile).
  @State private var touch = NoticeTouch()

  func body(content: Content) -> some View {
    content
      // Only the notice the finger was on goes.
      .noticeTouches($touch) { id in
        if model.notice?.id.uuidString == id { model.notice = nil }
        if let refusal = refusals.shown, refusal.id.uuidString == id { refusals.dismiss(refusal) }
      }
      .overlay {
        GeometryReader { proxy in
          // A refused hold's notice (`HoldRefusalNotice`) stands in the same place, over the
          // command notice when both show.
          VStack(spacing: Tokens.Space.s) {
            HoldRefusalNotice($touch)
            notice
          }
          .padding(.bottom, lift(above: proxy.frame(in: .global).maxY) + Tokens.Space.s)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
      }
      .animation(Tokens.Motion.standard, value: model.notice)
      // VoiceOver reads a new notice out, wherever the focus is.
      .onChange(of: model.notice) { _, new in
        if let new { AccessibilityNotification.Announcement(new.spoken).post() }
      }
      .sensoryFeedback(trigger: model.notice) { _, new in
        switch new?.tone {
        case .success: return .success
        case .failure: return .error
        case .info: return .impact(weight: .light)
        case nil: return nil
        }
      }
  }

  /// Points from the bottom of the safe area up to the shown tab's bar; 0 when no bar shows.
  private func lift(above safeBottom: CGFloat) -> CGFloat {
    guard let top = barTops[model.selectedTab] else { return 0 }
    return max(0, safeBottom - top)
  }

  @ViewBuilder
  private var notice: some View {
    if let notice = model.notice {
      VStack(spacing: Tokens.Space.xxs) {
        Text(verbatim: notice.text)
          .font(Tokens.Typography.subheadlineStrong)
          .foregroundStyle(color(notice.tone))
        if let detail = notice.detail {
          Text(verbatim: detail)
            .font(Tokens.Typography.caption)
            .foregroundStyle(Palette.textSecondary)
        }
      }
      .multilineTextAlignment(.center)
      .accessibilityElement(children: .combine)
      // A notice floats over the screen for a few seconds, and VoiceOver reads it out: past
      // `largestText` it grew to a band of three lines over the list it covers.
      .dynamicTypeSize(...Self.largestText)
      .padding(.horizontal, Tokens.Space.l)
      .padding(.vertical, Tokens.Space.m)
      .glassEffect(.regular, in: .notice)
      .floatingNotice($touch, id: notice.id.uuidString)
      .padding(.horizontal, Tokens.Space.xl)
      .transition(.moving(from: .bottom, reduceMotion: reduceMotion))
      .id(notice.id)
      // Keyed by the notice too: this modifier stands outside the `id` above, so a notice that
      // replaced one still on screen ("Stop bot: done" after "queued") kept the old timer,
      // which woke to a newer notice, left it, and nothing ever took it away.
      .task(id: NoticeTimer(notice: notice.id.uuidString, touching: touch.held == notice.id.uuidString)) {
        guard touch.held != notice.id.uuidString else { return }
        try? await Task.sleep(for: .seconds(Tokens.Hold.noticeSeconds))
        if !Task.isCancelled, model.notice?.id == notice.id { model.notice = nil }
      }
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { model.notice = nil }
      .accessibilityIdentifier(AccessibilityID.notice)
    }
  }

  private func color(_ tone: Notice.Tone) -> Color {
    switch tone {
    case .info: return Palette.infoText
    case .success: return Palette.profitText
    case .failure: return Palette.lossText
    }
  }
}

/// A settings row's leading icon, as iOS settings draw them: a white symbol on a small solid tile
/// in the row's tone. Decorative: the row's own label carries the meaning.
struct SettingsIcon: View {
  let systemImage: String
  let tone: Tone

  init(_ systemImage: String, tone: Tone) {
    self.systemImage = systemImage
    self.tone = tone
  }

  var body: some View {
    SymbolTile(systemImage, ink: Palette.sheen, fill: tone.fill)
  }
}

/// A settings section as the design's card: the section's label inside the card with its glowing
/// tick (and an accessory at the end, such as a state pill), the rows, and its note last. With a
/// `cardRise` step the whole card (rows and background) rises in as the screen's `step`-th block.
struct SettingsCard<Accessory: View, Content: View>: View {
  @Environment(\.cardRiseStep) private var step
  let title: LocalizedStringResource?
  var note: LocalizedStringResource?
  let accessory: Accessory
  let content: Content

  /// - Parameter title: nil where the card is alone on a screen that already says it.
  init(
    _ title: LocalizedStringResource?, note: LocalizedStringResource? = nil,
    @ViewBuilder accessory: () -> Accessory, @ViewBuilder content: () -> Content
  ) {
    self.title = title
    self.note = note
    self.accessory = accessory()
    self.content = content()
  }

  var body: some View {
    Section {
      if let title {
        SectionHeader(title) { accessory }
          .modifier(RiseStep(step: step))
      }
      Group {
        content
        if let note {
          InfoCaption(note)
        }
      }
      .modifier(RiseStep(step: step))
    }
    .listRowBackground(Palette.surface.modifier(RiseStep(step: step)))
  }
}

extension EnvironmentValues {
  /// Which block of its screen a `SettingsCard` rises in as (`rise(step:)`); nil stays still.
  @Entry var cardRiseStep: Int?
}

extension View {
  /// Makes the `SettingsCard` inside rise in as the screen's `step`-th block, rows and background
  /// together (a form's rows are separate views, so each row and its background rise alike).
  func cardRise(step: Int) -> some View { environment(\.cardRiseStep, step) }
}

/// `rise(step:)` when there is a step; still otherwise.
private struct RiseStep: ViewModifier {
  let step: Int?

  func body(content: Content) -> some View {
    if let step { content.rise(step: step) } else { content }
  }
}

/// A row inside a `SettingsCard` that a tip of the tour points at on its own: its content, its
/// background to the card's edges, and its scroll id.
private struct RowTour: ViewModifier {
  @Environment(\.cardRiseStep) private var step
  let target: TourTarget

  func body(content: Content) -> some View {
    content
      .tourTarget(target, part: true)
      // The tour scrolls a form to a row's own id, outermost on the row: a mark inside a row the
      // form has not built yet is unknown to it.
      .tourScrollID(target)
      // The background marks the row to the cell's edges: a form insets the content from them.
      .listRowBackground(Palette.surface.modifier(RiseStep(step: step)).tourTarget(target, part: true))
  }
}

extension View {
  /// Marks one row of a `SettingsCard` as what the tour's tips with `target` point at.
  func rowTour(_ target: TourTarget) -> some View { modifier(RowTour(target: target)) }
}

extension SettingsCard where Accessory == EmptyView {
  init(_ title: LocalizedStringResource?, note: LocalizedStringResource? = nil, @ViewBuilder content: () -> Content) {
    self.init(title, note: note, accessory: { EmptyView() }, content: content)
  }
}

/// A form row with a `SettingsIcon` in front of its label, an optional line under the label, and
/// any value view after it.
struct SettingsRow<Value: View, Subtitle: View>: View {
  let label: Text
  let systemImage: String
  let tone: Tone
  let value: Value
  let subtitle: Subtitle

  init(
    _ label: LocalizedStringResource, systemImage: String, tone: Tone, @ViewBuilder value: () -> Value,
    @ViewBuilder subtitle: () -> Subtitle
  ) {
    self.init(Text(label), systemImage: systemImage, tone: tone, value: value, subtitle: subtitle)
  }

  /// A row whose label is already localized (a state written in sentence case).
  init(
    _ label: Text, systemImage: String, tone: Tone, @ViewBuilder value: () -> Value,
    @ViewBuilder subtitle: () -> Subtitle
  ) {
    self.label = label
    self.systemImage = systemImage
    self.tone = tone
    self.value = value()
    self.subtitle = subtitle()
  }

  var body: some View {
    // The value beside the label while the label's words fit whole on its line; at the largest
    // text sizes the value goes under the label, so no word is hyphenated to make room for it.
    ViewThatFits(in: .horizontal) {
      LabeledContent {
        value.fixedSize()
      } label: {
        labelView(whole: true)
      }
      // The value under a label that keeps its line and its icon, so the row still reads as its
      // neighbours whose value fits beside the label.
      Label {
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          words(whole: true)
          value.fixedSize()
        }
      } icon: {
        SettingsIcon(systemImage, tone: tone)
      }
      // The icon over the label too, so the label has the row's whole width for its words.
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        SettingsIcon(systemImage, tone: tone)
        words(whole: false)
        value
      }
    }
  }

  /// The icon and the label with its line under it; `whole`, the label holds one line.
  private func labelView(whole: Bool) -> some View {
    Label {
      words(whole: whole)
    } icon: {
      SettingsIcon(systemImage, tone: tone)
    }
  }

  /// The label over its line; `whole`, the label holds one line.
  private func words(whole: Bool) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      label
        .fixedSize(horizontal: whole, vertical: true)
      subtitle
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
    }
  }
}

extension SettingsRow where Subtitle == EmptyView {
  init(_ label: LocalizedStringResource, systemImage: String, tone: Tone, @ViewBuilder value: () -> Value) {
    self.init(label, systemImage: systemImage, tone: tone, value: value) { EmptyView() }
  }
}

extension View {
  /// Sets what every `ReadFailureNote` below says: while the link to the bot is down, cards wait
  /// calmly and leave the failure to the connection banner.
  func readFailureContext(_ model: AppModel) -> some View {
    environment(\.readFailureContext, ReadFailureContext(
      connectionDown: model.connectionState.failure != nil,
      noData: model.connectionState.isNeverConnected,
      detailsLabel: ConnectionMessage.detailsLabel, waiting: ConnectionMessage.waiting))
  }
}

/// The column a view of `BoardColumns` stands in when the board has two columns (an iPhone in
/// landscape); in one column every view stands in its written order.
enum BoardColumn {
  case leading, trailing
  /// Whichever of the two is shorter with the views written before this one; the trailing one
  /// where they are as tall.
  case shorter
}

/// `BoardColumns` reads each view's column from here; a view without one stands in the leading
/// column.
private struct BoardColumnKey: LayoutValueKey {
  static let defaultValue = BoardColumn.leading
}

extension View {
  /// Puts this view in `column` of the enclosing `BoardColumns` when it has two columns. On a
  /// `Group` it puts each of the group's views there.
  func boardColumn(_ column: BoardColumn) -> some View {
    layoutValue(key: BoardColumnKey.self, value: column)
  }
}

/// A screen's content in one column (portrait) or two (an iPhone in landscape), as one layout:
/// the same views move between the two arrangements instead of being built again. With an `if`
/// between a VStack and an HStack every view on the screen was made anew on each turn of the
/// phone (the chart and its Swift Charts marks included), which took longer than the rotation:
/// the system turned the old picture, the rest of the window stayed black until the new views
/// drew, and then the layout jumped. Kept views also keep their state (the chart's zoom) and move
/// with the rotation's own animation.
///
/// In one column the views stack in order, each offered the whole width, leading-aligned, as a
/// `VStack(alignment: .leading)`. In two columns each view stands in its `boardColumn`, in the
/// same order; the columns stand side by side, top-aligned.
struct BoardColumns: Layout {
  /// Two columns (an iPhone in landscape) or one.
  var twoColumns: Bool
  /// The gap between views in a column and between the columns, in points.
  var spacing: CGFloat
  /// The leading column's width in two columns, in points; nil splits the width evenly.
  var leadingWidth: CGFloat?

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let frames = frames(width: proposal.width, subviews: subviews)
    let width = proposal.width ?? frames.map(\.maxX).max() ?? 0
    return CGSize(width: width, height: frames.map(\.maxY).max() ?? 0)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for (subview, frame) in zip(subviews, frames(width: bounds.width, subviews: subviews)) {
      subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
        proposal: ProposedViewSize(width: frame.width, height: nil))
    }
  }

  /// Each view's frame from the board's top leading corner: offered its column's width, as tall as
  /// it is at that width, under the view before it in its column.
  private func frames(width: CGFloat?, subviews: Subviews) -> [CGRect] {
    let columns = columnFrames(width: width)
    var tops = [BoardColumn.leading: CGFloat.zero, .trailing: .zero]
    return subviews.map { subview in
      let column = Self.column(twoColumns ? subview[BoardColumnKey.self] : .leading, tops: tops)
      let x = columns[column]?.x ?? 0
      let offered = columns[column]?.width
      let size = subview.sizeThatFits(ProposedViewSize(width: offered, height: nil))
      let top = tops[column] ?? 0
      tops[column] = top + size.height + spacing
      return CGRect(x: x, y: top, width: offered ?? size.width, height: size.height)
    }
  }

  /// The column a view written for `wanted` stands in, with the columns filled down to `tops`.
  static func column(_ wanted: BoardColumn, tops: [BoardColumn: CGFloat]) -> BoardColumn {
    guard wanted == .shorter else { return wanted }
    return (tops[.trailing] ?? 0) <= (tops[.leading] ?? 0) ? .trailing : .leading
  }

  /// Where each column starts and how wide it is (nil: as wide as its views want).
  private func columnFrames(width: CGFloat?) -> [BoardColumn: (x: CGFloat, width: CGFloat?)] {
    guard twoColumns, let width else { return [.leading: (0, width), .trailing: (0, width)] }
    let leading = leadingWidth ?? (width - spacing) / 2
    return [.leading: (0, leading), .trailing: (leading + spacing, width - leading - spacing)]
  }
}

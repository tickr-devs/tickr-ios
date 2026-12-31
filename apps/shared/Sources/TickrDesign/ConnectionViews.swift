import SwiftUI
import TickrKit

/// Fixed parts of the connection views (board ConnState, mockup v302).
enum ConnectionLook {
  /// How often the countdowns and the times move on, in seconds.
  static let tickSeconds = 1.0
  /// Side and corner radius of the hero's icon tile, in points (the board's 46 and 14 px).
  static let heroSide: CGFloat = 46
  static let heroRadius: CGFloat = 14
  /// Side and corner radius of a chain node's tile, the side of its badge and how far the badge
  /// stands out of the tile's corner, in points (the board's 42, 13, 18 and 5 px).
  static let nodeSide: CGFloat = 42
  static let nodeRadius: CGFloat = 13
  static let badgeSide: CGFloat = 18
  static let badgeOutset: CGFloat = 5
  /// Width a chain node's value wraps at, in points (the board's 74 px column).
  static let nodeWidth: CGFloat = 74
  /// Seconds "Connected" shows before the sheet closes and the state leaves.
  static let connectedSeconds = 1.0
  /// Fonts: the hero's title (the board's 16 px semibold) and line (13.5 px), a node's name
  /// (11.5 px semibold) and value (10.5 px).
  static let heroTitle = Font.headline
  static let heroLine = Font.subheadline
  static let nodeName = Font.caption.weight(.semibold)
  static let nodeValue = Font.caption2
  /// The header's state (board PSockConn): its title as large as the wordmark's line allows and
  /// its time under it.
  static let headerTitle = Font.title3.weight(.bold)
  static let headerLine = Font.footnote
  /// Largest text size of the title: past it "Connecting…" is wider than a phone and broke before
  /// its dots.
  static let largestTitle = DynamicTypeSize.accessibility3
  /// Points from the title's baseline up to the middle of its lowercase letters at the default
  /// text size (half the x-height of the 20 pt title), where the dot's centre sits.
  static let indicatorLift: CGFloat = 5
  /// Symbols: the hero's per state, a badge's per health, the safe card's, Try now's,
  /// Connected's and Open Settings'.
  static let failingSymbol = "exclamationmark.icloud"
  static let reconnectingSymbol = "arrow.triangle.2.circlepath"
  static let slowSymbol = "tortoise"
  static let waitSymbol = "hourglass"
  static let offlineSymbol = "wifi.slash"
  static let signInSymbol = "key"
  static let noStatusSymbol = "cpu"
  static let okBadge = "checkmark"
  static let warningBadge = "exclamationmark"
  static let failingBadge = "xmark"
  static let unknownBadge = "questionmark"
  static let safeSymbol = "checkmark.shield"
  static let tryNowSymbol = "arrow.clockwise"
  static let connectedSymbol = "checkmark"
  static let settingsSymbol = "gearshape"
}

public extension ConnectionMessage.Health {
  /// The tone's fill: green, amber, pink or a quiet grey.
  var tint: Color {
    switch self {
    case .ok: Palette.profit
    case .warning: Palette.warning
    case .failing: Palette.loss
    case .unknown: Palette.textQuaternary
    }
  }

  /// The tone's text colour.
  var text: Color {
    switch self {
    case .ok: Palette.profitText
    case .warning: Palette.warningText
    case .failing: Palette.lossText
    case .unknown: Palette.textTertiary
    }
  }

  internal var badge: String {
    switch self {
    case .ok: ConnectionLook.okBadge
    case .warning: ConnectionLook.warningBadge
    case .failing: ConnectionLook.failingBadge
    case .unknown: ConnectionLook.unknownBadge
    }
  }
}

extension ConnectionMessage {
  /// The hero's symbol.
  var heroSymbol: String {
    switch kind {
    case .reconnecting: ConnectionLook.reconnectingSymbol
    case .slow: ConnectionLook.slowSymbol
    case .notAnswering: ConnectionLook.failingSymbol
    case .offline: ConnectionLook.offlineSymbol
    case .wait: ConnectionLook.waitSymbol
    case .signedOut, .notConfigured: ConnectionLook.signInSymbol
    case .noBotStatus: ConnectionLook.noStatusSymbol
    }
  }
}

/// The link's state as the header's title (board PSockConn, variant D): in the wordmark's place on
/// the iPhone's Home, in the bar's row on its other screens, and at the top of the page on the Chart
/// tab and where the bar has no room. A spinner while the app reconnects by
/// itself, a still dot in the state's tone otherwise; "Connecting…" or "No connection" in the
/// wordmark's size, the time the screens show under it ("showing 10:42", "since 10:42 · Try now
/// ›"). While the link is live nothing shows (`ConnectionPresenter`): only a lost link speaks.
public struct ConnectionTitle: View {
  /// Accessibility id of the title, and of the Mac's and the iPad's status line while it shows a
  /// state.
  public static let id = "connection-state"
  let message: ConnectionMessage
  /// How far above the title's first baseline the dot's or spinner's centre sits: the middle of
  /// its lowercase letters, so the dot stays on the first line when the title wraps.
  @ScaledMetric(relativeTo: .title3) private var lift = ConnectionLook.indicatorLift

  public init(_ message: ConnectionMessage) {
    self.message = message
  }

  public var body: some View {
    // A value, not the main actor's property: the alignment guide's closure is Sendable.
    let lift = self.lift
    return HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
      Group {
        if message.reconnectsItself {
          ProgressView()
            .controlSize(.small)
            .tint(message.health.text)
        } else {
          Circle()
            .fill(message.health.tint)
            .frame(width: Tokens.Size.dot, height: Tokens.Size.dot)
        }
      }
      .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + lift }
      VStack(alignment: .leading, spacing: 0) {
        Text(message.headerTitle)
          .font(ConnectionLook.headerTitle)
          .foregroundStyle(Palette.textPrimary)
          .dynamicTypeSize(...ConnectionLook.largestTitle)
        if let line = message.headerLine {
          Text(line)
            .font(ConnectionLook.headerLine)
            .monospacedDigit()
            .foregroundStyle(Palette.textTertiary)
        }
      }
      // Wraps rather than cuts at the top of a screen's content. In a bar item, which is offered
      // almost no width, the caller fixes its size both ways (`ScreenBar`).
      .fixedSize(horizontal: false, vertical: true)
    }
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier(Self.id)
  }
}

/// What the link's state opens, and keeps open: the face (the header's title, the status line) as a
/// button, and the Connection sheet on a phone-wide screen or its popover on the iPad and the Mac.
/// When the link comes back while it is open, it shows "Connected" for a moment, then closes and
/// the face leaves; until then the face keeps the last state, so nothing jumps under the finger.
/// While the link is fine it shows `idle` (the Mac's "updated 3 s ago"), or nothing. A caller with
/// something more urgent to say than the link has `idle` shown over it (`covered`).
public struct ConnectionPresenter<Face: View, Idle: View>: View {
  let message: ConnectionMessage?
  let covered: Bool
  let popover: Bool
  let tryNow: @MainActor () async -> Bool
  let signIn: @MainActor () async -> Void
  let openSettings: (@MainActor () -> Void)?
  let opened: @MainActor (Bool) -> Void
  let face: (ConnectionMessage) -> Face
  let idle: Idle
  @State private var shown: ConnectionMessage?
  @State private var open = false
  /// The link came back while the sheet was open: it says so before it closes.
  @State private var recovered = false

  /// - Parameters:
  ///   - message: the link's state now; nil while it is fine.
  ///   - covered: `idle` shows in place of the state; an open sheet keeps the state till it closes.
  ///   - popover: the details as a popover (iPad, Mac), else as a sheet (iPhone).
  ///   - tryNow: reads /status now, at most `ReadFailures.tryLimitSeconds`; true when it answered.
  ///   - signIn: opens the sign-in (an ended sign-in).
  ///   - openSettings: opens the device's Settings (no network); nil where there is none to open.
  ///   - opened: told when the sheet opens and when it has closed.
  ///   - face: how the state shows on the screen.
  ///   - idle: what shows while the link is fine.
  public init(
    _ message: ConnectionMessage?,
    covered: Bool = false,
    popover: Bool,
    tryNow: @escaping @MainActor () async -> Bool,
    signIn: @escaping @MainActor () async -> Void,
    openSettings: (@MainActor () -> Void)? = nil,
    opened: @escaping @MainActor (Bool) -> Void = { _ in },
    @ViewBuilder face: @escaping (ConnectionMessage) -> Face,
    @ViewBuilder idle: () -> Idle
  ) {
    self.message = message
    self.covered = covered
    self.popover = popover
    self.tryNow = tryNow
    self.signIn = signIn
    self.openSettings = openSettings
    self.opened = opened
    self.face = face
    self.idle = idle()
  }

  public var body: some View {
    // The state now; only an open sheet keeps the one it opened with (`shown`), so a face
    // never waits on a change it missed while its screen was off (a tab not on screen).
    Group {
      if let face = open ? shown ?? message : covered ? nil : message {
        presented(face)
      } else {
        idle
      }
    }
    .onAppear { shown = message }
    .onChange(of: message) { _, new in follow(new) }
    .onChange(of: open) { _, isOpen in
      opened(isOpen)
      guard !isOpen, message == nil else { return }
      shown = nil
      recovered = false
    }
  }

  /// A new state shows at once; the link coming back lets the face go, after "Connected" when
  /// the sheet is open.
  private func follow(_ new: ConnectionMessage?) {
    guard new == nil else {
      shown = new
      recovered = false
      return
    }
    guard open else {
      shown = nil
      return
    }
    recovered = true
    Task {
      try? await Task.sleep(for: .seconds(ConnectionLook.connectedSeconds))
      if message == nil { open = false }
    }
  }

  @ViewBuilder private func presented(_ shown: ConnectionMessage) -> some View {
    let button = Button {
      open = true
    } label: {
      face(shown)
    }
    .buttonStyle(.plain)
    let isOpen = $open
    let panel = ConnectionPanel(message: shown, recovered: recovered, tryNow: tryNow, signIn: signIn,
      openSettings: openSettings) { isOpen.wrappedValue = false }
    let sheet = CardSheet(title: ConnectionMessage.sheetTitle, subtitle: nil, close: { isOpen.wrappedValue = false },
      rows: { panel })
    if popover {
      button.popover(isPresented: $open, arrowEdge: .bottom) { sheet.inPopover() }
    } else {
      button.sheet(isPresented: $open) { sheet }
    }
  }
}

public extension ConnectionPresenter where Idle == EmptyView {
  /// The same, showing nothing while the link is fine (the iPhone's title).
  init(
    _ message: ConnectionMessage?,
    popover: Bool,
    tryNow: @escaping @MainActor () async -> Bool,
    signIn: @escaping @MainActor () async -> Void,
    openSettings: (@MainActor () -> Void)? = nil,
    opened: @escaping @MainActor (Bool) -> Void = { _ in },
    @ViewBuilder face: @escaping (ConnectionMessage) -> Face
  ) {
    self.init(message, popover: popover, tryNow: tryNow, signIn: signIn, openSettings: openSettings, opened: opened,
      face: face, idle: { EmptyView() })
  }
}

import SwiftUI
import TickrKit

/// Fixed parts of the connection views (board ConnState, mockup v302).
enum ConnectionLook {
  /// How often the countdowns and the times move on, in seconds.
  static let tickSeconds = 1.0
  /// Side of the capsule's countdown ring and the width of its stroke, in points (the board's 18
  /// and 2.5 px).
  static let ringSide: CGFloat = 18
  static let ringStroke: CGFloat = 2.5
  /// Where the ring starts emptying: twelve o'clock.
  static let ringStart = Angle.degrees(-90)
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
  /// Seconds "Connected" shows before the sheet closes and the capsule leaves.
  static let connectedSeconds = 1.0
  /// Fonts: the hero's title (the board's 16 px semibold) and line (13.5 px), a node's name
  /// (11.5 px semibold) and value (10.5 px), the capsule's word (14 px semibold).
  static let heroTitle = Font.headline
  static let heroLine = Font.subheadline
  static let nodeName = Font.caption.weight(.semibold)
  static let nodeValue = Font.caption2
  static let word = Font.subheadline.weight(.semibold)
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

/// The link's state as a capsule (board ConnState): under the iPhone's header, full width, and in
/// the iPad's navigation bar. A pulsing dot in the state's tone, the state's word, a ring counting
/// down to the next read with its time, and a chevron: the Connection sheet or popover is one tap
/// away (`ConnectionPresenter`).
public struct ConnectionCapsule: View {
  /// Accessibility id of the capsule, and of the Mac's status line while it shows a state.
  public static let id = "connection-state"
  let message: ConnectionMessage
  let wide: Bool

  /// - Parameters:
  ///   - message: the state to show.
  ///   - wide: the capsule takes the width it is offered (under the iPhone's header).
  public init(_ message: ConnectionMessage, wide: Bool = true) {
    self.message = message
    self.wide = wide
  }

  public var body: some View {
    TimelineView(.periodic(from: .now, by: ConnectionLook.tickSeconds)) { context in
      HStack(spacing: Tokens.Space.s) {
        PulseDot(message.health.tint, size: Tokens.Size.dot, pulsing: message.health != .unknown)
        Text(message.word)
          .font(ConnectionLook.word)
          .fixedSize(horizontal: false, vertical: true)
        if wide { Spacer(minLength: Tokens.Space.s) }
        if message.countsDown, let until = message.nextTry, let left = message.secondsLeft(now: context.date) {
          CountdownRing(until: until, now: context.date, tint: message.health.text)
          Text(verbatim: ConnectionCountdown.text(seconds: left))
            .font(Tokens.Typography.calloutMono)
            .monospacedDigit()
            .contentTransition(.numericText(countsDown: true))
        }
        Chevron()
      }
    }
    .foregroundStyle(message.health.text)
    .padding(.vertical, Tokens.Space.s)
    .padding(.leading, Tokens.Space.m)
    .padding(.trailing, Tokens.Space.m)
    .frame(maxWidth: wide ? .infinity : nil, alignment: .leading)
    .background(message.health.tint.opacity(Tokens.Opacity.glow), in: Capsule())
    .overlay(Capsule().strokeBorder(message.health.tint.opacity(Tokens.Opacity.border), lineWidth: Tokens.Stroke.thin))
    .contentShape(Capsule())
    .accessibilityElement(children: .combine)
    .accessibilityIdentifier(Self.id)
  }
}

/// A ring that empties as the next read comes near: full when its countdown starts, empty at its
/// end, one step a second.
struct CountdownRing: View {
  let until: Date
  let now: Date
  let tint: Color
  /// Seconds the countdown to `until` ran when it started.
  @State private var span: TimeInterval = 0

  var body: some View {
    let left = max(0, until.timeIntervalSince(now))
    let fraction = span > 0 ? min(1, left / span) : 0
    ZStack {
      Circle().stroke(tint.opacity(Tokens.Opacity.faint), lineWidth: ConnectionLook.ringStroke)
      Circle()
        .trim(from: 0, to: fraction)
        .stroke(tint, style: StrokeStyle(lineWidth: ConnectionLook.ringStroke, lineCap: .round))
        .rotationEffect(ConnectionLook.ringStart)
    }
    .frame(width: ConnectionLook.ringSide, height: ConnectionLook.ringSide)
    .animation(.linear(duration: ConnectionLook.tickSeconds), value: fraction)
    .onAppear { span = max(0, until.timeIntervalSince(now)) }
    .onChange(of: until) { _, new in span = max(0, new.timeIntervalSince(now)) }
    .accessibilityHidden(true)
  }
}

/// What the link's state opens, and keeps open: the face (the capsule, the Mac's status line) as a
/// button, and the Connection sheet on a phone-wide screen or its popover on the iPad and the Mac.
/// When the link comes back while it is open, it shows "Connected" for a moment, then closes and
/// the face leaves; until then the face keeps the last state, so nothing jumps under the finger.
/// While the link is fine it shows `idle` (the Mac's "updated 3 s ago"), or nothing.
public struct ConnectionPresenter<Face: View, Idle: View>: View {
  let message: ConnectionMessage?
  let popover: Bool
  let tryNow: @MainActor () async -> Bool
  let signIn: @MainActor () async -> Void
  let openSettings: (@MainActor () -> Void)?
  let face: (ConnectionMessage) -> Face
  let idle: Idle
  @State private var shown: ConnectionMessage?
  @State private var open = false
  /// The link came back while the sheet was open: it says so before it closes.
  @State private var recovered = false

  /// - Parameters:
  ///   - message: the link's state now; nil while it is fine.
  ///   - popover: the details as a popover (iPad, Mac), else as a sheet (iPhone).
  ///   - tryNow: reads /status now, at most `ReadFailures.tryLimitSeconds`; true when it answered.
  ///   - signIn: opens the sign-in (an ended sign-in).
  ///   - openSettings: opens the device's Settings (no network); nil where there is none to open.
  ///   - face: how the state shows on the screen.
  ///   - idle: what shows while the link is fine.
  public init(
    _ message: ConnectionMessage?,
    popover: Bool,
    tryNow: @escaping @MainActor () async -> Bool,
    signIn: @escaping @MainActor () async -> Void,
    openSettings: (@MainActor () -> Void)? = nil,
    @ViewBuilder face: @escaping (ConnectionMessage) -> Face,
    @ViewBuilder idle: () -> Idle
  ) {
    self.message = message
    self.popover = popover
    self.tryNow = tryNow
    self.signIn = signIn
    self.openSettings = openSettings
    self.face = face
    self.idle = idle()
  }

  public var body: some View {
    Group {
      if let shown {
        presented(shown)
      } else {
        idle
      }
    }
    .onAppear { shown = message }
    .onChange(of: message) { _, new in follow(new) }
    .onChange(of: open) { _, isOpen in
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
  /// The same, showing nothing while the link is fine (the iPhone's capsule).
  init(
    _ message: ConnectionMessage?,
    popover: Bool,
    tryNow: @escaping @MainActor () async -> Bool,
    signIn: @escaping @MainActor () async -> Void,
    openSettings: (@MainActor () -> Void)? = nil,
    @ViewBuilder face: @escaping (ConnectionMessage) -> Face
  ) {
    self.init(message, popover: popover, tryNow: tryNow, signIn: signIn, openSettings: openSettings, face: face,
      idle: { EmptyView() })
  }
}

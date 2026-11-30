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
    let sheet = CardSheet(title: ConnectionMessage.sheetTitle, subtitle: nil, close: { isOpen.wrappedValue = false }) {
      panel
    }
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
    self.init(message, popover: popover, tryNow: tryNow, signIn: signIn, openSettings: openSettings, face: face) {
      EmptyView()
    }
  }
}

/// The Connection sheet's content (board ConnState): what happened in plain words, the chain from
/// this device to the broker with where it breaks, "Your trades are safe" when the last answer
/// showed it, one main button, the tries so far, and the raw failure only behind "Show technical
/// details".
struct ConnectionPanel: View {
  let message: ConnectionMessage
  let recovered: Bool
  let tryNow: @MainActor () async -> Bool
  let signIn: @MainActor () async -> Void
  let openSettings: (@MainActor () -> Void)?
  let close: @MainActor () -> Void
  @State private var technical = false
  @State private var signingIn = false

  var body: some View {
    TimelineView(.periodic(from: .now, by: ConnectionLook.tickSeconds)) { context in
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        hero(now: context.date)
        ConnectionChain(nodes: message.chain(now: context.date))
        if let safe = message.safeLine { safeCard(safe) }
        actions(now: context.date)
        if let footer = message.footer(now: context.date), !recovered {
          Text(footer)
            .font(Tokens.Typography.captionMono)
            .monospacedDigit()
            .foregroundStyle(Palette.textTertiary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .fixedSize(horizontal: false, vertical: true)
        }
        if let reason = message.reason { technicalDetails(reason) }
      }
    }
  }

  private func hero(now: Date) -> some View {
    let tint = message.health.tint
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
    return HStack(spacing: Tokens.Space.m) {
      Image(systemName: message.heroSymbol)
        .font(Tokens.Typography.headerSymbol)
        .foregroundStyle(Palette.onAccent)
        .frame(width: ConnectionLook.heroSide, height: ConnectionLook.heroSide)
        .background(tint, in: RoundedRectangle(cornerRadius: ConnectionLook.heroRadius, style: .continuous))
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        Text(message.title)
          .font(ConnectionLook.heroTitle)
          .foregroundStyle(Palette.textPrimary)
        Text(message.line(now: now))
          .font(ConnectionLook.heroLine)
          .monospacedDigit()
          .foregroundStyle(Palette.textSecondary)
      }
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityElement(children: .combine)
    }
    .padding(Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(tint.opacity(Tokens.Opacity.wash), in: shape)
    .overlay(shape.strokeBorder(tint.opacity(Tokens.Opacity.border), lineWidth: Tokens.Stroke.thin))
  }

  private func safeCard(_ line: LocalizedStringResource) -> some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous)
    return HStack(alignment: .top, spacing: Tokens.Space.s) {
      Image(systemName: ConnectionLook.safeSymbol)
        .font(Tokens.Typography.headerSymbol)
        .foregroundStyle(Palette.profitText)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        Text(ConnectionMessage.safeTitle)
          .font(Tokens.Typography.button)
          .foregroundStyle(Palette.profitText)
        Text(line)
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.textSecondary)
      }
      .fixedSize(horizontal: false, vertical: true)
    }
    .padding(Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Palette.profit.opacity(Tokens.Opacity.wash), in: shape)
    .overlay(shape.strokeBorder(Palette.profit.opacity(Tokens.Opacity.border), lineWidth: Tokens.Stroke.thin))
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder private func actions(now: Date) -> some View {
    if recovered {
      TryNowButton(message: message, now: now, recovered: true, tryNow: tryNow, connected: close)
    } else {
      switch message.action {
      case .tryNow:
        TryNowButton(message: message, now: now, recovered: false, tryNow: tryNow, connected: close)
      case .signIn:
        Button {
          signingIn = true
          Task {
            await signIn()
            signingIn = false
          }
        } label: {
          Text(ConnectionMessage.signIn).frame(maxWidth: .infinity)
        }
        .buttonStyle(.action(.primary, size: .large))
        .inFlight(signingIn ? Text(ConnectionMessage.signIn) : nil)
      case nil:
        EmptyView()
      }
      if message.kind == .offline, let openSettings {
        Button { openSettings() } label: {
          Label { Text(ConnectionMessage.openSettings) } icon: { Image(systemName: ConnectionLook.settingsSymbol) }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.action(.secondary, size: .large))
      }
    }
  }

  private func technicalDetails(_ reason: String) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      Button {
        withAnimation(Tokens.Motion.quick) { technical.toggle() }
      } label: {
        Text(ConnectionMessage.technicalDetails)
      }
      .buttonStyle(.action(.ghost, size: .compact))
      .frame(maxWidth: .infinity)
      if technical {
        Text(verbatim: reason)
          .font(Tokens.Typography.captionMono)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize(horizontal: false, vertical: true)
          .textSelection(.enabled)
      }
    }
  }
}

/// Try now's whole cycle (board ConnState): a press shrinks it a little, then the same-width
/// button turns its spinner and "Trying…" (no second tap) for at most
/// `ReadFailures.tryLimitSeconds`. An answer turns it green "Connected" over "Back online · data
/// is live again", and the sheet closes a moment later; no answer shows a pink line with the next
/// automatic try, shakes it once, and the button is ready again at once. Never a bare disabled
/// look.
struct TryNowButton: View {
  enum Phase {
    case ready, trying, connected, failed
  }

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let message: ConnectionMessage
  let now: Date
  /// The link came back by itself while the sheet was open.
  let recovered: Bool
  let tryNow: @MainActor () async -> Bool
  let connected: @MainActor () -> Void
  @State private var phase = Phase.ready
  @State private var failures = 0
  @State private var answers = 0

  var body: some View {
    let done = recovered || phase == .connected
    VStack(spacing: Tokens.Space.s) {
      if done {
        outcome(Text(ConnectionMessage.backOnline), tone: Palette.profit, text: Palette.profitText)
      } else if phase == .failed {
        failedLine
      }
      Button(action: press) {
        Group {
          if done {
            Label { Text(ConnectionMessage.connected) } icon: { Image(systemName: ConnectionLook.connectedSymbol) }
          } else {
            Label { Text(ConnectionMessage.tryNow) } icon: { Image(systemName: ConnectionLook.tryNowSymbol) }
          }
        }
        .frame(maxWidth: .infinity)
      }
      .buttonStyle(.action(done ? .success : .primary, size: .large))
      .inFlight(phase == .trying && !done ? Text(ConnectionMessage.trying) : nil)
      .allowsHitTesting(!done)
    }
    .sensoryFeedback(.success, trigger: answers)
    .sensoryFeedback(.error, trigger: failures)
  }

  /// The pink line of a try that got no answer, shaken once as it comes (none with Reduce Motion).
  private var failedLine: some View {
    let still = reduceMotion
    return outcome(Text(message.stillNoAnswer(now: now)), tone: Palette.loss, text: Palette.lossText)
      .keyframeAnimator(initialValue: CGFloat.zero, trigger: failures) { view, x in
        view.offset(x: still ? 0 : x)
      } keyframes: { _ in
        let step = Tokens.Hold.refuseSeconds / Double(Tokens.Hold.refuseShake.count)
        let shake = Tokens.Hold.refuseShake
        KeyframeTrack {
          LinearKeyframe(shake[0], duration: step)
          LinearKeyframe(shake[1], duration: step)
          LinearKeyframe(shake[2], duration: step)
          LinearKeyframe(shake[3], duration: step)
          LinearKeyframe(shake[4], duration: step)
        }
      }
  }

  private func outcome(_ words: Text, tone: Color, text: Color) -> some View {
    words
      .font(Tokens.Typography.buttonCompact)
      .monospacedDigit()
      .foregroundStyle(text)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.vertical, Tokens.Space.s)
      .padding(.horizontal, Tokens.Space.m)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(tone.opacity(Tokens.Opacity.wash), in: RoundedRectangle(cornerRadius: Tokens.Radius.medium))
      .transition(.opacity)
  }

  private func press() {
    guard phase != .trying, phase != .connected else { return }
    phase = .trying
    Task {
      let answered = await tryNow()
      withAnimation(Tokens.Motion.quick) { phase = answered ? .connected : .failed }
      guard answered else {
        failures += 1
        return
      }
      answers += 1
      try? await Task.sleep(for: .seconds(ConnectionLook.connectedSeconds))
      connected()
    }
  }
}

/// The chain This iPhone → api.tickr.bot → Bot → Broker (board ConnState): each node a tile with its
/// symbol and a badge for how it stands, its name and its state under it; the link after a node
/// solid while it holds, dashed where it breaks or cannot be told.
struct ConnectionChain: View {
  let nodes: [ConnectionMessage.Node]

  var body: some View {
    HStack(alignment: .top, spacing: 0) {
      ForEach(nodes.indices, id: \.self) { index in
        if index > 0 { link(after: nodes[index - 1].health) }
        node(nodes[index])
      }
    }
    .frame(maxWidth: .infinity)
  }

  private func node(_ node: ConnectionMessage.Node) -> some View {
    let failing = node.health == .failing
    return VStack(spacing: Tokens.Space.xs) {
      Image(systemName: node.symbol)
        .font(Tokens.Typography.symbol)
        .foregroundStyle(failing ? Palette.lossText : Palette.textSecondary)
        .frame(width: ConnectionLook.nodeSide, height: ConnectionLook.nodeSide)
        .background(failing ? Palette.loss.opacity(Tokens.Opacity.wash) : Palette.surfaceSunken,
          in: RoundedRectangle(cornerRadius: ConnectionLook.nodeRadius, style: .continuous))
        .overlay(alignment: .bottomTrailing) { badge(node.health) }
      Text(verbatim: node.name)
        .font(ConnectionLook.nodeName)
        .foregroundStyle(Palette.textPrimary)
        .fixedSize()
      Text(verbatim: node.value)
        .font(ConnectionLook.nodeValue)
        .foregroundStyle(Palette.textTertiary)
        .multilineTextAlignment(.center)
        .frame(width: ConnectionLook.nodeWidth)
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }

  private func badge(_ health: ConnectionMessage.Health) -> some View {
    Image(systemName: health.badge)
      .font(Tokens.Typography.badgeSymbol)
      .foregroundStyle(Palette.onAccent)
      .frame(width: ConnectionLook.badgeSide, height: ConnectionLook.badgeSide)
      .background(health.tint, in: Circle())
      .overlay(Circle().strokeBorder(Palette.surface, lineWidth: Tokens.Stroke.bold))
      .offset(x: ConnectionLook.badgeOutset, y: ConnectionLook.badgeOutset)
      .accessibilityHidden(true)
  }

  private func link(after health: ConnectionMessage.Health) -> some View {
    let solid = health == .ok || health == .warning
    return LinkLine()
      .stroke(health == .unknown ? Palette.separatorStrong : health.tint,
        style: StrokeStyle(lineWidth: Tokens.Stroke.bold, lineCap: .round, dash: solid ? [] : Tokens.Stroke.dashFine))
      .frame(minWidth: Tokens.Space.s, maxWidth: .infinity)
      .frame(height: ConnectionLook.nodeSide)
      .accessibilityHidden(true)
  }
}

/// A horizontal line across the middle of its frame.
private struct LinkLine: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    path.move(to: CGPoint(x: rect.minX, y: rect.midY))
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
    return path
  }
}

import SwiftUI

// Small animated pieces shared by the operator apps. Motion is part of the design on every screen;
// each piece falls back to a still version when the person has Reduce Motion on.

/// A status dot. While `pulsing`, a ring expands and fades out once each time `event` changes (a new
/// status read, a fill, a state change): motion only on real events, never a loop. With no event it
/// stays still.
public struct PulseDot: View {
  let color: Color
  let size: CGFloat
  let pulsing: Bool
  let event: AnyHashable?

  public init(_ color: Color, size: CGFloat = Tokens.Size.dot, pulsing: Bool = true, event: AnyHashable? = nil) {
    self.color = color
    self.size = size
    self.pulsing = pulsing
    self.event = event
  }

  public var body: some View {
    Circle()
      .fill(color)
      .frame(width: size, height: size)
      .eventPulse(Circle(), color: color, scale: Tokens.Motion.pulseScale, event: pulsing ? event : nil)
      .accessibilityHidden(true)
  }
}

/// Draws `shape`'s outline around the view and plays one expanding, fading pulse each time `event`
/// changes (Core Animation plays it; see PulseLayer). Nothing moves without a new event or with
/// Reduce Motion on.
struct EventPulse<S: Shape>: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let shape: S
  let color: Color
  let scale: CGFloat
  let event: AnyHashable?

  func body(content: Content) -> some View {
    content.overlay {
      if let event, !reduceMotion {
        PulseLayer(shape: shape, color: color, scale: scale, event: event)
          .allowsHitTesting(false)
      }
    }
  }
}

extension View {
  /// One pulse of `shape`'s outline per change of `event`; still without one.
  public func eventPulse<S: Shape>(_ shape: S, color: Color, scale: CGFloat, event: AnyHashable?) -> some View {
    modifier(EventPulse(shape: shape, color: color, scale: scale, event: event))
  }
}

/// Fades a view in while it rises a few points, after `delay`; staggered delays make a screen
/// assemble itself on appear. While `risesHeld` is set (an opening animation covers the screen)
/// the view waits, hidden, and rises once it is cleared.
public struct Rise: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.risesHeld) private var held
  @Environment(\.arrivesInPlace) private var inPlace
  @Environment(\.risesLead) private var lead
  @Environment(\.riseVisit) private var visit
  @State private var shown = false
  let delay: Double

  public func body(content: Content) -> some View {
    // Content that takes a skeleton's place (`LoadingSlot`) shows at once, where the skeleton
    // was: a rise there read as the loader jumping.
    let isShown = shown || inPlace
    let still = reduceMotion || inPlace
    // Applied when drawing, not in layout: animated as plain opacity and offset, each frame of the
    // entrance laid out the whole screen again (Risk's six cards: 19 to 27 hitches on the first
    // open, Instruments 2026-11-15).
    content
      .visualEffect { effect, _ in
        effect
          .opacity(isShown ? 1 : 0)
          .offset(y: isShown || still ? 0 : Tokens.Size.riseOffset)
      }
      .onAppear { if !held { show() } }
      .onChange(of: held) { _, now in if !now { show() } }
      .onChange(of: visit) { _, _ in if !held { replay() } }
  }

  /// Seconds the `step`-th item of a screen waits before it rises.
  static func stepDelay(_ step: Int) -> Double {
    Double(min(max(step, 0), Tokens.Motion.staggeredItems - 1)) * Tokens.Motion.stagger
  }

  private func show() {
    guard !shown else { return }
    let motion = reduceMotion ? Tokens.Motion.entranceFade : Tokens.Motion.entrance.delay(lead + delay)
    withAnimation(motion) { shown = true }
  }

  /// The screen is shown again (`riseVisit`): hidden at once, then risen as on its first look.
  private func replay() {
    guard shown, !inPlace else { return }
    var hide = Transaction()
    hide.disablesAnimations = true
    withTransaction(hide) { shown = false }
    // On the next pass, so the hidden state is drawn first and the rise has somewhere to start.
    Task { show() }
  }
}

public extension EnvironmentValues {
  /// Holds every `rise` below it until cleared: the macOS opening sets it while its mark covers
  /// the screen, so the cards rise as the mark flies off, as the design times them.
  @Entry var risesHeld = false

  /// Seconds every `rise` below waits beyond its own delay once it is released: the iPhone opening
  /// releases the rises as its flight starts, so the screen's first update runs under the flight
  /// (which Core Animation plays whatever the main thread does), and the cards rise as it lands.
  @Entry var risesLead: Double = 0

  /// Counts the times a kept screen (a tab) is shown: each change replays every `rise` below it,
  /// so the screen assembles on every visit, not only the first.
  @Entry var riseVisit = 0

  /// Set by `LoadingSlot` on the content that replaces its skeleton: every `rise` inside shows at
  /// once, in place, instead of fading in and rising.
  @Entry var arrivesInPlace = false

  /// The page was already open in the app's other layout (a Duo folded or unfolded): its figures
  /// and the result ring show at their value at once. They counted from zero there already, and
  /// zero again would say that the day's sum was lost. Later values count on as ever.
  @Entry var figuresStand = false
}

public extension View {
  /// Rises in as the `step`-th item of a screen: 0 first, then `Tokens.Motion.stagger` apart;
  /// items past `Tokens.Motion.staggeredItems` start with the last staggered one.
  func rise(step: Int) -> some View { modifier(Rise(delay: Rise.stepDelay(step))) }

  /// Rises in after `delay` seconds. Prefer `rise(step:)`, which keeps one rhythm on every screen.
  func rise(_ delay: Double = 0) -> some View { modifier(Rise(delay: delay)) }

  /// A screen pushed onto a navigation stack: its cards show in place, with no `rise`. The push's
  /// slide is the screen's entrance; a rise on top of it moved each card (in a form, each row and
  /// its background apart) while the screen slid in, so the cards seemed to close up as it landed.
  func pushedScreen() -> some View { environment(\.arrivesInPlace, true) }
}

/// A line through `values`, scaled to fill its frame. Animates when the values change.
public struct Sparkline: Shape {
  public var values: [Double]

  public init(_ values: [Double]) { self.values = values }

  public func path(in rect: CGRect) -> Path {
    var path = Path()
    guard values.count > 1, let low = values.min(), let high = values.max() else {
      path.move(to: CGPoint(x: rect.minX, y: rect.midY))
      path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
      return path
    }
    let span = high - low == 0 ? 1 : high - low
    for (index, value) in values.enumerated() {
      let point = CGPoint(
        x: rect.minX + rect.width * CGFloat(index) / CGFloat(values.count - 1),
        y: rect.maxY - rect.height * CGFloat((value - low) / span))
      if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
    }
    return path
  }
}

/// One entry of the scrolling event ticker.
public struct TickerItem: Identifiable, Hashable, Sendable {
  public let id: String
  public let tag: String
  public let text: String
  public let tone: Tone

  public enum Tone: Sendable { case teal, green, blue, amber, violet, red, muted }

  public init(id: String, tag: String, text: String, tone: Tone) {
    self.id = id
    self.tag = tag
    self.text = text
    self.tone = tone
  }
}

extension TickerItem.Tone {
  var color: Color {
    switch self {
    case .teal: return Palette.accentText
    case .green: return Palette.profitText
    case .blue: return Palette.infoText
    case .amber: return Palette.warningText
    case .violet: return Palette.highlightText
    case .red: return Palette.lossText
    case .muted: return Palette.textTertiary
    }
  }
}

/// A slowly scrolling strip of recent events (a marquee) at `Motion.tickerSpeed` on every
/// platform, whatever the row's length, so a line can be read as it passes. Held under a finger
/// (or under the pointer on the Mac) it stands still. Paused when `moving` is false or Reduce
/// Motion is on; then it is an ordinary horizontal scroll view. `open`: a tap (a click) on an
/// event, moving or still, opens it, given its id; VoiceOver offers each event as an action.
public struct Ticker: View {
  /// The row's own coordinate space, where each event's span is measured for a tap.
  nonisolated static let rowSpace = "ticker-row"

  let items: [TickerItem]
  let moving: Bool
  let open: ((String) -> Void)?
  /// Each event's span across the row, in points, by id.
  @State private var spans: [String: ClosedRange<CGFloat>] = [:]

  public init(_ items: [TickerItem], moving: Bool = true, open: ((String) -> Void)? = nil) {
    self.items = items
    self.moving = moving
    self.open = open
  }

  public var body: some View {
    Marquee(moving: moving && !items.isEmpty, content: items, onTap: open.map { open in
      { x in if let id = item(at: x) { open(id) } }
    }) { row }
    .onChange(of: items.map(\.id)) { _, current in
      spans = spans.filter { current.contains($0.key) }
    }
    .accessibilityActions {
      if let open {
        ForEach(items) { item in
          Button { open(item.id) } label: { Text(item.tag + JournalLine.space + item.text) }
        }
      }
    }
  }

  /// The shown event under `x` across the row; nil in a gap between two. Only the shown events
  /// count: a span measured for an event that left the row may lie under another one now.
  private func item(at x: CGFloat) -> String? {
    items.first { spans[$0.id]?.contains(x) == true }?.id
  }

  /// The design's ticker pills: a ringed dot and the bold tag in the event's colour, then the
  /// text, on a `surface` capsule with a hairline.
  private var row: some View {
    HStack(spacing: Tokens.Space.s) {
      ForEach(items) { item in
        HStack(spacing: Tokens.Space.xs) {
          Circle()
            .fill(item.tone.color)
            .frame(width: Tokens.Size.dotSmall, height: Tokens.Size.dotSmall)
            .padding(Tokens.Space.xxs)
            .overlay(Circle().strokeBorder(item.tone.color.opacity(Tokens.Opacity.border), lineWidth: Tokens.Stroke.regular))
          Text(item.tag).fontWeight(.bold).foregroundStyle(item.tone.color)
          Text(item.text).foregroundStyle(Palette.textTertiary)
        }
        .font(Tokens.Typography.annotation)
        .fixedSize()
        .padding(.leading, Tokens.Space.xxs)
        .padding(.trailing, Tokens.Space.s)
        .padding(.vertical, Tokens.Space.xxs / 2)
        .background(Palette.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Palette.separator, lineWidth: Tokens.Stroke.thin))
        .onGeometryChange(for: ClosedRange<CGFloat>.self) {
          let frame = $0.frame(in: .named(Self.rowSpace))
          return frame.minX...frame.maxX
        } action: { spans[item.id] = $0 }
      }
    }
    .padding(.trailing, Tokens.Space.s)
    .coordinateSpace(.named(Self.rowSpace))
  }

}

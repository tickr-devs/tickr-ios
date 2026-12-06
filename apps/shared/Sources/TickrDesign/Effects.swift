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
  static let rowSpace = "ticker-row"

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
    .accessibilityActions {
      if let open {
        ForEach(items) { item in
          Button { open(item.id) } label: { Text(item.tag + JournalLine.space + item.text) }
        }
      }
    }
  }

  /// The event under `x` across the row; nil in a gap between two.
  private func item(at x: CGFloat) -> String? {
    spans.first { $0.value.contains(x) }?.key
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

/// A row that scrolls slowly to the left in a loop, faded at both ends, paused when `moving` is
/// false or Reduce Motion is on; then it is an ordinary horizontal scroll view. While a finger
/// presses it (on the Mac, while the pointer is over it) it stands still where it is, so a line
/// can be read whole, and moves on from there when let go. `onTap` gets the place in the row
/// (points from its leading edge) a tap or click landed on, moving or still.
///
/// The row is drawn into a picture once per change of `content` (or of appearance) and Core
/// Animation scrolls it (`MarqueeLayer`), so the scroll costs the app nothing per frame. Hover
/// help on the scrolling row is not shown; VoiceOver reads the live row.
public struct Marquee<Row: View>: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.colorScheme) private var colorScheme
  @Environment(\.displayScale) private var displayScale
  @Environment(\.locale) private var locale
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.colorSchemeContrast) private var contrast
  @State private var picture: [CGImage] = []
  /// Width of the live row, in points: what the picture's tiles cover.
  @State private var rowWidth: CGFloat = 0
  /// Whether the pointer is over the strip (the Mac's hover).
  @State private var hovered = false
  /// Whether a finger presses the strip; false again when the touch ends or moves off into a
  /// scroll of the page.
  @State private var pressed = false
  /// Where a tap reads the scrolling row's place.
  @State private var reading = MarqueeReading()
  let moving: Bool
  /// What the row shows; a change draws the picture again.
  let content: AnyHashable
  /// Points per second.
  let speed: Double
  let onTap: ((CGFloat) -> Void)?
  let row: Row

  public init(
    moving: Bool = true, content: AnyHashable, speed: Double = Tokens.Motion.tickerSpeed,
    onTap: ((CGFloat) -> Void)? = nil, @ViewBuilder row: () -> Row
  ) {
    self.moving = moving
    self.content = content
    self.speed = speed
    self.onTap = onTap
    self.row = row()
  }

  /// Everything the picture depends on.
  private struct PictureKey: Hashable {
    let content: AnyHashable
    let scheme: ColorScheme
    let scale: CGFloat
    let locale: Locale
    let typeSize: DynamicTypeSize
    let contrast: ColorSchemeContrast
    let width: CGFloat
  }

  public var body: some View {
    Group {
      if moving && !reduceMotion {
        ZStack(alignment: .leading) {
          // The live row, invisible: it gives the strip its height and the picture its width.
          row.fixedSize().hidden()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { rowWidth = $0 }
          if !picture.isEmpty {
            MarqueeLayer(tiles: picture, scale: displayScale, speed: speed, paused: hovered || pressed,
              reading: reading)
              .accessibilityRepresentation { row }
          }
        }
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        // A press, not a drag: a drag gesture (even simultaneous) kept a vertical swipe that began
        // on the strip from scrolling the page. A press that moves is cancelled and the page
        // scrolls; its least duration is infinite, so it never completes and holds for as long as
        // the finger.
        .onLongPressGesture(minimumDuration: .infinity, perform: {}, onPressingChanged: { pressed = $0 })
        // A tap beside the hold: the place under it in the row as drawn now.
        .simultaneousGesture(SpatialTapGesture().onEnded { tap in
          onTap?(reading.rowX(at: tap.location.x, width: rowWidth))
        }, isEnabled: onTap != nil)
        // The strip that stops moving (the bot stops, the status goes stale) under the pointer or a
        // finger hears no end of the hover or press: it must not come back held.
        .onDisappear {
          hovered = false
          pressed = false
        }
        // minWidth 0: the strip takes the width it is offered, never the width of its row
        // (else it widens the whole screen and pushes everything else off the sides).
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .clipped()
        .task(id: pictureKey) { draw() }
      } else {
        ScrollView(.horizontal) {
          row
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { place in onTap?(place.x) }
        }
          .withoutScrollIndicators()
      }
    }
    .mask(LinearGradient(
      stops: [.init(color: .clear, location: 0), .init(color: .black, location: MarqueeLayout.fadeEdge),
        .init(color: .black, location: 1 - MarqueeLayout.fadeEdge), .init(color: .clear, location: 1)],
      startPoint: .leading, endPoint: .trailing))
    .accessibilityElement(children: .combine)
  }

  private var pictureKey: PictureKey {
    PictureKey(
      content: content, scheme: colorScheme, scale: displayScale, locale: locale, typeSize: typeSize,
      contrast: contrast, width: rowWidth)
  }

  /// Draws the row into the picture the layer scrolls. A renderer does not inherit the screen's
  /// environment, so what the row's look depends on is passed in. Increased contrast cannot be
  /// set on a view (it is read-only), so a change of it only redraws; the palette has one value
  /// per appearance.
  private func draw() {
    picture = MarqueeTiles.render(
      row.environment(\.colorScheme, colorScheme)
        .environment(\.locale, locale)
        .environment(\.dynamicTypeSize, typeSize),
      width: rowWidth, scale: displayScale)
  }
}

/// A long row drawn as several pictures side by side. A renderer draws a picture wider than its
/// largest texture as blank (an iPhone's ticker at @3x passed 8,192 pixels and showed nothing,
/// 2026-11-15), so no tile is wider than `maxPixels`.
enum MarqueeTiles {
  /// Widest tile, in pixels: well under the 8,192-pixel texture limit a renderer met on iPhone.
  static let maxPixels: CGFloat = 4096

  /// Where each tile starts in the row and how wide it is, in points. Every tile but the last is
  /// a whole number of points, so the tiles meet on pixel edges at any whole display scale.
  static func spans(width: CGFloat, scale: CGFloat) -> [(x: CGFloat, width: CGFloat)] {
    guard width > 0, scale > 0 else { return [] }
    let step = max(1, (maxPixels / scale).rounded(.down))
    return stride(from: 0, to: width, by: step).map { x in (x: x, width: min(step, width - x)) }
  }

  /// The row (laid out at its ideal size) as tiles at `scale` pixels per point, left to right.
  /// Empty when the row has no width yet or a tile could not be drawn.
  @MainActor
  static func render(_ row: some View, width: CGFloat, scale: CGFloat) -> [CGImage] {
    var tiles: [CGImage] = []
    for span in spans(width: width, scale: scale) {
      let renderer = ImageRenderer(
        content: row.fixedSize()
          .offset(x: -span.x)
          .frame(width: span.width, alignment: .leading)
          .clipped())
      renderer.scale = scale
      guard let tile = renderer.cgImage else { return [] }
      tiles.append(tile)
    }
    return tiles
  }
}

private enum MarqueeLayout {
  /// Share of a marquee's width that fades out at each end.
  static let fadeEdge = 0.06
}

import SwiftUI
import TickrKit

// The first-run tour on the real screens (mockup page "common", board TourSpec): the screen
// dimmed, one thing lit with an accent ring, and a tip in the system's tip style beside it with
// an arrow and its row of round buttons (TourControls.swift). The screens mark what a tip points at with
// `tourTarget(_:)`; the window's root draws the tour over everything with `tourHost()`.

public extension View {
  /// Marks this view as what the tour's tips with `target` point at, and as the place a screen
  /// scrolls to for them (`tourScroll`).
  /// `part`: this view is one of several that draw the target together (a form section's
  /// rows), lit as the area they cover; otherwise the last view to report it is lit alone.
  func tourTarget(_ target: TourTarget, part: Bool = false) -> some View {
    modifier(TourTargetMark(target: target, part: part))
  }

  /// Whether the tour host below draws over the Mac's screens (the Mac, an iPad in regular
  /// width): the tips then use their words where the iPhone's differ (no swipe between days).
  func tourRegularScreens(_ regular: Bool = true) -> some View {
    environment(\.tourRegularScreens, regular)
  }

  /// Draws the running tour over this view, the window's root, edge to edge: the tips of
  /// `place`'s screens.
  func tourHost(_ place: TourPlace = .everywhere) -> some View {
    modifier(TourHost(place: place))
  }

  /// Scrolls the screen's content so that the current tip's target shows: put on the content of
  /// a `ScrollView`, inside a `ScrollViewReader` whose `proxy` this is.
  func tourScroll(_ proxy: ScrollViewProxy) -> some View {
    modifier(TourScroll(proxy: proxy))
  }
}

/// Which tips a tour host draws: Settings in a window or sheet of its own has its own host.
public enum TourPlace: Sendable {
  /// Every tip: Settings is pushed in the same window (the iPhone).
  case everywhere
  /// The tips of the main screens: Settings has its own window or sheet.
  case screens
  /// The tips of Settings, in its own window or sheet.
  case settings

  /// Whether this host draws `step`.
  func draws(_ step: TourStep) -> Bool {
    switch self {
    case .everywhere: true
    case .screens: step.screen != .settings
    case .settings: step.screen == .settings
    }
  }
}

extension EnvironmentValues {
  /// The tour runs over the Mac's screens (`tourRegularScreens()`).
  @Entry var tourRegularScreens = false
}

/// Reports where the marked view is on screen to the one `Tour`, until it leaves, and again each
/// time it comes back: a tab or section shown again keeps its views and their frames, so no
/// geometry change reports them, while the copy that leaves takes the target with it.
struct TourTargetMark: ViewModifier {
  let target: TourTarget
  /// One of several views drawing the target together (`tourTarget(_:part:)`).
  let part: Bool
  /// This view among others drawing the same target (each tab's own tab bar).
  @State private var mark = UUID()
  /// Where the view was last drawn, for its next appearance.
  @State private var frame: CGRect?

  func body(content: Content) -> some View {
    content
      .onGeometryChange(for: CGRect.self) { proxy in
        proxy.frame(in: .global)
      } action: { frame in
        self.frame = frame
        Container.shared.tour().report(target, frame: frame, mark: mark, part: part)
      }
      .onAppear {
        guard let frame else { return }
        Container.shared.tour().report(target, frame: frame, mark: mark, part: part)
      }
      .onDisappear { Container.shared.tour().gone(target, mark: mark) }
      // The scroll's id on a mark behind the view: the view keeps its own identity and id.
      .background { Color.clear.id(target) }
  }
}

/// `tourTarget(_:)` when there is a target.
struct TourMarkIf: ViewModifier {
  let target: TourTarget?

  func body(content: Content) -> some View {
    if let target { content.tourTarget(target) } else { content }
  }
}

/// Scrolls to what the current tip points at when the tip changes, and again when its target
/// first shows (a view the tip itself brings, the Mac's day controls in Overview's header).
struct TourScroll: ViewModifier {
  let proxy: ScrollViewProxy
  @State private var tour = Container.shared.tour()
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content
      .onChange(of: tour.step, initial: true) { _, _ in scroll() }
      .onChange(of: tour.spot == nil) { _, missing in
        if !missing { scroll() }
      }
  }

  /// The tip's first target on screen, else its first.
  private func scroll() {
    guard let targets = tour.step?.targets, let first = targets.first else { return }
    let target = targets.first { tour.frames[$0] != nil } ?? first
    withAnimation(reduceMotion ? nil : Tokens.Motion.standard) {
      proxy.scrollTo(target, anchor: .center)
    }
  }
}

/// The tour over the window: nothing while it does not run, and for a moment after it was ended
/// early, where to find it again.
struct TourHost: ViewModifier {
  let place: TourPlace
  @State private var tour = Container.shared.tour()
  /// The "Tour ended" toast shows.
  @State private var ended = false
  @Environment(\.tourRegularScreens) private var regular
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content
      .overlay {
        if let step = tour.step, place.draws(step) {
          TourLayer(tour: tour, step: step)
            .transition(.opacity)
        }
      }
      .overlay(alignment: .bottom) {
        if ended {
          TourEndedToast()
            .padding(.bottom, regular ? Tokens.Space.l : Tokens.Tour.toastLift)
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
      }
      .animation(reduceMotion ? nil : Tokens.Motion.quick, value: tour.running)
      .animation(reduceMotion ? nil : Tokens.Motion.standard, value: ended)
      #if os(iOS)
      .sensoryFeedback(.impact(weight: .light), trigger: place == .settings ? 0 : tour.endedEarly)
      #endif
      // The main screens' host says where the tour is again; Settings' own host stays quiet.
      .task(id: tour.endedEarly) {
        guard tour.endedEarly > 0, place != .settings else { return }
        ended = true
        AccessibilityNotification.Announcement(String(localized: TourEndedToast.words)).post()
        try? await Task.sleep(for: .seconds(Tokens.Tour.toastSeconds))
        guard !Task.isCancelled else { return }
        ended = false
      }
  }
}

/// Where to find the tour again after it was ended early, in the style of the app's toasts.
struct TourEndedToast: View {
  /// The toast's words on this platform.
  static var words: LocalizedStringResource {
    #if os(macOS)
    TourWords.endedMac
    #else
    TourWords.ended
    #endif
  }

  var body: some View {
    Text(Self.words)
      .font(Tokens.Typography.callout.weight(.semibold))
      .foregroundStyle(Palette.textPrimary)
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
      .padding(.horizontal, Tokens.Space.l)
      .padding(.vertical, Tokens.Space.m)
      .glassEffect(.regular, in: Capsule())
      .padding(.horizontal, Tokens.Space.l)
      .allowsHitTesting(false)
  }
}

/// The dimmed screen with its lit target, and the tip.
struct TourLayer: View {
  let tour: Tour
  let step: TourStep
  @Environment(\.tourRegularScreens) private var regular
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    ZStack {
      // The dim reaches under the status bar and the home indicator; the tip keeps to the safe area.
      GeometryReader { proxy in
        let spot = Self.spot(tour.spot, in: proxy.frame(in: .global))
        let hole = spot ?? CGRect(x: proxy.size.width / 2, y: proxy.size.height / 2, width: 0, height: 0)
        SpotlightShape(hole: hole)
          .fill(Palette.scrim.opacity(Tokens.Tour.dim), style: FillStyle(eoFill: true))
          // Taps go nowhere, on the lit target too: a tap meant for the tip never reaches a trading
          // control under it (Close all, the bot's controls).
          .contentShape(Rectangle())
          .onTapGesture {}
        if let spot {
          RoundedRectangle(cornerRadius: Tokens.Tour.spotRadius, style: .continuous)
            .strokeBorder(Palette.accent, lineWidth: Tokens.Tour.ring)
            .frame(width: spot.width, height: spot.height)
            .position(x: spot.midX, y: spot.midY)
            .allowsHitTesting(false)
        }
      }
      .ignoresSafeArea()
      .accessibilityHidden(true)
      GeometryReader { proxy in
        let spot = Self.spot(tour.spot, in: proxy.frame(in: .global))
        // Below the target when there is more room below it, else above.
        let below = spot.map { proxy.size.height - $0.maxY >= $0.minY } ?? true
        TourTipPlacement(target: spot, below: below) {
          // One tip that moves with the ring from target to target, in the same animation, rather
          // than a new tip after each move.
          TourTip(step: step, tour: tour, regular: regular, below: below)
          if spot != nil {
            TourArrow(up: below)
              .fill(Palette.surface)
              .overlay(TourArrow(up: below).stroke(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin))
              .accessibilityHidden(true)
          }
        }
      }
    }
    .animation(reduceMotion ? nil : Tokens.Motion.standard, value: step)
    .animation(reduceMotion ? nil : Tokens.Motion.standard, value: tour.spot)
  }

  /// The lit area in a layer at `space` (global coordinates): the target's frame grown by the
  /// spot's padding, or nil when less than half of the target is on screen (the tip then stands
  /// in the middle with no arrow).
  static func spot(_ frame: CGRect?, in space: CGRect) -> CGRect? {
    guard let frame else { return nil }
    let local = frame.offsetBy(dx: -space.minX, dy: -space.minY)
      .insetBy(dx: -Tokens.Tour.spotPadding, dy: -Tokens.Tour.spotPadding)
    let shown = CGRect(origin: .zero, size: space.size).intersection(local)
    guard !shown.isNull, shown.height >= local.height / 2, shown.width >= local.width / 2 else { return nil }
    return local
  }
}

/// The whole screen with a rounded hole over the lit target, filled even-odd; the hole moves
/// smoothly from one target to the next.
struct SpotlightShape: Shape {
  var hole: CGRect

  var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
    get { AnimatablePair(AnimatablePair(hole.minX, hole.minY), AnimatablePair(hole.width, hole.height)) }
    set {
      hole = CGRect(x: newValue.first.first, y: newValue.first.second,
        width: newValue.second.first, height: newValue.second.second)
    }
  }

  func path(in rect: CGRect) -> Path {
    var path = Path(rect)
    let radius = min(Tokens.Tour.spotRadius, hole.width / 2, hole.height / 2)
    path.addRoundedRect(in: hole, cornerSize: CGSize(width: radius, height: radius), style: .continuous)
    return path
  }
}

/// The tip's arrow: its two slanted sides, pointing up at a target above the tip or down at one
/// below it. Filled it closes over the tip's edge; stroked it draws only the slants.
struct TourArrow: Shape {
  let up: Bool

  func path(in rect: CGRect) -> Path {
    Path { path in
      let base = up ? rect.maxY : rect.minY
      path.move(to: CGPoint(x: rect.minX, y: base))
      path.addLine(to: CGPoint(x: rect.midX, y: up ? rect.minY : rect.maxY))
      path.addLine(to: CGPoint(x: rect.maxX, y: base))
    }
  }
}

/// Places the tip beside the lit target (below or above it, moved sideways to stay on screen,
/// never off its edges), its arrow on the tip's edge facing the target; with no target, the tip
/// in the middle. Subviews: the tip, then the arrow if any.
struct TourTipPlacement: Layout {
  /// The lit area, in this layout's own space.
  let target: CGRect?
  /// The tip goes below the target (else above).
  let below: Bool

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    proposal.replacingUnspecifiedDimensions()
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    guard let tip = subviews.first else { return }
    let gap = Tokens.Tour.gap
    let width = min(Tokens.Tour.tipWidth, max(bounds.width - gap - gap, 0))
    let size = tip.sizeThatFits(ProposedViewSize(width: width, height: nil))
    guard let target else {
      tip.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: ProposedViewSize(size))
      return
    }
    let reach = gap + Tokens.Tour.arrowHeight
    let centred = bounds.minX + target.midX - size.width / 2
    let x = max(min(centred, bounds.maxX - gap - size.width), bounds.minX + gap)
    let wanted = below ? bounds.minY + target.maxY + reach : bounds.minY + target.minY - reach - size.height
    let y = max(min(wanted, bounds.maxY - gap - size.height), bounds.minY + gap)
    tip.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
    guard subviews.count > 1 else { return }
    // The arrow points at the target's middle, kept clear of the tip's rounded corners; its base
    // overlaps the tip's border by a hairline so that no line shows across it.
    let inset = Tokens.Radius.large + Tokens.Tour.arrowWidth / 2
    let arrowX = max(min(bounds.minX + target.midX, x + size.width - inset), x + inset)
    let edge = below ? y + Tokens.Stroke.thin : y + size.height - Tokens.Stroke.thin
    subviews[1].place(at: CGPoint(x: arrowX, y: edge), anchor: below ? .bottom : .top,
      proposal: ProposedViewSize(width: Tokens.Tour.arrowWidth, height: Tokens.Tour.arrowHeight))
  }
}

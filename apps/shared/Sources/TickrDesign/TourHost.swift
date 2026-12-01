import SwiftUI
import TickrKit

// The first-run tour on the real screens (mockup page "common", boards TourSpec and PTourBar): the
// screen dimmed, one thing lit with an accent ring, a tip in the system's tip style beside it with
// an arrow, and the tour's bar of round buttons pinned at the bottom (TourControls.swift). The
// screens mark what a tip points at with `tourTarget(_:)` and the room the bar stands in with
// `tourBarRoom()`; the window's root draws the tour over everything with `tourHost()`.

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

  /// Marks this screen's room as where the tour's bar stands: centred in it, a margin above its
  /// bottom (the tab bar's top, when the tab bar is its bottom safe area) and never under it.
  func tourBarRoom() -> some View {
    modifier(TourBarRoom())
  }

  /// Scrolls the screen's content so that the current tip's target shows: put on the content of
  /// a `ScrollView`, inside a `ScrollViewReader` whose `proxy` this is; `scrollView`: put on the
  /// scrolling view itself (a `Form`), whose content it cannot reach.
  func tourScroll(_ proxy: ScrollViewProxy, scrollView: Bool = false) -> some View {
    modifier(TourScroll(proxy: proxy, scrollView: scrollView))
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

/// Reports the marked screen's room, its frame less its safe area at the sides and bottom, to the
/// one `Tour` until the screen leaves. The top is the frame's own: a large title that folds as
/// the screen scrolls changes the top safe area, and the bar needs only the bottom.
struct TourBarRoom: ViewModifier {
  @State private var mark = UUID()
  @State private var room: CGRect?

  func body(content: Content) -> some View {
    content
      .onGeometryChange(for: CGRect.self) { proxy in
        let frame = proxy.frame(in: .global)
        let insets = proxy.safeAreaInsets
        return CGRect(x: frame.minX + insets.leading, y: frame.minY,
          width: frame.width - insets.leading - insets.trailing, height: frame.height - insets.bottom)
      } action: { room in
        self.room = room
        Container.shared.tour().reportRoom(room, mark: mark)
      }
      .onAppear {
        guard let room else { return }
        Container.shared.tour().reportRoom(room, mark: mark)
      }
      .onDisappear { Container.shared.tour().roomGone(mark: mark) }
  }
}

/// `tourTarget(_:)` when there is a target.
struct TourMarkIf: ViewModifier {
  let target: TourTarget?

  func body(content: Content) -> some View {
    if let target { content.tourTarget(target) } else { content }
  }
}

/// Scrolls to what the current tip points at: when the tip changes, and again when the target to
/// scroll to changes (a tab that shows its screen only now: the tip first lights the tab, then
/// the view on the screen once it reports). While the tip's best target has not reported yet it
/// scrolls again, unanimated, each time the content moves or resizes: a sheet still presenting,
/// or a form that builds its rows only as it lays them out, drops the first scroll. While the
/// tour runs the content ends the bar's height lower, so a target at its very end can scroll
/// clear of the bar.
struct TourScroll: ViewModifier {
  let proxy: ScrollViewProxy
  /// Put on the scrolling view itself: the room for the bar is a content margin, not padding.
  let scrollView: Bool
  @State private var tour = Container.shared.tour()
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// The room the bar takes at the content's end while the tour runs.
  private var reserve: CGFloat { tour.running ? Tokens.Tour.barHeight + Tokens.Tour.barMargin : 0 }

  func body(content: Content) -> some View {
    content
      .padding(.bottom, scrollView ? 0 : reserve)
      // nil keeps the scroll view's own margin while the tour is off, or on content.
      .contentMargins(.bottom, scrollView && tour.running ? reserve : nil, for: .scrollContent)
      .onChange(of: tour.step, initial: true) { _, _ in scroll(animated: true) }
      .onChange(of: aim) { _, _ in scroll(animated: true) }
      .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { _ in retry() }
      .onScrollGeometryChange(for: CGSize.self) { $0.contentSize } action: { _, _ in retry() }
  }

  /// What to scroll to: the tip's first target on screen, else its first.
  private var aim: TourTarget? {
    guard let targets = tour.step?.targets else { return nil }
    return targets.first { tour.frames[$0] != nil } ?? targets.first
  }

  /// The tip's best target has not reported: the last scroll may have been dropped.
  private func retry() {
    guard let best = tour.step?.targets.first, tour.frames[best] == nil else { return }
    scroll(to: best, animated: false)
  }

  /// Unanimated, a repeat lands at once: its own move reports no further change.
  private func scroll(to target: TourTarget? = nil, animated: Bool) {
    guard let target = target ?? aim else { return }
    withAnimation(animated && !reduceMotion ? Tokens.Motion.standard : nil) {
      proxy.scrollTo(target, anchor: .center)
    }
  }
}

/// The tour over the window: nothing while it does not run, and for a moment after it ended, that
/// the screens show the bot's own data again (the tour runs on the demo day).
struct TourHost: ViewModifier {
  let place: TourPlace
  @State private var tour = Container.shared.tour()
  /// The "Tour ended" toast shows.
  @State private var ended = false
  /// How many times the tour ended while this host was shown: the toast follows each.
  @State private var ends = 0
  @Environment(\.tourRegularScreens) private var regular
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content
      .overlay {
        if let step = tour.step, place.draws(step) {
          TourLayer(tour: tour, step: step, usesRoom: place != .settings)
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
      // The main screens' host says the data is the bot's again; Settings' own host stays quiet.
      .onChange(of: tour.running) { was, running in
        if was, !running, place != .settings { ends += 1 }
      }
      .task(id: ends) {
        guard ends > 0 else { return }
        ended = true
        AccessibilityNotification.Announcement(String(localized: TourWords.dataBack)).post()
        try? await Task.sleep(for: .seconds(Tokens.Tour.toastSeconds))
        guard !Task.isCancelled else { return }
        ended = false
      }
  }
}

/// The toast after the tour: the screens show the bot's own data again, in the style of the
/// app's toasts.
struct TourEndedToast: View {
  var body: some View {
    Text(TourWords.dataBack)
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

/// The dimmed screen with its lit target, the tip, the tour's bar at the bottom, and the header's
/// "Demo data" pill drawn again over the dim where the header draws it.
struct TourLayer: View {
  let tour: Tour
  let step: TourStep
  /// The bar stands in the screen's room (`tourBarRoom()`); a host of its own (Settings' window or
  /// sheet) keeps the bar to itself.
  let usesRoom: Bool
  /// The tip's height as drawn: it goes below its target only where it fits above the bar.
  @State private var tipHeight: CGFloat = 0
  /// The bar's top in the layer, as drawn.
  @State private var barTop: CGFloat?
  /// How far above the bar the ✕ ask reaches while it shows (`TourBar`).
  @State private var ask: CGFloat = 0
  @Environment(\.tourRegularScreens) private var regular
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// The layer's coordinate space, for the bar's top.
  nonisolated static let space = "tourLayer"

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
      // The header's pill stays clear of the dim, on every tip: an example day is never taken for
      // the bot's own. The header's copy is the one VoiceOver reads.
      GeometryReader { proxy in
        if let mark = tour.demoMark {
          let local = mark.offsetBy(dx: -proxy.frame(in: .global).minX, dy: -proxy.frame(in: .global).minY)
          TourDemoPill()
            .frame(width: local.width, height: local.height)
            .position(x: local.midX, y: local.midY)
        }
      }
      .ignoresSafeArea()
      .allowsHitTesting(false)
      .accessibilityHidden(true)
      GeometryReader { proxy in
        let global = proxy.frame(in: .global)
        let spot = Self.spot(tour.spot, in: global)
        let room = Self.room(usesRoom ? tour.room : nil, in: global)
        // The tip keeps a margin above the bar, and above the ✕ ask while it shows.
        let top = barTop ?? proxy.size.height
        let floor = top - Tokens.Tour.barMargin - ask
        let reach = Tokens.Tour.gap + Tokens.Tour.arrowHeight
        // Below the target where the tip fits above the bar, else above it.
        let below = spot.map { $0.maxY + reach + tipHeight <= floor } ?? true
        TourTipPlacement(target: spot, below: below, floor: floor) {
          // One tip that moves with the ring from target to target, in the same animation, rather
          // than a new tip after each move.
          TourTip(step: step, regular: regular)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tipHeight = $0 }
          if spot != nil {
            TourArrow(up: below)
              .fill(Palette.surface)
              .overlay(TourArrow(up: below).stroke(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin))
              .accessibilityHidden(true)
          }
        }
        bar(in: room)
      }
      .coordinateSpace(.named(Self.space))
    }
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
    .accessibilityAction(.escape) { tour.skip() }
    .animation(reduceMotion ? nil : Tokens.Motion.standard, value: step)
    .animation(reduceMotion ? nil : Tokens.Motion.standard, value: tour.spot)
  }

  /// The bar, centred in `room` a margin above its bottom: as wide as the room less its margins on
  /// the iPhone, the design's width on the Mac's screens. The Mac's keys go under it.
  private func bar(in room: CGRect) -> some View {
    let wide = room.width - Tokens.Tour.barMargin - Tokens.Tour.barMargin
    let width = max(regular ? min(Tokens.Tour.barWidth, wide) : wide, 0)
    return VStack(spacing: Tokens.Space.xs) {
      TourBar(step: step, tour: tour, ask: $ask)
        .frame(width: width)
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.space)).minY } action: { barTop = $0 }
      #if os(macOS)
      Text(TourWords.keys)
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
        .padding(.horizontal, Tokens.Space.s)
        .padding(.vertical, Tokens.Space.xxs)
        .background(Palette.surface, in: Capsule())
        .accessibilityHidden(true)
      #endif
    }
    .padding(.bottom, Tokens.Tour.barMargin)
    .frame(width: room.width, height: room.height, alignment: .bottom)
    .position(x: room.midX, y: room.midY)
  }

  /// The bar's room in a layer at `space` (global coordinates): the screen's marked room within
  /// the layer, or the whole layer where no screen marks one.
  static func room(_ frame: CGRect?, in space: CGRect) -> CGRect {
    let whole = CGRect(origin: .zero, size: space.size)
    guard let frame else { return whole }
    let local = whole.intersection(frame.offsetBy(dx: -space.minX, dy: -space.minY))
    return local.isNull || local.isEmpty ? whole : local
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

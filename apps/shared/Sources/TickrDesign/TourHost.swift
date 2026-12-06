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

  /// Carries `target`'s scroll id where the target is drawn in parts (a form section, whose rows
  /// scroll only to a row's own id): put on the target's first row, outermost.
  func tourScrollID(_ target: TourTarget) -> some View {
    modifier(TourScrollID(target: target))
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
  /// The scroll view it is drawn in, which scrolls it into view (`tourScroll`).
  @Environment(\.tourScroller) private var scroller

  func body(content: Content) -> some View {
    content
      .onGeometryChange(for: CGRect.self) { proxy in
        proxy.frame(in: .global)
      } action: { frame in
        self.frame = frame
        report(frame)
      }
      .onAppear {
        guard let frame else { return }
        report(frame)
      }
      .onDisappear { Container.shared.tour().gone(target, mark: mark) }
      // The scroll's id on a mark behind the view: the view keeps its own identity and id. A part
      // carries none: its target's first row does (`tourScrollID`), the one id a scroll finds.
      .background { if !part { Color.clear.id(target) } }
  }

  private func report(_ frame: CGRect) {
    Container.shared.tour().report(target, frame: frame, mark: mark, part: part, scroller: scroller)
  }
}

/// The scroll id of a target drawn in parts, on its first row, and where that row is: a screen
/// scrolling to the target moves this row (`tourScrollID(_:)`).
struct TourScrollID: ViewModifier {
  let target: TourTarget
  @State private var mark = UUID()

  func body(content: Content) -> some View {
    content
      .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
        Container.shared.tour().reportAnchor(target, frame: frame, mark: mark)
      }
      .onDisappear { Container.shared.tour().anchorGone(target, mark: mark) }
      // Outermost on the row: a form scrolls to a row's own id, and knows it before it builds
      // the row.
      .id(target)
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

/// The dimmed screen with its lit target, the tip, and the tour's bar at the bottom.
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
        let spot = Self.spot(lit, in: proxy.frame(in: .global))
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
        let global = proxy.frame(in: .global)
        let spot = Self.spot(lit, in: global)
        // The tip stands beside where the target will rest once its screen has scrolled it into
        // view, and keeps that side: following the target on its way, it would start on the
        // side that fits where the target starts and then cross it.
        let beside = tour.settling ? spot : Self.spot(tour.landing, in: global) ?? spot
        let room = Self.room(usesRoom ? tour.room : nil, in: global)
        // The tip keeps a margin above the bar, and above the ✕ ask while it shows.
        let top = barTop ?? proxy.size.height
        let floor = top - Tokens.Tour.barMargin - ask
        let reach = Tokens.Tour.gap + Tokens.Tour.arrowHeight
        // Below the target where the tip fits above the bar, else above it.
        let below = beside.map { $0.maxY + reach + tipHeight <= floor } ?? true
        TourTipPlacement(target: beside, below: below, floor: floor) {
          // One tip that moves with the ring from target to target, in the same animation, rather
          // than a new tip after each move.
          TourTip(step: step, regular: regular)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
              tipHeight = height
              tour.clearance.tip = height + reach
            }
          if beside != nil {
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
    .animation(reduceMotion ? nil : Tokens.Motion.standard, value: tour.landing)
    .animation(reduceMotion ? nil : Tokens.Motion.standard, value: tour.settling)
    // A new tip's target is still being put in place: the ring and the tip wait on the last one
    // until it has held still for a moment, or for at most a while, then make one move.
    .task(id: Settle(step: step, spot: tour.spot, landing: tour.landing)) {
      await settle(after: Tokens.Tour.settle)
    }
    .task(id: step) { await settle(after: Tokens.Tour.settleLimit) }
  }

  /// What the lit area shows: the last tip's while the new one's target settles.
  private var lit: CGRect? { tour.settling ? tour.held : tour.spot }

  /// Ends the tour's settling after `seconds`, unless the wait was started again or ended.
  private func settle(after seconds: Double) async {
    guard tour.settling else { return }
    try? await Task.sleep(for: .seconds(seconds))
    guard !Task.isCancelled, tour.settling else { return }
    tour.settled()
  }

  /// What a settling target's wait restarts on: any move of the target, or a new tip.
  private struct Settle: Equatable {
    let step: TourStep
    let spot: CGRect?
    let landing: CGRect?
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
        // A screen scrolling its target into view keeps it above the bar.
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top in
          tour.clearance.floor = top - Tokens.Tour.barMargin
        }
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

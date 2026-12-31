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
  /// `whole`: the screen's whole frame (a pushed screen with no tab bar), the bar then standing
  /// where it does with no screen's room, above the window's own safe area.
  /// `bottom`: where the screen's own bar (the iPhone's tab bar) starts, in the window's
  /// coordinates, once it is drawn: the room ends there; on a whole frame, where the tab bar it
  /// was pushed over starts, so the bar keeps its height.
  func tourBarRoom(whole: Bool = false, bottom: CGFloat? = nil) -> some View {
    modifier(TourBarRoom(whole: whole, bottom: bottom))
  }

  /// Scrolls the screen's content so that the current tip's target shows: put on the content of
  /// a `ScrollView`, inside a `ScrollViewReader` whose `proxy` this is; `scrollView`: put on the
  /// scrolling view itself (a `Form`), whose content it cannot reach. `screen`: the tour's name of
  /// the screen; nil for one no tip shows on.
  func tourScroll(_ proxy: ScrollViewProxy, on screen: TourScreen?, scrollView: Bool = false) -> some View {
    modifier(TourScroll(proxy: proxy, screen: screen, scrollView: scrollView))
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

  /// Whether this host draws `step`'s tip, light and bar.
  func draws(_ step: TourStep) -> Bool {
    switch self {
    case .everywhere: true
    case .screens: step.screen != .settings
    case .settings: step.screen == .settings
    }
  }

  /// Whether this host's layer is there while `screen` shows: the screens' always, dimmed with
  /// nothing lit while Settings' own host draws, so the screens never show undimmed while Settings
  /// opens or closes; Settings' own while Settings shows, until it has closed.
  func covers(_ screen: TourScreen?) -> Bool {
    self != .settings || screen == .settings
  }
}

extension EnvironmentValues {
  /// The tour runs over the Mac's screens (`tourRegularScreens()`).
  @Entry var tourRegularScreens = false
  /// The tour says that the screens show the bot's own data again when it ends; false where the demo
  /// day stays: without an account, or with the Demo day switch on.
  @Entry public var tourSaysDataBack = true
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
  @Environment(\.tourSaysDataBack) private var saysDataBack
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func body(content: Content) -> some View {
    content
      .overlay {
        if let step = tour.step, place.covers(tour.screen) {
          TourLayer(tour: tour, step: step, usesRoom: place != .settings, active: place.draws(step))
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
      // The screens change once the last tip has faded where it stood.
      .onAppear { tour.screenDelay = .seconds(Tokens.Tour.screenAfterTip) }
      // The tips move to a host of their own (Settings' sheet or window) and back: this one's
      // fade rather than vanish.
      .animation(reduceMotion ? nil : Tokens.Motion.quick, value: place.covers(tour.screen))
      .animation(reduceMotion ? nil : Tokens.Motion.standard, value: ended)
      #if os(iOS)
      .sensoryFeedback(.impact(weight: .light), trigger: place == .settings ? 0 : tour.endedEarly)
      #endif
      // The main screens' host says the data is the bot's again; Settings' own host stays quiet.
      .onChange(of: tour.running) { was, running in
        if was, !running, place != .settings, saysDataBack { ends += 1 }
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

/// The dimmed screen with its lit target, the tip, and the tour's bar at the bottom.
struct TourLayer: View {
  let tour: Tour
  let step: TourStep
  /// The bar stands in the screen's room (`tourBarRoom()`); a host of its own (Settings' window or
  /// sheet) keeps the bar to itself.
  let usesRoom: Bool
  /// This layer draws the tip (`TourPlace.draws`); else it only dims, with its light shut, while
  /// another host draws it.
  let active: Bool
  /// The tip's height as drawn: it goes below its target only where it fits above the bar.
  @State private var tipHeight: CGFloat = 0
  /// The tip's design width at the text size shown: wider as the words grow, so a tip at a large
  /// accessibility size stays a few lines rather than a tall column.
  @ScaledMetric(relativeTo: .subheadline) private var tipWidth = Tokens.Tour.tipWidth
  /// The bar's height, the Mac's keys under it included: its top is that far above its room's
  /// bottom margin, known as soon as the room is, before the bar is drawn there.
  @State private var barHeight: CGFloat?
  /// How far above the bar the ✕ ask reaches while it shows (`TourBar`).
  @State private var ask: CGFloat = 0
  @Environment(\.tourRegularScreens) private var regular
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// The last tip this layer showed once its target had settled; nil on a layer that has shown
  /// none yet (Settings' own sheet or window, just opened).
  @State private var drawn: TourStep?
  /// When the current tip's target first showed.
  @State private var arrived: ContinuousClock.Instant?
  /// When the current tip was asked for: the last tip fades for `tipLeavesSeconds` from then.
  @State private var asked: ContinuousClock.Instant = .now

  var body: some View {
    ZStack {
      // The dim reaches under the status bar and the home indicator; the tip keeps to the safe area,
      // except at a target in the screen's side margin, which takes the tip out to its own edge.
      GeometryReader { proxy in
        let global = proxy.frame(in: .global)
        let shown = light
        // While a tip settles the light follows the last target partly off screen too, as it
        // scrolls away; once settled it lights a target at least half on screen. Shut, it waits
        // under the dim at the new target, to open there.
        let area = tour.settling ? Self.place(shown.area, in: global) : Self.spot(shown.area, in: global)
        let hole = area ?? Self.closed(Self.place(shown.area, in: global), in: proxy.size)
        SpotlightShape(hole: hole)
          .fill(Palette.tourScrim.opacity(Tokens.Tour.dim), style: FillStyle(eoFill: true))
          // Taps go nowhere, on the lit target too: a tap meant for the tip never reaches a trading
          // control under it (Close all, the bot's controls).
          .contentShape(Rectangle())
          .onTapGesture {}
        // Shutting and opening is a fade of the dim over the light, in place: the light never
        // travels across a screen it does not belong to.
        RoundedRectangle(cornerRadius: Tokens.Tour.spotRadius, style: .continuous)
          .fill(Palette.tourScrim.opacity(Tokens.Tour.dim))
          .frame(width: hole.width, height: hole.height)
          .position(x: hole.midX, y: hole.midY)
          .opacity(shown.covered ? 1 : 0)
          .allowsHitTesting(false)
        // The ring shuts and opens with the light, fading as it does.
        RoundedRectangle(cornerRadius: Tokens.Tour.spotRadius, style: .continuous)
          .strokeBorder(Palette.accent, lineWidth: Tokens.Tour.ring)
          .frame(width: hole.width, height: hole.height)
          .position(x: hole.midX, y: hole.midY)
          .opacity(shown.covered || area == nil ? 0 : 1)
          .allowsHitTesting(false)
      }
      .ignoresSafeArea()
      .accessibilityHidden(true)
      GeometryReader { proxy in
        let global = proxy.frame(in: .global)
        // The new tip shows only once its target holds still (`settling`), beside the target
        // itself; until then the last tip fades beside the last target, never travelling.
        // The gear of an iPhone on its side stands in the safe area's margin, on screen all the same.
        let margins = proxy.safeAreaInsets
        let beside = tour.settling ? Self.place(tour.held, in: global) : Self.spot(tour.spot, in: global, margins: margins)
        let room = Self.room(usesRoom ? (tour.settling ? tour.heldRoom : tour.room) : nil, in: global)
        // The tip keeps a margin above the bar, and above the ✕ ask while it shows.
        let top = barHeight.map { room.maxY - Tokens.Tour.barMargin - $0 } ?? proxy.size.height
        let floor = top - Tokens.Tour.barMargin - ask
        let reach = Tokens.Tour.gap + Tokens.Tour.arrowHeight
        // Below the target where the tip fits above the bar, else above it where it fits, else
        // on the side with more room.
        let below = beside.map {
          TourTipPlacement.below($0, height: tipHeight, top: Tokens.Tour.gap, floor: floor)
        } ?? true
        // The tip's height as it will be drawn, measured while it is away too: a new tip shows at
        // once on the side it keeps.
        TourTip(step: step, regular: regular)
          .frame(width: TourTipPlacement.width(in: proxy.size.width, design: tipWidth))
          .fixedSize(horizontal: false, vertical: true)
          .hidden()
          .accessibilityHidden(true)
          .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            tipHeight = height
            tour.clearance.tip = height + reach
          }
        TourTipPlacement(target: beside, below: below, floor: floor, design: tipWidth, margins: margins) {
          // From one tip to the next the last tip fades where it is; the new one shows at its own
          // place once its target has settled, while the ring moves alone: a tip that travelled
          // with the ring would cross its new target on the way to the side it stands on.
          // Each tip its own view: the last one fades where it stands, never turned into the next.
          if active, !tour.settling {
            TourTip(step: step, regular: regular)
              .transition(tipTransition(scale: true))
              .id(step)
            if beside != nil {
              TourArrow(up: below)
                .fill(Palette.tourTip)
                .overlay(TourArrow(up: below).stroke(Palette.tourTipBorder, lineWidth: Tokens.Stroke.thin))
                .accessibilityHidden(true)
                .transition(tipTransition(scale: false))
                .id(step)
            }
          }
        }
        // The new tip shows a moment after the ring and the bar start moving, once the bar has
        // left the room the tip takes; the last tip leaves at once.
        .transaction(value: tour.settling) { transaction in
          guard !tour.settling, !reduceMotion else { return }
          transaction.animation = transaction.animation?.delay(Tokens.Tour.tipShowDelay)
        }
        if active { bar(in: room) }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityAddTraits(.isModal)
    .accessibilityAction(.escape) { tour.skip() }
    // Innermost, so that it wins over the new step's own: the last tip leaves quickly.
    .animation(settleMotion, value: tour.settling)
    .animation(reduceMotion ? nil : Tokens.Motion.standard, value: step)
    // Once settled the light follows its target's own moves (rows laid out late, a scroll that
    // corrects itself) with a short motion rather than a jump; while settling it is locked to the
    // last target, which a scroll moves with the content.
    .animation(reduceMotion || tour.settling ? nil : Tokens.Motion.quick, value: tour.spot)
    // A new tip's target is still being put in place (a screen sliding in, a form sizing its rows,
    // a scroll, the bar's room changing): the light waits on the last target, or shut on a new
    // screen, until the new one has held still for a moment, or for at most a while; then it
    // moves or opens once and the new tip shows. Between tips the light follows its target with
    // no motion of its own: a scroll moves it with the content.
    .task(id: Settle(step: step, screen: tour.screen, spot: tour.spot.map(Self.whole), room: tour.room,
      barHeight: barHeight, tipHeight: tipHeight, arrived: arrived)) {
      await settle(after: Tokens.Tour.settle)
    }
    .task(id: step) { await settle(after: Tokens.Tour.settleLimit) }
    // When the new tip's target first shows on its new screen: the screen is just starting to
    // slide or rise in.
    .onChange(of: Arrival(step: step, shown: tour.spot != nil), initial: true) { old, new in
      if new.step != old.step || arrived == nil { arrived = new.shown ? .now : nil }
    }
    .onChange(of: step) { asked = .now }
    .onChange(of: tour.settling, initial: true) { _, settling in
      if !settling { drawn = step }
    }
  }

  /// What the light shows (`light(spot:held:settling:drawn:screen:)`).
  private var light: TourLight {
    guard active else { return TourLight(area: tour.held ?? tour.spot, covered: true) }
    let screen: TourLight.Screen = tour.screenLeft ? .left : tour.heldElsewhere ? .leaving : .same
    return Self.light(spot: tour.spot, held: tour.held, settling: tour.settling, drawn: drawn, screen: screen)
  }

  /// Ends the tour's settling after `seconds`, unless the wait was started again or ended. A tip on
  /// a new screen waits too until that screen has slid or risen in since its target first showed:
  /// the system moves the whole screen, so the target's frame holds still while it moves.
  private func settle(after seconds: Double) async {
    guard active, tour.settling else { return }
    // The new screen is not there yet: its target's last frame may be a hidden copy's.
    if seconds < Tokens.Tour.settleLimit, tour.screen != step.screen { return }
    // A fallback target can show before the best one (a screen laying out its rows): the ring waits
    // for the best one, or the longest wait, rather than stop on the fallback and move again.
    if seconds < Tokens.Tour.settleLimit, !Self.bestShown(step, frames: tour.frames) { return }
    // The last tip fades where it stands before the new one shows: never moved while it fades.
    var wait = max(Duration.seconds(seconds), .seconds(Tokens.Tour.tipLeavesSeconds) - asked.duration(to: .now))
    if tour.heldElsewhere, seconds < Tokens.Tour.settleLimit {
      guard let arrived else { return }
      // Only a pushed screen or a sheet slides in; a tab's screen shows at once, and its target's
      // own moves (rows rising in) restart the wait by themselves.
      if tour.slides {
        wait = max(wait, .seconds(Tokens.Tour.screenSlide) - arrived.duration(to: .now))
      }
    }
    try? await Task.sleep(for: wait)
    guard !Task.isCancelled, tour.settling else { return }
    tour.settled()
  }

  /// What a settling target's wait restarts on: any move of the target, or a new tip.
  private struct Settle: Equatable {
    let step: TourStep
    let screen: TourScreen?
    let spot: CGRect?
    let room: CGRect?
    let barHeight: CGFloat?
    let tipHeight: CGFloat
    let arrived: ContinuousClock.Instant?
  }

  /// The tip shown and whether its target is on screen, for when the target first showed.
  private struct Arrival: Equatable {
    let step: TourStep
    let shown: Bool
  }

  /// The tip leaving where it stands and the new one showing where it stands, a little grown
  /// (`scale`: the tip itself, not under Reduce Motion), never moving between them.
  private func tipTransition(scale: Bool) -> AnyTransition {
    scale && !reduceMotion ? .opacity.combined(with: .scale(scale: Tokens.Tour.tipShowScale)) : .opacity
  }

  /// The last tip leaves quickly; the ring then moves and the new tip shows in one spring. Under
  /// Reduce Motion both are the short fade.
  private var settleMotion: Animation {
    tour.settling || reduceMotion ? Tokens.Tour.tipLeaves : Tokens.Motion.standard
  }

  /// The bar, centred in `room` a margin above its bottom: as wide as the room less its margins on
  /// the iPhone, the design's width on the Mac's screens. The Mac's keys go under it.
  private func bar(in room: CGRect) -> some View {
    let wide = room.width - Tokens.Tour.barMargin - Tokens.Tour.barMargin
    let width = max(regular ? min(Tokens.Tour.barWidth, wide) : wide, 0)
    return VStack(spacing: Tokens.Space.xs) {
      TourBar(step: step, tour: tour, ask: $ask)
        .frame(width: width)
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
    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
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
}

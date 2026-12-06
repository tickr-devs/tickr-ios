import SwiftUI
import TickrKit

extension EnvironmentValues {
  /// The scroll view that scrolls a tour target into view (`tourScroll`), by its id; nil outside one.
  @Entry var tourScroller: UUID?
}

// A screen scrolling the first-run tour's target into view (`tourScroll`, TourHost.swift).

/// Scrolls to what the current tip points at: when the tip changes, and again when the target to
/// scroll to changes (a tab that shows its screen only now: the tip first lights the tab, then
/// the view on the screen once it reports). Where the target is known it lands where its lit
/// area and its tip both fit between the scroll view's top and the tour's bar (`TourScrollAim`),
/// and once the scroll stops it is moved again if it is still not there (a form that built the
/// rows below its id only on the way). While the tip's best target has not reported yet it
/// scrolls again, unanimated, each time the content moves or resizes: a sheet still presenting,
/// or a form that builds its rows only as it lays them out, drops the first scroll. While the
/// tour runs the content ends the bar's height lower, so a target at its very end can scroll
/// clear of the bar.
struct TourScroll: ViewModifier {
  let proxy: ScrollViewProxy
  /// Put on the scrolling view itself: the room for the bar is a content margin, not padding.
  let scrollView: Bool
  @State private var tour = Container.shared.tour()
  /// The scroll view's frame, in the window's coordinates.
  @State private var viewport: CGRect?
  /// The scroll view's content insets: its bars and safe area, and the bar's margin on a form.
  @State private var insets = EdgeInsets()
  /// Nobody and nothing scrolls it now.
  @State private var idle = true
  /// How many times this tip's target was moved again after a scroll stopped.
  @State private var nudges = 0
  /// How far the content can still move, for where a target scrolled to comes to rest.
  @State private var travel = TourScrollTravel()
  /// This scroll view, as its targets report it (`tourScroller`).
  @State private var id = UUID()
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// The room the bar takes at the content's end while the tour runs.
  private var reserve: CGFloat { tour.running ? Tokens.Tour.barHeight + Tokens.Tour.barMargin : 0 }

  func body(content: Content) -> some View {
    content
      .environment(\.tourScroller, id)
      .padding(.bottom, scrollView ? 0 : reserve)
      // nil keeps the scroll view's own margin while the tour is off, or on content.
      .contentMargins(.bottom, scrollView && tour.running ? reserve : nil, for: .scrollContent)
      .onChange(of: tour.step, initial: true) { _, _ in
        nudges = 0
        scroll(animated: true)
        land()
      }
      .onChange(of: aim) { _, _ in scroll(animated: true) }
      .onGeometryChange(for: CGRect?.self) { proxy in
        // On a form the view is the scroll view; on content, the scroll view around it.
        let frame = proxy.frame(in: .global)
        return scrollView ? frame : proxy.bounds(of: .scrollView)?.offsetBy(dx: frame.minX, dy: frame.minY)
      } action: { frame in
        viewport = frame
        retry()
        land()
      }
      .onScrollGeometryChange(for: CGSize.self) { $0.contentSize } action: { _, _ in retry() }
      .onScrollGeometryChange(for: EdgeInsets.self) { $0.contentInsets } action: { _, new in insets = new }
      .onScrollGeometryChange(for: TourScrollTravel.self) { TourScrollTravel($0) } action: { _, new in travel = new }
      .onScrollPhaseChange { _, phase in
        idle = phase == .idle
        // A scroll while a tip settles moves other content under the held area (`Tour.scroll`).
        tour.scroll(!idle)
        if idle { settle() }
        land()
      }
      .onChange(of: tour.spot) { _, _ in
        if idle { settle() }
        land()
      }
      .onChange(of: tour.clearance) { _, _ in land() }
      .onDisappear {
        tour.land(nil, by: id)
        if !idle { tour.scroll(false) }
      }
  }

  /// Tells the tour where the target this scroll view moves will rest, as far as the content can
  /// move: nil once it rests there, or while this scroll view does not hold it.
  private func land() {
    guard let target = aim, tour.scroller(of: target) == id else {
      tour.land(nil, by: id)
      return
    }
    var landing: CGRect?
    if !idle || nudges < Tokens.Tour.scrollNudges, let fit, let frame = tour.frames[target] {
      let shift = travel.clamp(fit.shift(target: frame))
      if abs(shift) > Tokens.Tour.scrollTolerance { landing = frame.offsetBy(dx: 0, dy: shift) }
    }
    // A scroll moves the target a little on every frame; where it rests stays within a point.
    if let landing, let old = tour.landing, abs(landing.minY - old.minY) <= Tokens.Tour.scrollTolerance,
      abs(landing.height - old.height) <= Tokens.Tour.scrollTolerance { return }
    tour.land(landing, by: id)
  }

  /// What to scroll to: the tip's first target on screen, else its first.
  private var aim: TourTarget? {
    guard let targets = tour.step?.targets else { return nil }
    return targets.first { tour.frames[$0] != nil } ?? targets.first
  }

  /// Where the lit area must fit: the scroll view less its insets, above the bar.
  private var fit: TourScrollAim? {
    guard let viewport else { return nil }
    let visible = CGRect(x: viewport.minX + insets.leading, y: viewport.minY + insets.top,
      width: viewport.width - insets.leading - insets.trailing, height: viewport.height - insets.top - insets.bottom)
    return TourScrollAim(visible: visible, floor: tour.clearance.floor, tip: tour.clearance.tip)
  }

  /// The target to scroll to has not reported: the last scroll may have been dropped. Once one of
  /// the tip's targets has, the scroll to it stands (a retry to another would undo it).
  private func retry() {
    guard let target = aim, tour.frames[target] == nil else { return }
    scroll(to: target, animated: false)
  }

  /// The scroll stopped with the target still not where it fits: moved once more, a few times at
  /// most a tip.
  private func settle() {
    guard nudges < Tokens.Tour.scrollNudges, let target = aim, let fit, let frame = tour.frames[target],
      abs(fit.shift(target: frame)) > Tokens.Tour.scrollTolerance else { return }
    nudges += 1
    scroll(to: target, animated: true)
  }

  /// Unanimated, a repeat lands at once: its own move reports no further change.
  private func scroll(to target: TourTarget? = nil, animated: Bool) {
    guard let target = target ?? aim else { return }
    // The view carrying the scroll id: a whole target's own, a form section's first row.
    let anchor = fit.flatMap { fit in
      tour.frames[target].flatMap { frame in
        fit.anchor(id: tour.anchor(target) ?? frame, shift: fit.shift(target: frame))
      }
    }
    withAnimation(animated && !reduceMotion ? Tokens.Motion.standard : nil) {
      proxy.scrollTo(target, anchor: anchor ?? .center)
    }
  }
}

/// Where a scroll view puts a tour target: its lit area and its tip fit between the top of the
/// scroll view's visible part and the tour's bar, the two centred together, the tip below. A
/// target too tall for both keeps its whole lit area in view, the tip above it; one too tall for
/// that shows its top.
struct TourScrollAim: Equatable {
  /// The scroll view's visible part, its frame less its content insets, in the window's coordinates.
  let visible: CGRect
  /// The lowest the lit area may reach (`TourClearance.floor`); nil where the bar is not drawn yet.
  let floor: CGFloat?
  /// The room the tip takes beside the lit area.
  let tip: CGFloat

  /// How far the target at `target` (its frame) must move down, negative up, to sit where it fits.
  func shift(target: CGRect) -> CGFloat {
    let spot = target.insetBy(dx: -Tokens.Tour.spotPadding, dy: -Tokens.Tour.spotPadding)
    let top = visible.minY
    let bottom = min(visible.maxY, floor ?? visible.maxY)
    let room = bottom - top
    let want: CGFloat
    if spot.height + tip <= room {
      want = top + (room - spot.height - tip) / 2
    } else if spot.height <= room {
      want = bottom - spot.height
    } else {
      want = top
    }
    return want - spot.minY
  }

  /// The anchor that moves the view carrying the scroll id, now at `id`, down by `shift`: a scroll
  /// to it puts its top at the visible part's top plus the anchor's share of the room the view
  /// leaves (the visible height less its own). Nil where the view fills the visible part.
  func anchor(id: CGRect, shift: CGFloat) -> UnitPoint? {
    let span = visible.height - id.height
    guard span > Tokens.Tour.scrollTolerance else { return nil }
    let share = (id.minY + shift - visible.minY) / span
    return UnitPoint(x: UnitPoint.center.x, y: min(max(share, 0), 1))
  }
}

/// How far a scroll view's content can still move from where it is: down until its top shows,
/// up until its end does. A scroll to a target stops there, short of where the target fits.
struct TourScrollTravel: Equatable {
  /// How far the content can move down, in points.
  var down: CGFloat = 0
  /// How far the content can move up, in points.
  var up: CGFloat = 0

  init(down: CGFloat = 0, up: CGFloat = 0) {
    self.down = max(down, 0)
    self.up = max(up, 0)
  }

  init(_ geometry: ScrollGeometry) {
    let top = -geometry.contentInsets.top
    let end = max(geometry.contentSize.height + geometry.contentInsets.bottom - geometry.containerSize.height, top)
    self.init(down: geometry.contentOffset.y - top, up: end - geometry.contentOffset.y)
  }

  /// `shift` (down positive, as `TourScrollAim.shift`) as far as the content can move.
  func clamp(_ shift: CGFloat) -> CGFloat {
    min(max(shift, -up), down)
  }
}

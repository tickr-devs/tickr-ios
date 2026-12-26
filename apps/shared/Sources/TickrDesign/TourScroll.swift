import SwiftUI
import TickrKit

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
/// clear of the bar. A target at the screen's top (`TourTarget.atTop`) stands in the navigation bar or
/// in the header the content starts with: for it the tip's own screen goes back to its content's top,
/// where a low screen that slides its bar away with the content shows the bar again.
struct TourScroll: ViewModifier {
  let proxy: ScrollViewProxy
  /// The tour's name of the screen this scrolls; nil for one no tip shows on.
  let screen: TourScreen?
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
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// The room the bar takes at the content's end while the tour runs.
  private var reserve: CGFloat { tour.running ? Tokens.Tour.barHeight + Tokens.Tour.barMargin : 0 }

  func body(content: Content) -> some View {
    content
      .padding(.bottom, scrollView ? 0 : reserve)
      .background(alignment: .top) {
        if !scrollView { Color.clear.frame(height: Tokens.Stroke.thin).id(Top()) }
      }
      // nil keeps the scroll view's own margin while the tour is off, or on content.
      .contentMargins(.bottom, scrollView && tour.running ? reserve : nil, for: .scrollContent)
      .onChange(of: tour.step, initial: true) { _, _ in
        nudges = 0
        scroll(animated: true)
      }
      .onChange(of: aim) { _, _ in scroll(animated: true) }
      .onGeometryChange(for: CGRect?.self) { proxy in
        // On a form the view is the scroll view; on content, the scroll view around it.
        let frame = proxy.frame(in: .global)
        return scrollView ? frame : proxy.bounds(of: .scrollView)?.offsetBy(dx: frame.minX, dy: frame.minY)
      } action: { frame in
        viewport = frame
        retry()
      }
      .onScrollGeometryChange(for: CGSize.self) { $0.contentSize } action: { _, _ in retry() }
      .onScrollGeometryChange(for: EdgeInsets.self) { $0.contentInsets } action: { _, new in insets = new }
      .onScrollPhaseChange { _, phase in
        idle = phase == .idle
        if idle { settle() }
      }
      .onChange(of: tour.spot) { _, _ in
        if idle { settle() }
      }
  }

  /// What to scroll to: the tip's first target on screen, else its first.
  private var aim: TourTarget? {
    guard let targets = tour.step?.targets else { return nil }
    return targets.first { tour.frames[$0] != nil } ?? targets.first
  }

  /// The tip points at the top of its screen.
  private var aimsAtTop: Bool {
    tour.step.map { Self.aimsAtTop($0, shown: { tour.frames[$0] != nil }) } ?? false
  }

  /// Whether the tip of `step` points at the top of its screen: its first target on screen is there,
  /// or none is on screen and one could be there.
  nonisolated static func aimsAtTop(_ step: TourStep, shown: (TourTarget) -> Bool) -> Bool {
    guard let first = step.targets.first(where: shown) else { return step.targets.contains(where: \.atTop) }
    return first.atTop
  }

  /// Whether `screen` goes back to its top for a tip of `step` there: only the tip's own screen. The
  /// other tabs stay alive and see the same step, and must keep their place.
  nonisolated static func goesToTop(_ step: TourStep?, on screen: TourScreen?) -> Bool {
    screen != nil && step?.screen == screen
  }

  /// The scroll id of the content's top.
  private struct Top: Hashable {}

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
    guard !aimsAtTop, nudges < Tokens.Tour.scrollNudges, let target = aim, let fit, let frame = tour.frames[target],
      abs(fit.shift(target: frame)) > Tokens.Tour.scrollTolerance else { return }
    nudges += 1
    scroll(to: target, animated: true)
  }

  /// Unanimated, a repeat lands at once: its own move reports no further change.
  private func scroll(to target: TourTarget? = nil, animated: Bool) {
    guard !aimsAtTop else {
      guard Self.goesToTop(tour.step, on: screen) else { return }
      withAnimation(animated && !reduceMotion ? Tokens.Tour.scroll : nil) { proxy.scrollTo(Top(), anchor: .top) }
      return
    }
    guard let target = target ?? aim else { return }
    // The view carrying the scroll id: a whole target's own, a form section's first row.
    let anchor = fit.flatMap { fit in
      tour.frames[target].flatMap { frame in
        fit.anchor(id: tour.anchor(target) ?? frame, shift: fit.shift(target: frame))
      }
    }
    withAnimation(animated && !reduceMotion ? Tokens.Tour.scroll : nil) {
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

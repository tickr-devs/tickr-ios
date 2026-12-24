import SwiftUI
import TickrDesign
import UIKit

/// Pull-to-refresh with the design's own ring (mockup p-refresh v220) over the system's
/// refresh behaviour, which the screens keep (`.refreshable`): the system's spinner is hidden
/// (`hideSystemSpinner()`), and the ring (`RefreshRing`) stands in the band the system gives its
/// own spinner, right under the bar's compact row, centred in the gap the pull opens there and cut
/// off at the gap's edge, so it never covers the large title or the content. Its arc fills with
/// the pull, then turns while the refresh runs, at least one turn.
/// Apply it on the scroll view or form itself, before the screen's `.refreshable`: it wraps that
/// action to know when the refresh runs. A screen without a refresh action is left as it is.
struct PullRefresh: ViewModifier {
  @Environment(\.refresh) private var refresh
  /// The pull as last measured. The body reads none of it: a value read here that changes on every
  /// frame of a scroll would run the whole modifier, its refresh action and its probe on each one.
  @State private var pull = PullState()
  /// Whether a finger is on the scroll view, and who waits for it to lift (`FingerLift`).
  @State private var lift = FingerLift()

  func body(content: Content) -> some View {
    if PullProbe.variant == "B" {
      content.background { PullProbe() }
    } else if let refresh, PullProbe.variant == "E" {
      content
        .refreshable { await refresh() }
        .background { PullBand(pull: pull, lift: lift) }
        .background { PullProbe() }
    } else if let refresh, PullProbe.variant == "F" {
      content
        .refreshable { await refresh() }
        .onScrollGeometryChange(for: [CGFloat].self) { [$0.contentInsets.top, $0.contentOffset.y] } action: { _, new in
          pull.moved(inset: new[0], offset: new[1])
        }
        .onScrollPhaseChange { _, phase in pull.phase(idle: phase == .idle) }
        .overlay(alignment: .top) { PullRing(pull: pull) }
        .background { PullProbe() }
    } else if let refresh {
      content
        .background { PullProbe() }
        .onScrollGeometryChange(for: [CGFloat].self) { geometry in
          [geometry.contentInsets.top, geometry.contentOffset.y]
        } action: { _, new in
          pull.moved(inset: new[0], offset: new[1])
        }
        .onScrollPhaseChange { _, phase in pull.phase(idle: phase == .idle) }
        .refreshable {
          pull.began()
          let clock = ContinuousClock()
          let started = clock.now
          await refresh()
          try? await clock.sleep(until: started + .seconds(Tokens.Loading.refreshMinimumSeconds))
          // Ended under a finger, or while a Form's list still bounces back from the release,
          // UIKit snaps a large title and the content up for a frame and lands them elsewhere;
          // ended once the scroll view rests, the gap closes in one movement.
          await lift.lifted()
          lift.close()
          pull.ended()
        }
        .background { PullBand(pull: pull, lift: lift) }
        .overlay(alignment: .top) { PullRing(pull: pull) }
    } else {
      content
    }
  }
}

/// The pull on one scroll view. Its observed values change only while the content is pulled below
/// its top or a refresh runs, or when the resting inset changes: scrolling the content redraws nothing.
@MainActor @Observable final class PullState {
  /// The gap the pull opens under the bar, in points (`PullRefreshGap.gap`): 0 while scrolled.
  private(set) var gap: CGFloat = 0
  /// The scroll view's top inset at rest: the bar's alone, taken only while nobody scrolls and no
  /// refresh runs, so UIKit's refresh inset never counts as part of it.
  private(set) var rest: CGFloat?
  private(set) var refreshing = false
  /// A refresh has ended and its gap is closing: the ring stays whole until the gap is shut.
  private(set) var closing = false
  /// The top of the band the system gives its refresh spinner, in global coordinates
  /// (`RefreshBandProbe`).
  var bandTop: CGFloat?
  /// The top inset and offset as last measured, in points, and whether nobody scrolls.
  @ObservationIgnored private var inset: CGFloat = 0
  @ObservationIgnored private var offset: CGFloat = 0
  @ObservationIgnored private var idle = true

  func moved(inset: CGFloat, offset: CGFloat) {
    self.inset = inset
    self.offset = offset
    settle()
  }

  func phase(idle: Bool) {
    self.idle = idle
    settle()
  }

  func began() { refreshing = true }

  func ended() {
    closing = true
    refreshing = false
    settle()
  }

  /// Takes the inset as the resting one while nothing moves and no refresh runs, then the gap
  /// against it; a closed gap ends the closing. An observed value is written only when it changes.
  private func settle() {
    let still = idle && !refreshing
    if still && rest != inset { rest = inset }
    let opened = rest.map { PullRefreshGap.gap(offset: offset, rest: $0) } ?? 0
    if gap != opened { gap = opened }
    if still && closing && opened == 0 { closing = false }
  }
}

/// The probe behind the scroll view, read again as the pull moves: a view of its own, so only it
/// updates with the pull.
private struct PullBand: View {
  @Bindable var pull: PullState
  let lift: FingerLift

  var body: some View {
    RefreshBandProbe(top: $pull.bandTop, lift: lift, gap: pull.gap, rest: pull.rest)
  }
}

/// The ring in the gap the pull opens, likewise a view of its own.
private struct PullRing: View {
  let pull: PullState

  var body: some View {
    GeometryReader { geometry in
      let gap = pull.gap
      if gap > 0 {
        let top = pull.bandTop.map { $0 - geometry.frame(in: .global).minY } ?? geometry.safeAreaInsets.top
        Color.clear
          .frame(width: geometry.size.width, height: gap)
          .overlay(alignment: .top) {
            RefreshRing(fill: pull.refreshing ? nil : pull.closing ? 1 : PullRefreshGap.fill(pull: gap))
              .offset(y: PullRefreshGap.ringTop(gap: gap))
          }
          .clipped()
          .offset(y: top)
      }
    }
    .ignoresSafeArea()
    .allowsHitTesting(false)
  }
}

/// Whether a finger is on the scroll view or its release still moves it, and the refreshes
/// waiting for it to rest. Held in `@State` only to keep one per scroll view; nothing on screen
/// reads it.
@MainActor final class FingerLift {
  private var waiting: [CheckedContinuation<Void, Never>] = []
  private(set) var touching = false
  /// The scroll view whose refresh this ends (`close()`), once the probe found it.
  weak var scroll: UIScrollView?

  /// Ends the scroll view's refresh and, while the content still stands below the top in the
  /// gap, glides it back to the top. A Form's list, left to drop the refresh inset by itself at
  /// rest, jumped its content up past the top in one frame and collapsed the large title; a
  /// ScrollView closes the same way. Content scrolled down during the refresh stays where it is:
  /// ending the refresh moves the offset by the inset it drops, so the offset from before is put
  /// back and the content does not shift by the ring's height. The system's own end that follows
  /// the refresh action finds nothing left to end.
  func close() {
    guard let scroll, let control = scroll.refreshControl, control.isRefreshing else { return }
    let before = scroll.contentOffset
    control.endRefreshing()
    let top = -scroll.adjustedContentInset.top
    guard before.y < top else {
      if scroll.contentOffset != before { scroll.contentOffset = before }
      return
    }
    scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: top), animated: true)
  }

  /// The scroll view is held or moving (true) or at rest (false); resting frees every waiter.
  func touch(_ on: Bool) {
    touching = on
    if !on { release() }
  }

  /// Returns once the scroll view rests (at once when it does).
  func lifted() async {
    guard touching else { return }
    await withCheckedContinuation { waiting.append($0) }
  }

  private func release() {
    let ready = waiting
    waiting = []
    ready.forEach { $0.resume() }
  }
}

/// Where the pull-to-refresh ring stands: pure, so the tests check it.
enum PullRefreshGap {
  /// The gap under the bar, in points: how far the content's top stands below where it rests.
  /// Measured against the resting inset, not the current one: UIKit adds its refresh inset
  /// (`Tokens.Loading.refreshInset`) the moment the refresh starts, while the finger still pulls,
  /// and a gap read against the current inset fell by that much in one frame, so the full ring
  /// jumped up and back down.
  static func gap(offset: CGFloat, rest: CGFloat) -> CGFloat {
    max(-(offset + rest), 0)
  }

  /// The arc's share of the ring while the finger pulls: full where the refresh starts.
  static func fill(pull: CGFloat) -> Double {
    Double(min(max(pull / Tokens.Loading.refreshTrigger, 0), 1))
  }

  /// The ring's top in the gap: centred once the gap holds it; before that its bottom follows the
  /// gap's lower edge, so it slides out from under the bar.
  static func ringTop(gap: CGFloat) -> CGFloat {
    let room = gap - Tokens.Loading.refreshSpinner
    return room < 0 ? room : room / 2
  }
}

/// Reads where the system puts its refresh spinner: the top of the scroll view's refresh control,
/// in window coordinates. It stands behind the scroll view, finds that scroll view (the nearest
/// one with a refresh control) and reads the control's frame as the pull moves it.
struct RefreshBandProbe: UIViewRepresentable {
  @Binding var top: CGFloat?
  /// Told when a finger touches the scroll view and when the scroll view rests again.
  let lift: FingerLift
  /// The pull's gap and the resting inset, only so the frame is read again as they change.
  let gap: CGFloat
  let rest: CGFloat?

  func makeUIView(context: Context) -> RefreshBandProbeView { RefreshBandProbeView(lift: lift) }

  func updateUIView(_ view: RefreshBandProbeView, context: Context) {
    let read = view.bandTop()
    if let read, read != top {
      let binding = $top
      Task { @MainActor in binding.wrappedValue = read }
    }
  }
}

/// The view behind `RefreshBandProbe`.
final class RefreshBandProbeView: UIView {
  private weak var scroll: UIScrollView?
  private let lift: FingerLift
  /// Ticks each frame after a release that set the scroll view moving, until it rests or
  /// `Tokens.Loading.refreshSettleSeconds` have passed since `released`.
  private var settling: CADisplayLink?
  private var released: CFTimeInterval = .zero

  init(lift: FingerLift) {
    self.lift = lift
    super.init(frame: .zero)
    isUserInteractionEnabled = false
  }

  required init?(coder: NSCoder) { nil }

  /// The refresh control's top in window coordinates, once the scroll view and its control exist
  /// and no refresh runs.
  func bandTop() -> CGFloat? {
    if scroll?.refreshControl == nil, let found = Self.find(from: self), found !== scroll {
      scroll?.panGestureRecognizer.removeTarget(self, action: #selector(panned(_:)))
      scroll = found
      lift.scroll = found
      // The pan says when the finger lifts on a ScrollView and a Form alike; a Form's List
      // reports no scroll phase to SwiftUI. Added once per scroll view found.
      found.panGestureRecognizer.addTarget(self, action: #selector(panned(_:)))
    }
    // Not read while a refresh runs: the band stands where it stood when the refresh began. On an
    // iPhone, Home's top inset can flip for a frame while it runs, and following the flip moved
    // the ring and wrote state on every flip.
    guard let control = scroll?.refreshControl, control.window != nil, !control.isRefreshing else { return nil }
    return control.convert(control.bounds, to: nil).minY
  }

  @objc private func panned(_ pan: UIPanGestureRecognizer) {
    switch pan.state {
    case .began, .changed:
      stopSettling()
      lift.touch(true)
    default:
      // A release past the top bounces the content back to the refresh inset: the scroll view
      // decelerates until it rests there.
      if scroll?.isDecelerating == true {
        guard settling == nil else { return }
        released = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(ticked))
        link.add(to: .main, forMode: .common)
        settling = link
      } else {
        lift.touch(false)
      }
    }
  }

  @objc private func ticked() {
    let waited = CACurrentMediaTime() - released
    guard scroll?.isDecelerating != true || waited >= Tokens.Loading.refreshSettleSeconds else { return }
    stopSettling()
    lift.touch(false)
  }

  private func stopSettling() {
    settling?.invalidate()
    settling = nil
  }

  /// The nearest scroll view with a refresh control among this view's ancestors' subtrees that
  /// is on screen where this view is: a pushed screen's own, never the refreshable list of the
  /// screen under it in the navigation stack.
  private static func find(from view: UIView) -> UIScrollView? {
    guard view.window != nil else { return nil }
    let centre = view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
    var ancestor = view.superview
    while let current = ancestor {
      if let found = search(current, at: centre) { return found }
      ancestor = current.superview
    }
    return nil
  }

  private static func search(_ view: UIView, at centre: CGPoint) -> UIScrollView? {
    guard view.window != nil, !view.isHidden else { return nil }
    if let scroll = view as? UIScrollView, scroll.refreshControl != nil,
      scroll.convert(scroll.bounds, to: nil).contains(centre) {
      return scroll
    }
    for child in view.subviews {
      if let found = search(child, at: centre) { return found }
    }
    return nil
  }
}

extension View {
  /// The design's pull-to-refresh ring over the screen's `.refreshable` (`PullRefresh`).
  func pullRefreshRing() -> some View { modifier(PullRefresh()) }
}

/// The system's refresh spinner, hidden: the screens show the design's ring (`PullRefresh`) in its
/// place. Set once at launch, on the appearance of every refresh control.
enum SystemRefreshIndicator {
  @MainActor static func hide() {
    UIRefreshControl.appearance().tintColor = .clear
  }
}

/// Debug only, never merged: logs the scroll view under it on every frame and picks a variant by the
/// launch argument `-pullVariant`.
struct PullProbe: UIViewRepresentable {
  static let variant = UserDefaults.standard.string(forKey: "pullVariant") ?? "A"

  func makeUIView(context: Context) -> PullProbeView { PullProbeView(frame: .zero) }
  func updateUIView(_ view: PullProbeView, context: Context) {}
}

final class PullProbeView: UIView {
  private var link: CADisplayLink?
  private weak var scroll: UIScrollView?
  private var last = ""

  override func didMoveToWindow() {
    super.didMoveToWindow()
    link?.invalidate()
    link = nil
    guard window != nil else { return }
    let link = CADisplayLink(target: self, selector: #selector(tick))
    link.add(to: .main, forMode: .common)
    self.link = link
  }

  @objc private func tick(_ link: CADisplayLink) {
    if scroll?.window == nil { scroll = found() }
    guard let scroll else { return }
    let bar = navigationBar(scroll)
    let line = String(
      format: "off=%.1f adj=%.1f set=%.1f content=%.0f view=%.0f bar=%.1f touch=%d drag=%d decel=%d refresh=%d keys=%@",
      scroll.contentOffset.y, scroll.adjustedContentInset.top, scroll.contentInset.top, scroll.contentSize.height,
      scroll.bounds.height, bar, scroll.isTracking ? 1 : 0, scroll.isDragging ? 1 : 0, scroll.isDecelerating ? 1 : 0,
      scroll.refreshControl?.isRefreshing == true ? 1 : 0, (scroll.layer.animationKeys() ?? []).joined(separator: "+"))
    guard line != last else { return }
    last = line
    NSLog("PULL %@ %.3f %@", PullProbe.variant, link.timestamp, line)
  }

  private func navigationBar(_ scroll: UIView) -> CGFloat {
    var next: UIResponder? = scroll
    while let responder = next {
      if let controller = responder as? UIViewController, let bar = controller.navigationController?.navigationBar {
        return bar.frame.height
      }
      next = responder.next
    }
    return -1
  }

  /// The nearest vertical scroll view on screen where this view is.
  private func found() -> UIScrollView? {
    let centre = convert(CGPoint(x: bounds.midX, y: bounds.midY), to: nil)
    var ancestor = superview
    while let current = ancestor {
      if let found = search(current, centre) { return found }
      ancestor = current.superview
    }
    return nil
  }

  private func search(_ view: UIView, _ centre: CGPoint) -> UIScrollView? {
    if let scroll = view as? UIScrollView, scroll.convert(scroll.bounds, to: nil).contains(centre),
      scroll.bounds.height > scroll.window?.bounds.midY ?? .infinity {
      return scroll
    }
    for child in view.subviews {
      if let found = search(child, centre) { return found }
    }
    return nil
  }
}

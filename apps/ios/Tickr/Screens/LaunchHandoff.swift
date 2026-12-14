import SwiftUI
import TickrDesign
import TickrKit
import UIKit

/// The app's opening (mockup v189, page p-logo option B): it starts exactly as the system's launch
/// screen (the window background with the wordmark's "t" centred in the safe area, Support/
/// Info.plist `UILaunchScreen`), slides "ickr" out of the mark, then flies the wordmark into Home's
/// title (or onto the sign-in's wordmark, when the phone has no sign-in) while the background fades
/// and the screen shows through. Home's cards rise right after it lands (the board's `lrise` after
/// `lfly`). Under Reduce Motion it only cross-fades.
///
/// The reveal is SwiftUI's, centred in the safe area as the launch screen centres the mark. The
/// flight and the fade run in Core Animation (`LaunchFlight`), not as SwiftUI animations: those
/// are stepped on the main thread, and Home drawing itself for the first time under the overlay
/// (about 45 ms on an iPhone 17 Pro Max) cost the flight's last frames. As the flight starts, the
/// SwiftUI wordmark gives way to the UIKit one in the same frame, at the same place and size.
struct LaunchHandoff: View {
  /// Height of the navigation bar's row: where Home's wordmark sits until it has reported its place.
  static let navigationBarHeight: CGFloat = 44

  @Environment(AppModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var revealed = false
  /// Whether the wordmark's flight has started.
  @State private var flown = false
  @State private var faded = false
  /// This view's origin on screen, to place the estimated landing before Home reports its own.
  @State private var origin = CGPoint.zero
  /// Called as the wordmark's flight starts (at once under Reduce Motion): the screen below may
  /// prepare to assemble as it lands.
  let flying: () -> Void
  /// Called when the wordmark has landed on Home's (at once under Reduce Motion): the screen below
  /// may assemble, and Home's own wordmark shows under the flying one.
  let landed: () -> Void
  /// Called when the opening is over and the overlay can go.
  let finished: () -> Void

  var body: some View {
    // Home's wordmark as it last reported its place, else where the bar puts it: followed while
    // the flight runs, as Home may report its place only as the wordmark lands.
    let estimate = CGPoint(x: origin.x + Tokens.Space.l + Wordmark.width(height: model.homeMarkHeight) / 2,
      y: origin.y + Self.navigationBarHeight / 2)
    ZStack {
      LaunchFlight(landing: flown ? model.homeMarkCentre ?? estimate : nil,
        scale: model.homeMarkHeight / Tokens.Size.wordmarkLaunch)
        .ignoresSafeArea()
      if !flown {
        GeometryReader { geometry in
          Wordmark(height: Tokens.Size.wordmarkLaunch, rest: revealed ? 1 : .zero)
            .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
      }
    }
    .opacity(faded ? 0 : 1)
    .onGeometryChange(for: CGPoint.self) { $0.frame(in: .global).origin } action: { origin = $0 }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
    .task { await play() }
  }

  private func play() async {
    if reduceMotion {
      flying()
      landed()
      withAnimation(.easeOut(duration: Tokens.Motion.launchFadeSeconds)) { faded = true } completion: { finished() }
      return
    }
    // The hold counts from the reveal's end, not its start: the reveal may begin late while the
    // first screen is drawn.
    await withCheckedContinuation { done in
      withAnimation(Tokens.Motion.wordmarkReveal) { revealed = true } completion: { done.resume() }
    }
    try? await Task.sleep(for: .seconds(Tokens.Motion.launchHoldSeconds))
    flown = true
    flying()
    try? await Task.sleep(for: .seconds(Tokens.Motion.launchFlySeconds))
    // Home's wordmark shows at once under the landed one, which covers it exactly (same place,
    // size and colour); the flying one goes only once Home's is drawn, so the header is never
    // without a wordmark.
    landed()
    try? await Task.sleep(for: .seconds(Tokens.Motion.launchHandoverSeconds))
    finished()
  }
}

/// Which reported frames of Home's wordmark the opening may land on. Main-actor isolated, as the
/// wordmark's measure is.
@MainActor
enum LaunchLanding {
  /// How far a frame's width may stand from the whole wordmark's, in points: the text's measure and
  /// the pixel rounding differ by well under this (the landed wordmark stood 0.33 pt from Home's),
  /// a passing layout by the width of "ickr.bot".
  static let widthTolerance: CGFloat = 2

  /// Whether `frame` holds the whole wordmark at `height` on screen, not a passing layout of it:
  /// while the bar places its items it reports the wordmark narrower, and whole but partly off the
  /// screen's left edge (47 pt left of its place on an iPhone 17 Pro Max).
  static func isWhole(_ frame: CGRect, height: CGFloat) -> Bool {
    abs(frame.width - Wordmark.width(height: height)) <= widthTolerance && frame.minX >= .zero
  }
}

/// The launch background and the whole wordmark on it, moved by Core Animation: the flight into
/// Home's title and the background's fade are one UIKit animation, which the render server plays at
/// the display's rate whatever the main thread does. The wordmark stays hidden until the flight
/// starts (`LaunchHandoff` draws it during the reveal).
struct LaunchFlight: UIViewRepresentable {
  /// Where the wordmark's centre goes, in window coordinates; nil while it waits centred. A new
  /// place while it flies re-aims the rest of the flight.
  let landing: CGPoint?
  /// The wordmark's size in Home's title against its launch size.
  let scale: CGFloat

  func makeUIView(context: Context) -> LaunchFlightView {
    LaunchFlightView()
  }

  func updateUIView(_ view: LaunchFlightView, context: Context) {
    if let landing { view.fly(to: landing, scale: scale) }
  }
}

/// The view behind `LaunchFlight`: the background colour over the whole window and the hosted
/// wordmark centred in the window's safe area, as the system's launch screen centres the mark. The
/// view itself ignores the safe area, so it reads the window's.
final class LaunchFlightView: UIView {
  private let backdrop = UIView()
  private let mark = UIHostingController(rootView: LaunchMark())
  private var flying = false
  /// Where the flight aims, in this view's coordinates, and when it lands (media time).
  private var aim: CGPoint?
  private var arrival: CFTimeInterval = .zero

  init() {
    super.init(frame: .zero)
    backdrop.backgroundColor = Palette.uiKit(Palette.background)
    addSubview(backdrop)
    mark.view.backgroundColor = .clear
    mark.view.isHidden = true
    addSubview(mark.view)
  }

  required init?(coder: NSCoder) { nil }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    setNeedsLayout()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    backdrop.frame = bounds
    guard !flying else { return }
    let safe = window.map { convert($0.bounds.inset(by: $0.safeAreaInsets), from: $0) }
      ?? bounds.inset(by: safeAreaInsets)
    mark.view.bounds = CGRect(origin: .zero, size: LaunchMark.size)
    mark.view.center = CGPoint(x: safe.midX, y: safe.midY)
  }

  /// Flies the wordmark's centre to `landing` (window coordinates) at `scale`, as the background
  /// fades. A later call with another place re-aims the wordmark from where it is, to land at the
  /// same moment.
  func fly(to landing: CGPoint, scale: CGFloat) {
    let target = convert(landing, from: nil)
    guard target != aim else { return }
    aim = target
    if !flying {
      layoutIfNeeded()
      flying = true
      mark.view.isHidden = false
      arrival = CACurrentMediaTime() + Tokens.Motion.launchFlySeconds
      let move = placement(at: target, scale: scale)
      UIView.animate(withDuration: Tokens.Motion.launchFlySeconds, delay: .zero,
        options: [.curveEaseInOut], animations: {
          self.mark.view.transform = move
          self.backdrop.alpha = .zero
        })
      return
    }
    let move = placement(at: target, scale: scale)
    let left = arrival - CACurrentMediaTime()
    guard left > .zero else {
      mark.view.transform = move
      return
    }
    UIView.animate(withDuration: left, delay: .zero,
      options: [.beginFromCurrentState, .curveEaseOut], animations: {
        self.mark.view.transform = move
      })
  }

  /// The wordmark's transform that puts its centre on `target` at `scale`.
  private func placement(at target: CGPoint, scale: CGFloat) -> CGAffineTransform {
    let start = mark.view.center
    return CGAffineTransform(translationX: target.x - start.x, y: target.y - start.y)
      .scaledBy(x: scale, y: scale)
  }
}

/// The whole wordmark at its launch size, as the reveal leaves it.
struct LaunchMark: View {
  /// The whole wordmark's box at its launch size.
  static var size: CGSize {
    CGSize(width: Wordmark.width(height: Tokens.Size.wordmarkLaunch), height: Tokens.Size.wordmarkLaunch)
  }

  var body: some View {
    Wordmark(height: Tokens.Size.wordmarkLaunch)
      .frame(width: Self.size.width, height: Self.size.height)
  }
}

#Preview {
  Color.clear.overlay { LaunchHandoff {} landed: {} finished: {} }
    .environment(Container.shared.appModel())
}

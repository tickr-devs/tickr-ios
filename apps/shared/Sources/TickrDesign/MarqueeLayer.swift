import QuartzCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// A picture of a marquee's row, drawn twice side by side and scrolled left in a loop by Core
/// Animation. The render server moves it: the app's main thread and SwiftUI do no work per frame,
/// where a SwiftUI-driven offset (or a TimelineView) recomputed the strip, and with it the screen
/// around it, on every display frame (Instruments, 2026-11-15).
///
/// The picture comes in tiles laid left to right (`MarqueeTiles`): one picture of a long row is
/// wider than a renderer can draw, and comes out blank.
struct MarqueeLayer {
  /// The row as images laid side by side, at `scale` pixels per point.
  let tiles: [CGImage]
  let scale: CGFloat
  /// Points per second.
  let speed: Double
  /// Whether the row stands still where it is (held under a finger or the pointer).
  let paused: Bool
  /// Where a tap reads the row's place now.
  let reading: MarqueeReading

  /// Size of the row in points.
  var size: CGSize {
    CGSize(
      width: tiles.reduce(0) { $0 + CGFloat($1.width) } / scale,
      height: CGFloat(tiles.map(\.height).max() ?? 0) / scale)
  }
}

/// Where a scrolling marquee's row stands, for a tap on it (`Marquee`): the view that scrolls it,
/// whose layer knows the shift Core Animation draws now.
@MainActor
final class MarqueeReading {
  weak var view: MarqueeLayerView?

  /// The place in the row under `x`, a point across the strip from its leading edge: the row is
  /// drawn twice side by side, shifted left, so the place wraps around the row's `width`.
  func rowX(at x: CGFloat, width: CGFloat) -> CGFloat {
    MarqueeReading.rowX(at: x, shift: view?.shift ?? 0, width: width)
  }

  nonisolated static func rowX(at x: CGFloat, shift: CGFloat, width: CGFloat) -> CGFloat {
    guard width > 0 else { return x }
    let place = (x - shift).truncatingRemainder(dividingBy: width)
    return place < 0 ? place + width : place
  }
}

/// What a marquee's layer does on a new `show`: stand still (`hold`, also when already held), run
/// on from where it stood when let go (`resume`), start the loop again from where the row is
/// drawn (`restart`: a new width or speed, or no loop yet), or nothing.
enum MarqueeStep: Equatable {
  case hold, resume, restart, keep

  /// `held`: the layer's clock stands still; `changed`: the row's width or speed is new since the
  /// last `show` (or there was none); `running`: the loop's animation is on the layer.
  init(paused: Bool, held: Bool, changed: Bool, running: Bool) {
    if paused {
      self = .hold
    } else if held {
      self = .resume
    } else if changed || !running {
      self = .restart
    } else {
      self = .keep
    }
  }

  /// The loop's time offset, in seconds, that starts it with the row drawn at `shift` (points, zero
  /// or less), within a loop of `width` at `speed` points per second.
  static func timeOffset(shift: CGFloat, width: CGFloat, speed: Double) -> Double {
    guard speed > 0 else { return 0 }
    return Double(min(-shift, width)) / speed
  }
}

/// The view that holds the two copies of the row and their animation.
final class MarqueeLayerView: PlatformView {
  /// Key of the scroll animation on the strip layer.
  static let animationKey = "marquee"
  /// Key path the animation drives: the strip's horizontal shift.
  static let keyPath = "transform.translation.x"

  private let strip = CALayer()
  private let first = CALayer()
  private let second = CALayer()
  private var shown: MarqueeLayer?

  override init(frame: CGRect) {
    super.init(frame: frame)
    #if canImport(AppKit) && !canImport(UIKit)
    wantsLayer = true
    #endif
    for copy in [first, second] {
      strip.addSublayer(copy)
    }
    hostLayer.addSublayer(strip)
    hostLayer.masksToBounds = true
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  private var hostLayer: CALayer {
    #if canImport(UIKit)
    layer
    #else
    layer ?? CALayer()
    #endif
  }

  /// Shows `marquee`: a new picture of the same width swaps in place; a new width keeps the scroll
  /// where it is (no jump back to the start) and loops over the new width.
  func show(_ marquee: MarqueeLayer) {
    let size = marquee.size
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    for (index, copy) in [first, second].enumerated() {
      copy.frame = CGRect(x: size.width * CGFloat(index), y: 0, width: size.width, height: size.height)
      copy.sublayers = Self.tileLayers(marquee)
    }
    strip.frame = CGRect(x: 0, y: 0, width: size.width + size.width, height: size.height)
    CATransaction.commit()
    let changed = shown.map { $0.size.width != size.width || $0.speed != marquee.speed } ?? true
    shown = marquee
    switch MarqueeStep(paused: marquee.paused, held: strip.speed == 0, changed: changed,
      running: strip.animation(forKey: Self.animationKey) != nil) {
    case .hold:
      hold()
    case .resume:
      // Let go: on from where it stood (read before the clock runs again, or it jumps ahead).
      let current = shift
      strip.speed = 1
      strip.timeOffset = 0
      scroll(width: size.width, speed: marquee.speed, from: current)
    case .restart:
      scroll(width: size.width, speed: marquee.speed, from: shift)
    case .keep:
      break
    }
  }

  /// Where the row is drawn now: its shift to the left, in points (zero or less).
  var shift: CGFloat {
    (strip.presentation()?.value(forKeyPath: Self.keyPath) as? CGFloat) ?? 0
  }

  /// Stops the row's clock where it is: the scroll stands still on screen until `show` lets go.
  private func hold() {
    guard strip.speed != 0 else { return }
    let now = strip.convertTime(CACurrentMediaTime(), from: nil)
    strip.speed = 0
    strip.timeOffset = now
  }

  /// One layer per tile, each at its place in the row.
  private static func tileLayers(_ marquee: MarqueeLayer) -> [CALayer] {
    var x: CGFloat = 0
    return marquee.tiles.map { image in
      let tile = CALayer()
      tile.contents = image
      tile.contentsScale = marquee.scale
      tile.contentsGravity = .resize
      let width = CGFloat(image.width) / marquee.scale
      tile.frame = CGRect(x: x, y: 0, width: width, height: CGFloat(image.height) / marquee.scale)
      x += width
      return tile
    }
  }

  private func scroll(width: CGFloat, speed: Double, from current: CGFloat) {
    strip.removeAnimation(forKey: Self.animationKey)
    guard width > 0, speed > 0 else { return }
    let animation = CABasicAnimation(keyPath: Self.keyPath)
    animation.fromValue = 0
    animation.toValue = -width
    animation.duration = Double(width) / speed
    // decorative: the ticker scrolls as an ornament; its items change only on real events.
    animation.repeatCount = .infinity
    // Kept while the app is in the background or the view leaves its window, so it resumes.
    animation.isRemovedOnCompletion = false
    // Carry on from where the old loop was, within the new width.
    animation.timeOffset = MarqueeStep.timeOffset(shift: current, width: width, speed: speed)
    // decorative: the ticker scrolls as an ornament; its items change only on real events.
    strip.add(animation, forKey: Self.animationKey)
  }
}

#if canImport(UIKit)
typealias PlatformView = UIView

extension MarqueeLayer: UIViewRepresentable {
  func makeUIView(context: Context) -> MarqueeLayerView { MarqueeLayerView(frame: .zero) }
  func updateUIView(_ view: MarqueeLayerView, context: Context) {
    reading.view = view
    view.show(self)
  }
  func sizeThatFits(_ proposal: ProposedViewSize, uiView: MarqueeLayerView, context: Context) -> CGSize? {
    CGSize(width: proposal.width ?? size.width, height: size.height)
  }
}
#elseif canImport(AppKit)
typealias PlatformView = NSView

extension MarqueeLayer: NSViewRepresentable {
  func makeNSView(context: Context) -> MarqueeLayerView { MarqueeLayerView(frame: .zero) }
  func updateNSView(_ view: MarqueeLayerView, context: Context) {
    reading.view = view
    view.show(self)
  }
  func sizeThatFits(_ proposal: ProposedViewSize, nsView: MarqueeLayerView, context: Context) -> CGSize? {
    CGSize(width: proposal.width ?? size.width, height: size.height)
  }
}
#endif

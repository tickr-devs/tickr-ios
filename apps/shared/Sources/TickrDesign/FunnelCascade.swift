import QuartzCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

/// Which stages of a funnel line answer a status update, and when: each stage whose value changed
/// sends one wave from its ring and one dot along the rail to the next ring. A stage whose
/// neighbour before it also changed starts when that neighbour's dot arrives, so a run of changed
/// stages plays as one cascade that stops at its last stage. A stage that was not reported before
/// or is not reported now does not answer: only a real change between two reads moves.
public struct FunnelCascade: Hashable, Sendable {
  /// The step (in hops, `Tokens.Motion.funnelHopSeconds`) each answering stage starts at, by its
  /// index on the line.
  public let steps: [Int: Int]

  public init(old: [String?], new: [String?]) {
    var steps: [Int: Int] = [:]
    for index in new.indices where old.indices.contains(index) {
      guard let before = old[index], let now = new[index], before != now else { continue }
      steps[index] = steps[index - 1].map { $0 + 1 } ?? 0
    }
    self.steps = steps
  }

  public var isEmpty: Bool { steps.isEmpty }
}

/// Where a funnel line's rings' centres are along its width, at its vertical middle.
public enum FunnelLine: Sendable {
  /// The first ring at the leading edge, the last at the trailing edge, the others evenly between
  /// (the iOS line of rings).
  case rings
  /// Each ring in the middle of an equal share of the width (the Mac's stage columns).
  case cells
}

/// A line of `colors.count` rings `ringSide` points wide, placed as `line` says, that plays
/// `cascade` each time `event` changes (`FunnelCascade`): a wave (the ring's outline grown and
/// faded) per answering stage and a dot in the next stage's colour hopping to the next ring. With
/// Reduce Motion no dot runs and the wave is a short flash of the ring. Lay it over the rings; it
/// draws nothing else. An ornament: no data, no touch.
public struct FunnelCascadeLine: View {
  let colors: [Color]
  let ringSide: CGFloat
  let line: FunnelLine
  let cascade: FunnelCascade
  let event: Int
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  public init(colors: [Color], ringSide: CGFloat, line: FunnelLine, cascade: FunnelCascade, event: Int) {
    self.colors = colors
    self.ringSide = ringSide
    self.line = line
    self.cascade = cascade
    self.event = event
  }

  public var body: some View {
    FunnelCascadePlayer(colors: colors, ringSide: ringSide, line: line, cascade: cascade, event: event,
      reduceMotion: reduceMotion)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
  }
}

/// Plays a `FunnelCascadeLine`'s cascades. Core Animation plays them in the render server, so
/// SwiftUI lays nothing out while they play; nothing moves without a new `event`.
struct FunnelCascadePlayer {
  let colors: [Color]
  let ringSide: CGFloat
  let line: FunnelLine
  let cascade: FunnelCascade
  /// Changes once per cascade to play; the first value plays none.
  let event: Int
  let reduceMotion: Bool
}

/// Holds the cascade's layers.
final class FunnelCascadeView: PlatformView {
  /// Key of a wave, a flash or a hop on its layer, and the key paths they drive.
  static let playKey = "play"
  static let scalePath = "transform.scale"
  static let opacityPath = "opacity"
  static let alongPath = "position.x"

  private var event: Int?

  /// Layers of the waves and hops played so far (until the next cascade drops the finished ones).
  var playedLayers: Int { host?.sublayers?.count ?? 0 }

  override init(frame: CGRect) {
    super.init(frame: frame)
    #if canImport(UIKit)
    isUserInteractionEnabled = false
    #else
    // A layer-hosting view: set our own layer before asking for one, as AppKit documents for
    // views that add sublayers.
    layer = CALayer()
    wantsLayer = true
    #endif
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { nil }

  #if canImport(UIKit)
  override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }
  private var host: CALayer? { layer }
  #else
  override func hitTest(_ point: NSPoint) -> NSView? { nil }
  private var host: CALayer? { layer }
  #endif

  /// Plays `player`'s cascade when its event is new.
  func show(_ player: FunnelCascadePlayer, environment: EnvironmentValues) {
    defer { event = player.event }
    guard let event, event != player.event, !bounds.isEmpty, !player.cascade.isEmpty else { return }
    // The layers an earlier cascade played are done (hidden, their animation removed): drop them.
    for done in host?.sublayers ?? [] where done.animation(forKey: Self.playKey) == nil {
      done.removeFromSuperlayer()
    }
    let colors = player.colors.map { $0.resolve(in: environment).cgColor }
    let now = CACurrentMediaTime()
    let centre = { (index: Int) in Self.centre(index, of: colors.count, line: player.line, ring: player.ringSide,
      in: self.bounds) }
    for (index, step) in player.cascade.steps where colors.indices.contains(index) {
      let start = now + Double(step) * Tokens.Motion.funnelHopSeconds
      wave(at: centre(index), ring: player.ringSide, color: colors[index], start: start, flash: player.reduceMotion)
      if !player.reduceMotion, colors.indices.contains(index + 1) {
        hop(from: centre(index), to: centre(index + 1), color: colors[index + 1], start: start)
      }
    }
  }

  /// The centre of ring `index` of `count` in `bounds`, the rings placed as `line` says.
  static func centre(_ index: Int, of count: Int, line: FunnelLine, ring: CGFloat, in bounds: CGRect)
    -> CGPoint {
    switch line {
    case .rings:
      let run = bounds.width - ring
      let share = count > 1 ? CGFloat(index) / CGFloat(count - 1) : 0
      return CGPoint(x: bounds.minX + ring / 2 + run * share, y: bounds.midY)
    case .cells:
      let cell = bounds.width / CGFloat(max(count, 1))
      return CGPoint(x: bounds.minX + cell * CGFloat(index) + cell / 2, y: bounds.midY)
    }
  }

  /// One wave from the ring at `centre`: its outline grown and faded out, or with `flash` the
  /// ring's disc shown briefly in place.
  private func wave(at centre: CGPoint, ring: CGFloat, color: CGColor, start: CFTimeInterval, flash: Bool) {
    let shape = CAShapeLayer()
    let box = CGRect(x: 0, y: 0, width: ring, height: ring)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    shape.bounds = box
    shape.position = centre
    shape.path = CGPath(ellipseIn: box, transform: nil)
    shape.fillColor = flash ? color : nil
    shape.strokeColor = flash ? nil : color
    shape.lineWidth = Tokens.Stroke.bold
    shape.opacity = 0
    host?.addSublayer(shape)
    CATransaction.commit()
    let fade = CAKeyframeAnimation(keyPath: Self.opacityPath)
    let group = CAAnimationGroup()
    if flash {
      fade.values = [0, Tokens.Opacity.medium, 0]
      group.animations = [fade]
      group.duration = Tokens.Motion.funnelFlashSeconds
    } else {
      fade.values = [Tokens.Opacity.medium, 0]
      let grow = CABasicAnimation(keyPath: Self.scalePath)
      grow.fromValue = 1
      grow.toValue = Tokens.Motion.funnelWaveScale
      group.animations = [grow, fade]
      group.duration = Tokens.Motion.funnelWaveSeconds
      group.timingFunction = CAMediaTimingFunction(name: .easeOut)
    }
    play(group, on: shape, start: start)
  }

  /// One dot in `color` from `from` to `to`, fading in as it leaves and out as it arrives.
  private func hop(from: CGPoint, to: CGPoint, color: CGColor, start: CFTimeInterval) {
    let side = Tokens.Size.funnelTraveller
    let dot = CALayer()
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    dot.bounds = CGRect(x: 0, y: 0, width: side, height: side)
    dot.position = from
    dot.cornerRadius = side / 2
    dot.backgroundColor = color
    dot.shadowColor = color
    dot.shadowOffset = .zero
    dot.shadowRadius = side / 2
    dot.shadowOpacity = 1
    dot.opacity = 0
    host?.addSublayer(dot)
    CATransaction.commit()
    let along = CABasicAnimation(keyPath: Self.alongPath)
    along.fromValue = from.x
    along.toValue = to.x
    let fade = CAKeyframeAnimation(keyPath: Self.opacityPath)
    let edge = Tokens.Motion.funnelTravelFade
    fade.values = [0, 1, 1, 0]
    fade.keyTimes = [0, edge, 1 - edge, 1].map { NSNumber(value: $0) }
    let group = CAAnimationGroup()
    group.animations = [along, fade]
    group.duration = Tokens.Motion.funnelHopSeconds
    group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
    play(group, on: dot, start: start)
  }

  /// Plays `group` on `layer` from `start`, hidden until then and after it (the next cascade
  /// removes the layer). Before `start` the layer shows its own values (opacity 0), so a wave
  /// that waits for its turn is not drawn over its ring; a backwards fill would show the
  /// animation's first frame (the outline at full size) for the whole wait.
  private func play(_ group: CAAnimationGroup, on layer: CALayer, start: CFTimeInterval) {
    group.beginTime = layer.convertTime(start, from: nil)
    group.fillMode = .removed
    group.isRemovedOnCompletion = true
    layer.add(group, forKey: Self.playKey)
  }
}

#if canImport(UIKit)
extension FunnelCascadePlayer: UIViewRepresentable {
  func makeUIView(context: Context) -> FunnelCascadeView { FunnelCascadeView(frame: .zero) }
  func updateUIView(_ view: FunnelCascadeView, context: Context) {
    view.show(self, environment: context.environment)
  }
}
#elseif canImport(AppKit)
extension FunnelCascadePlayer: NSViewRepresentable {
  func makeNSView(context: Context) -> FunnelCascadeView { FunnelCascadeView(frame: .zero) }
  func updateNSView(_ view: FunnelCascadeView, context: Context) {
    view.show(self, environment: context.environment)
  }
}
#endif

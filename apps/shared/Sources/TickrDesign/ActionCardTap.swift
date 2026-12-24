import SwiftUI

/// A tap card. A tap meant for another card (`HoldGuard`) sends nothing and shakes the card, as a
/// refused hold does.
struct ActionCardTap: View {
  @Environment(\.isEnabled) private var enabled
  @State private var place = HoldPlace()
  /// Whether the press under way was not meant for this card.
  /// Cleared just after the press ends, once its action ran: a quick
  /// tap acts before it is reported as down, and what is noted then must not refuse the next.
  @State private var stray = false
  /// The refusal's amber fill: how much of it is left, and whether it is draining.
  @State private var progress: CGFloat = 0
  @State private var refused = false
  @State private var refusals = 0
  let content: ActionCardContent
  let phase: ActionCard.Phase
  /// What VoiceOver reads after the title.
  let spoken: Text
  /// See `ActionCard`.
  let afterHold: ActionCard.AfterHold
  /// Says why a tap did not count.
  let miss: (MissedPress) -> Void
  let action: () -> Void

  var body: some View {
    Button(action: tapped) { content.title(in: phase) }
      .accessibilityLabel(content.title(in: phase))
      .accessibilityValue(spoken)
      .buttonStyle(ActionCardTapStyle(content: content, phase: phase, progress: progress, refused: refused) { down in
        if down { stray = !allows() } else { Task { stray = false } }
        place.touched(down: down)
      })
      .modifier(RefusedShake(refusals: refusals))
      .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place.moved(to: $0) }
      .onAppear { place.appeared() }
      .onDisappear { place.vanished() }
      .watchesFingers(for: place)
      .onChange(of: enabled && phase == .ready) { place.settle() }
      #if os(iOS)
      .sensoryFeedback(.warning, trigger: refusals)
      #endif
  }

  private func allows() -> Bool { place.allows(afterHold) }

  private func tapped() {
    let strayed = stray
    stray = false
    // A quick tap can act before the style reports it as pressed, so the place is asked here too.
    guard !Self.act(phase, stray: strayed, allowed: allows, action) else { return }
    miss(MissedPress(place, held: false, afterHold: afterHold))
    place.touched(down: false)
    refusals += 1
    refused = true
    RefusedShake.drain($progress, $refused)
  }

  /// A tap that ended on a ready card: runs `action` unless the press began astray or its place
  /// does not take it now. Returns false when it refused; a card that is not ready does neither.
  static func act(_ phase: ActionCard.Phase, stray: Bool, allowed: () -> Bool, _ action: () -> Void) -> Bool {
    guard phase == .ready else { return true }
    guard !stray, allowed() else { return false }
    ActionCard.act(phase, action)
    return true
  }
}

/// The tap card's face, pressed while the finger or the pointer is down.
private struct ActionCardTapStyle: ButtonStyle {
  let content: ActionCardContent
  let phase: ActionCard.Phase
  let progress: CGFloat
  let refused: Bool
  let pressed: (Bool) -> Void

  func makeBody(configuration: Configuration) -> some View {
    ActionCardFace(content: content, phase: phase, pressed: configuration.isPressed && phase == .ready,
      progress: progress, refused: refused)
      .onChange(of: configuration.isPressed) { _, down in pressed(down) }
  }
}

/// A refused press shakes the card, once (none with Reduce Motion).
struct RefusedShake: ViewModifier {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let refusals: Int

  func body(content: Content) -> some View {
    // The animator's closure is Sendable: it takes the setting's value, not the view's property.
    let still = reduceMotion
    content.keyframeAnimator(initialValue: CGFloat.zero, trigger: refusals) { view, x in
      view.offset(x: still ? 0 : x)
    } keyframes: { _ in
      let step = Tokens.Hold.refuseSeconds / Double(Tokens.Hold.refuseShake.count)
      let shake = Tokens.Hold.refuseShake
      KeyframeTrack {
        LinearKeyframe(shake[0], duration: step)
        LinearKeyframe(shake[1], duration: step)
        LinearKeyframe(shake[2], duration: step)
        LinearKeyframe(shake[3], duration: step)
        LinearKeyframe(shake[4], duration: step)
      }
    }
  }

  /// The refused card's amber fill: full at once, then empty by the end of the shake.
  @MainActor
  static func drain(_ progress: Binding<CGFloat>, _ refused: Binding<Bool>) {
    var still = Transaction()
    still.disablesAnimations = true
    withTransaction(still) { progress.wrappedValue = 1 }
    withAnimation(.easeOut(duration: Tokens.Hold.refuseSeconds)) {
      progress.wrappedValue = 0
    } completion: {
      refused.wrappedValue = false
    }
  }
}

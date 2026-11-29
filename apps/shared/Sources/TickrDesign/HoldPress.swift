import SwiftUI

// The button library's press and hold, the one count behind every held control: the action
// cards (Start, Stop, Close, Close all, Live on), the tour's ✕ (pointer on ✕, Esc on the bar) and
// the emergency stop on the Mac.

/// One hold's count: `progress` runs from 0 to 1 over `seconds` while the press lasts, and
/// `action` runs once at its end. Let go before the end, `progress` drains in
/// `Tokens.Hold.rollbackSeconds` and nothing runs. Nothing counts while `enabled` is false.
/// `fills` false (Reduce Motion) keeps `progress` at 0 while the hold still counts; `drains`
/// false empties it at once on letting go instead.
/// `began` runs as a press starts (a haptic). `holding` is what tells a press let go from one
/// finished: `progress` is already 1 while its animation runs.
struct HoldCount {
  let seconds: Double
  var enabled = true
  var fills = true
  var drains = true
  @Binding var progress: CGFloat
  @Binding var holding: Bool
  var began: () -> Void = {}
  let action: () -> Void

  /// A press began: the count runs to the end over `seconds`.
  func start() {
    guard enabled, !holding else { return }
    holding = true
    began()
    guard fills else { return }
    withAnimation(.linear(duration: seconds)) { progress = 1 }
  }

  /// Let go before the end: the count drains and nothing runs.
  func release() {
    guard holding else { return }
    holding = false
    guard drains else { return empty() }
    withAnimation(.easeOut(duration: Tokens.Hold.rollbackSeconds)) { progress = 0 }
  }

  /// Held to the end: the action runs once.
  func finish() {
    guard enabled, holding else { return }
    holding = false
    empty()
    action()
  }

  /// `progress` back to 0 with no animation.
  private func empty() {
    var still = Transaction()
    still.disablesAnimations = true
    withTransaction(still) { progress = 0 }
  }
}

extension View {
  /// A finger or the pointer held on this view runs `count`; moved further than `slop` it lets go.
  func holdPress(_ count: HoldCount, slop: CGFloat = Tokens.Hold.slop) -> some View {
    onLongPressGesture(minimumDuration: count.seconds, maximumDistance: slop) {
      count.finish()
    } onPressingChanged: { pressing in
      pressing ? count.start() : count.release()
    }
  }

  /// One of `keys` held down while this view has focus runs `count`; a key's repeats never
  /// restart it.
  func holdKeys(_ keys: Set<KeyEquivalent>, _ count: HoldCount) -> some View {
    modifier(HoldKeys(keys: keys, count: count))
  }
}

/// `holdKeys`: the key's hold counts down while the key is down. At its end it bumps `due`, and
/// `onChange` finishes with the count as the view stands then (its `enabled` and action now, not
/// as they were at key-down).
private struct HoldKeys: ViewModifier {
  let keys: Set<KeyEquivalent>
  let count: HoldCount
  @State private var keyHold: Task<Void, Never>?
  /// Key holds that ran to their end.
  @State private var due = 0

  func body(content: Content) -> some View {
    content
      .onKeyPress(keys: keys, phases: [.down, .up]) { press in
        switch press.phase {
        case .down:
          guard keyHold == nil else { return .handled }
          count.start()
          let seconds = count.seconds
          keyHold = Task {
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            keyHold = nil
            due += 1
          }
        case .up:
          keyHold?.cancel()
          keyHold = nil
          count.release()
        default:
          break
        }
        return .handled
      }
      .onChange(of: due) { count.finish() }
      .onDisappear { keyHold?.cancel() }
  }
}

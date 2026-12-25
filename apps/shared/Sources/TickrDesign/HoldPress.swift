import SwiftUI

// The button library's press and hold, the one count behind every held control: the action
// cards (Start, Stop, Close, Close all, Live on) and the tour's ✕ (pointer on ✕, Esc on the bar).

/// One hold's count: `progress` runs from 0 to 1 over `seconds` while the press lasts, and
/// `action` runs once at its end. Let go before the end, `progress` drains in
/// `Tokens.Hold.rollbackSeconds` and nothing runs. Nothing counts while `enabled` is false.
/// `began` runs as a press starts (a haptic). `holding` is what tells a press let go from one
/// finished: `progress` is already 1 while its animation runs.
struct HoldCount {
  let seconds: Double
  var enabled = true
  @Binding var progress: CGFloat
  @Binding var holding: Bool
  /// The press going on is one that `accepts` refused.
  var refused: Binding<Bool> = .constant(false)
  /// Whether a press that begins now counts; one that does not runs nothing.
  var accepts: () -> Bool = { true }
  /// A finger landed (true) or left, whatever it does.
  var touched: (Bool) -> Void = { _ in }
  /// The press that begins now is a key's: it has no place on the screen.
  var keyed: () -> Void = {}
  /// A key went down on the control or left it, whatever it does.
  var keyTouched: () -> Void = {}
  /// A press that did not count was held to the end all the same: with true, because `accepts` refused
  /// it; with false, because it began while the control was off or was let go in the middle.
  var ignored: (Bool) -> Void = { _ in }
  var began: () -> Void = {}
  let action: () -> Void

  /// A press began: the count runs to the end over `seconds`.
  func start() {
    refused.wrappedValue = false
    guard enabled, !holding else { return }
    guard accepts() else {
      refused.wrappedValue = true
      return
    }
    holding = true
    began()
    withAnimation(.linear(duration: seconds)) { progress = 1 }
  }

  /// A press went down on the control or left it. A press is judged (`accepts`) by what was before it,
  /// so its own touch is told after that.
  func press(_ down: Bool, byKey: Bool = false) {
    if down {
      if byKey { keyed() }
      start()
    } else {
      release()
    }
    if byKey { keyTouched() } else { touched(down) }
  }

  /// Let go before the end: the count drains and nothing runs.
  func release() {
    guard holding else { return }
    holding = false
    withAnimation(.easeOut(duration: Tokens.Hold.rollbackSeconds)) { progress = 0 }
  }

  /// The control went on or off: one that is off lets go of the hold going on, as another finger's
  /// command can switch it off, and a fill that runs on would look like a press that counts.
  func switched() {
    if !enabled { release() }
  }

  /// Held to the end: the action runs once.
  func finish() {
    guard enabled else { return }
    guard holding else { return ignored(refused.wrappedValue) }
    holding = false
    var still = Transaction()
    still.disablesAnimations = true
    withTransaction(still) { progress = 0 }
    action()
  }
}

extension View {
  /// A finger or the pointer held on this view runs `count`; moved further than `slop` it lets go.
  func holdPress(_ count: HoldCount, slop: CGFloat = Tokens.Hold.slop) -> some View {
    onLongPressGesture(minimumDuration: count.seconds, maximumDistance: slop) {
      count.finish()
    } onPressingChanged: { pressing in
      count.press(pressing)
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
          count.press(true, byKey: true)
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
          count.press(false, byKey: true)
        default:
          break
        }
        return .handled
      }
      .onChange(of: due) { count.finish() }
      .onDisappear { keyHold?.cancel() }
  }
}

import SwiftUI
import TickrKit

/// A press a card did not count, because it may have been meant for another one (`HoldPlace.allows`):
/// the card shakes, and the line under it says why for `Tokens.Hold.missedSeconds`.
struct MissedPress: Equatable {
  /// Each press is another one: the same reason again starts its time anew.
  let id = UUID()
  let reason: PressMiss

  /// Why the press that ended at `now` on the card in `place` did not count: a long press on an answer
  /// that takes a short tap only had to be shorter; any other came too soon after the buttons moved.
  @MainActor
  init(_ place: HoldPlace, held: Bool, afterHold: ActionCard.AfterHold = .waits, at now: Date = .now) {
    reason = afterHold == .takesShortTap && place.isLongPress(at: now) ? .long : held ? .movedHold : .movedTap
  }
}

extension EnvironmentValues {
  /// Set by `SharedLineCards`: the group's one line says why a press inside it did not count.
  @Entry var sharedMiss: Binding<MissedPress?>?
}

/// The line under a command button (or a group of them): what it does, and for a moment why the press
/// just before did not count. It keeps the room of its tallest words, so nothing below it moves under
/// the finger.
struct CommandLine: View {
  let text: Text
  /// The line once the command is done, when it differs.
  var done: Text?
  /// The reasons a press here can be missed for.
  let misses: [PressMiss]
  @Binding var missed: MissedPress?

  var body: some View {
    ZStack(alignment: .top) {
      text.commandLine().hidden()
      done?.commandLine().hidden()
      ForEach(misses, id: \.self) { Text(ButtonText.missed($0)).commandLine().hidden() }
      if let missed {
        Text(ButtonText.missed(missed.reason)).commandLine(Palette.warningText)
      } else {
        text.commandLine()
      }
    }
    .animation(Tokens.Motion.quick, value: missed)
    .task(id: missed) {
      guard let missed else { return }
      AccessibilityNotification.Announcement(String(localized: ButtonText.missed(missed.reason))).post()
      try? await Task.sleep(for: .seconds(Tokens.Hold.missedSeconds))
      if !Task.isCancelled { self.missed = nil }
    }
  }
}

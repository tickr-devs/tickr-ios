import SwiftUI
import TickrKit

/// How an action card's button looks in each state.
struct ActionCardFace: View {
  @Environment(\.isEnabled) private var enabled
  @Environment(\.commandNote) private var note
  @Environment(\.commandNoteKept) private var kept
  @Environment(\.commandRest) private var rest
  @Environment(\.commandAsking) private var asking
  let content: ActionCardContent
  let phase: ActionCard.Phase
  let pressed: Bool
  let progress: CGFloat
  /// A refused hold drains in warning amber.
  var refused = false

  var body: some View {
    // As tall as its tallest state from the start: a card that grew or shrank once pressed would
    // bring the card below it, ready to be held, under the finger.
    ZStack(alignment: .leading) {
      if small {
        // As wide held and done as at rest: it neither grows under the finger nor takes the header's
        // title's room.
        ForEach([false, true], id: \.self) { held in
          words(.ready, holding: held, line: content.line(in: .ready, holding: held)).hidden()
        }
        words(.done, line: nil).hidden()
      } else {
        ForEach(ActionCard.Phase.allCases, id: \.self) { other in
          words(other, line: content.line(in: other, holding: false)).hidden()
        }
      }
      if let kept, !small { words(.ready, line: .refused(Text(verbatim: kept))).hidden() }
      words(phase, holding: pressed, line: line)
    }
    .font(small ? Tokens.Typography.buttonCompact : Tokens.Buttons.title)
    .modifier(ButtonFace(look: .glass(content.tone), pressed: pressed, enabled: enabled, answers: phase == .ready,
      small: small, fills: !small, progress: progress, refused: refused))
  }

  /// A small button in a header.
  private var small: Bool { content.compact != nil }

  private func words(_ phase: ActionCard.Phase, holding: Bool = false, line: ButtonLine?) -> some View {
    ButtonWords(look: .glass(content.tone), tone: tone, small: small, enabled: enabled,
      waiting: phase == .loading && !asking, held: progress > 0, line: line) {
      Image(systemName: symbol)
    } title: {
      content.shownTitle(in: phase, holding: holding).contentTransition(.opacity)
    }
  }

  /// Why the last press was not carried out, until the next one.
  private var refusal: String? { phase == .ready && !pressed ? note : nil }

  private var line: ButtonLine? {
    // A small button has no room for a cause: the screen shows it under the header.
    if small { return enabled ? content.line(in: phase, holding: pressed) : nil }
    if let refusal { return .refused(Text(verbatim: refusal)) }
    if phase == .ready, !enabled, let rest { return .plain(Text(rest.text)) }
    return content.line(in: phase, holding: pressed)
  }

  private var tone: Tone { phase == .done ? .profit : refusal != nil ? .warning : content.tone }

  /// The command's symbol; a lock while the device asks the owner; a checkmark when done; an
  /// exclamation mark after a refusal.
  private var symbol: String {
    switch phase {
    case .loading: Symbols.ownerAsked
    case .done: Symbols.done
    case .ready: refusal != nil ? Symbols.refused : content.symbol
    }
  }
}

// MARK: - what a command's place tells its button

extension EnvironmentValues {
  /// Set by `SharedLineCards`, whose cards leave their line to the group's one line, and by a screen
  /// that already says what the command does above it (a trading rule's sheet).
  @Entry var commandLineShared = false
  /// Set by `FollowedCard`: why the last press was not carried out, and the words of the one before,
  /// whose room the button keeps until the new press ended (`CommandDesk.keptNote`).
  @Entry var commandNote: String?
  @Entry var commandNoteKept: String?
  /// Set by `FollowedCard` while the device asks the owner: nothing is sent yet.
  @Entry var commandAsking = false
  /// Why the command is off (`commandOff`).
  @Entry var commandRest: CommandRest?
}

public extension View {
  /// The screen writes the command's line itself, beside the button instead of under it.
  func commandLineBeside() -> some View { environment(\.commandLineShared, true) }

  /// Switches the command off while `off`, its button saying why (nil: the screen says it already).
  func commandOff(_ off: Bool, _ reason: CommandRest?) -> some View {
    disabled(off).environment(\.commandRest, off ? reason : nil)
  }
}

extension Text {
  /// The line under a command button: what it does.
  func commandLine(_ color: Color = Palette.textSecondary) -> some View {
    font(Tokens.Buttons.line)
      .foregroundStyle(color)
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
      .contentTransition(.opacity)
      .frame(idealWidth: Tokens.Buttons.lineIdeal, maxWidth: .infinity)
  }
}

/// Commands that share one line under them, for a pair with the same consequence (Pause entries and
/// Stop the bot both leave the positions' stops at the broker). What each waits for, and why its last
/// press was not carried out, stand in its own button.
public struct SharedLineCards<Cards: View>: View {
  @State private var missed: MissedPress?
  let line: LocalizedStringResource
  let cards: Cards

  public init(_ line: LocalizedStringResource, @ViewBuilder cards: () -> Cards) {
    self.line = line
    self.cards = cards()
  }

  public var body: some View {
    VStack(spacing: Tokens.Buttons.lineGap) {
      cards.environment(\.commandLineShared, true).environment(\.sharedMiss, $missed)
      CommandLine(text: Text(line), misses: [.movedTap, .movedHold], missed: $missed)
    }
  }
}

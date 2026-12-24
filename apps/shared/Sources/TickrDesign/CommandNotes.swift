import SwiftUI
import TickrKit

/// Why a command was not carried out, under the cards.
struct CommandNote: View {
  let text: String

  init(_ text: String) { self.text = text }

  var body: some View {
    Text(verbatim: text)
      .font(Tokens.Typography.footnote)
      .foregroundStyle(Palette.warningText)
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// Why the last press of a command was not carried out, on its own: for a place whose buttons do not
/// say it themselves (the Bot card of the Mac's Settings). It draws nothing while there is nothing to
/// say, and keeps the room of a note until the next press ended.
public struct FollowedNote: View {
  @State private var desk = Container.shared.commandDesk()
  let press: CommandPress

  public init(_ press: CommandPress) { self.press = press }

  public var body: some View {
    FollowedCard(press) {
      VStack(alignment: .leading, spacing: 0) {
        if let note = desk.note(press) {
          CommandNote(note).transition(.opacity)
        } else if let kept = desk.keptNote(press) {
          CommandNote(kept).hidden()
        }
      }
    }
  }
}

/// Why the bot's commands whose cards a place does not show now were not carried out
/// (`CommandDesk.notes(besides:)`); nothing while there is nothing to say. It stands under the
/// cards of every place that chooses which of them to show.
public struct LeftNotes: View {
  @State private var desk = Container.shared.commandDesk()
  let shown: [CommandPress]

  /// `shown`: the presses of the cards the place shows now.
  public init(besides shown: [CommandPress]) { self.shown = shown }

  public var body: some View {
    ForEach(desk.notes(besides: shown), id: \.self) { CommandNote($0) }
  }
}

import SwiftUI
import TickrKit

/// A command's action card with, under it, why its last press was not carried out.
public struct FollowedCard<Card: View>: View {
  @State private var desk = Container.shared.commandDesk()
  let press: CommandPress
  let card: Card

  public init(_ press: CommandPress, @ViewBuilder card: () -> Card) {
    self.press = press
    self.card = card()
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      card
      if let note = desk.note(press) {
        CommandNote(note).transition(.opacity)
      } else if let kept = desk.keptNote(press) {
        CommandNote(kept).hidden()
      }
    }
    .animation(Tokens.Motion.standard, value: desk.note(press))
    .onChange(of: desk.note(press)) { _, note in
      if let note { AccessibilityNotification.Announcement(note).post() }
    }
    .onAppear { desk.appeared(press) }
    .onDisappear { desk.disappeared(press) }
    // One view can turn to another press (Pause to Resume) without leaving the screen.
    .onChange(of: press) { old, new in
      desk.disappeared(old)
      desk.appeared(new)
    }
  }
}

/// Why a command was not carried out, under the cards.
private struct CommandNote: View {
  let text: String

  init(_ text: String) { self.text = text }

  var body: some View {
    Text(verbatim: text)
      .font(Tokens.Typography.footnote)
      .foregroundStyle(Palette.lossText)
      .fixedSize(horizontal: false, vertical: true)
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

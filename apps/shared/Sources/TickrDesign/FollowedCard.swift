import SwiftUI
import TickrKit

/// A command's action card with, under it, why its last press was not carried out. The desk takes
/// it as shown only while a person can see it: scrolled out of the page's view, it says nothing,
/// and a notice has to tell the outcome (`CommandDesk.tells`).
public struct FollowedCard<Card: View>: View {
  @State private var desk = Container.shared.commandDesk()
  /// The card is on a screen that shows, and its middle in that page's view.
  @State private var appeared = false
  @State private var inView = false
  /// The press the desk counts this card for now.
  @State private var counted: CommandPress?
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
    .onGeometryChange(for: Bool.self) { Self.isInView($0) } action: { seen in
      inView = seen
      count()
    }
    .onAppear {
      appeared = true
      count()
    }
    .onDisappear {
      appeared = false
      count()
    }
    // One view can turn to another press (Pause to Resume) without leaving the screen.
    .onChange(of: press) { count() }
  }

  /// Whether the card's middle is inside the visible part of the page that scrolls it; always
  /// where nothing scrolls.
  private nonisolated static func isInView(_ card: GeometryProxy) -> Bool {
    let middle = CGPoint(x: card.size.width / 2, y: card.size.height / 2)
    return card.bounds(of: .scrollView)?.contains(middle) ?? true
  }

  /// Tells the desk which press this card shows now, if any.
  private func count() {
    let shown = appeared && inView ? press : nil
    guard shown != counted else { return }
    if let counted { desk.disappeared(counted) }
    if let shown { desk.appeared(shown) }
    counted = shown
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

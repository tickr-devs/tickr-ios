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
  @State private var count = CardCount()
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
    .onGeometryChange(for: Bool.self) { $0.size.middleShows(in: $0.bounds(of: .scrollView)) } action: { seen in
      inView = seen
      tell()
    }
    .onAppear {
      appeared = true
      tell()
    }
    .onDisappear {
      appeared = false
      tell()
    }
    // One view can turn to another press (Pause to Resume) without leaving the screen.
    .onChange(of: press) { tell() }
  }

  /// Tells the desk which press this card shows now, if any.
  private func tell() { count.show(appeared && inView ? press : nil, on: desk) }
}

/// The press the desk counts one card for: at most one at a time, and none once the card shows none.
@MainActor
struct CardCount {
  private var counted: CommandPress?

  mutating func show(_ press: CommandPress?, on desk: CommandDesk) {
    guard press != counted else { return }
    if let counted { desk.disappeared(counted) }
    if let press { desk.appeared(press) }
    counted = press
  }
}

extension CGSize {
  /// Whether the middle of a view of this size is inside `visible`, the part of its page that the
  /// scroll view shows, in the view's own coordinates; always where nothing scrolls (nil).
  func middleShows(in visible: CGRect?) -> Bool {
    visible?.contains(CGPoint(x: width / 2, y: height / 2)) ?? true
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

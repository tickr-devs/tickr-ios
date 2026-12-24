import SwiftUI
import TickrKit

/// A command's button, told how its press stands: that the device asks the owner, or why the last
/// one was not carried out, which its second line then says. The desk takes it as shown only while
/// a person can see it: scrolled out of the page's view, it says nothing, and a notice has to tell
/// the outcome (`CommandDesk.tells`).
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
    card
      .environment(\.commandNote, desk.note(press))
      .environment(\.commandNoteKept, desk.keptNote(press))
      .environment(\.commandAsking, desk.asking == press)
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

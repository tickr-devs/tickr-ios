import SwiftUI
import TickrKit

extension CommandDesk {
  /// Whether Close all stands in the positions' header. With one position open it would sell
  /// what the position's own close card sells, so it does not, except where that card cannot sell it:
  /// the broker holds none of it (`soldElsewhere`, the hand-sale answer stands there instead) or its
  /// close is stuck.
  /// A Close all already pressed keeps its place until its result was shown, and it stays while
  /// another position's close card still shows done, so nothing moves under a finger.
  public func closeAllStands(sending: OperatorCommand?, _ response: StatusResponseV1?, soldElsewhere: Bool) -> Bool {
    guard let positions = response?.status?.positions, positions.count == 1, let only = positions.first else { return true }
    let all = CommandPress.command(.emergency)
    let card = close(of: only.symbol, sending: sending, response)
    return soldElsewhere || card.rests || card.phase == .done || note(all) != nil
      || phase(all, sending: sending == .emergency) != .ready
  }
}

/// Why the last press of a small button in a header was not carried out, under that header; nothing
/// while there is nothing to say.
public struct CommandNoteLine: View {
  @State private var desk = Container.shared.commandDesk()
  let press: CommandPress

  public init(_ press: CommandPress) { self.press = press }

  public var body: some View {
    if let note = desk.note(press) {
      CommandNote(note).transition(.opacity)
    }
  }
}

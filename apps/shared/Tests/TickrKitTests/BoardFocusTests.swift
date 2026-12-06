import Foundation
import Testing
@testable import TickrKit

@Suite struct BoardFocusTests {
  static let start = Date(timeIntervalSince1970: 1_780_000_000)

  static func event(_ id: String, _ seconds: TimeInterval, _ text: String, _ tone: Board.Event.Tone) -> Board.Event {
    Board.Event(id: id, time: start.addingTimeInterval(seconds), tag: "", text: text, tone: tone)
  }

  static let lines = [
    event("journal-9", 30, "EFGH 50 @ 2.10", .teal),
    event("journal-8", 2, "ABCD 100 @ 4.11", .teal),
    event("journal-7", 1, "ABCD 100 @ 4.12 · stop 3.95", .teal),
    event("journal-6", 0, "Started · price-action v1", .blue),
  ]

  /// A line with the event's own id is the one.
  @Test func sameIDWins() {
    let event = Self.event("journal-9", 0, "ABCD", .blue)
    #expect(Board.focus(of: event, in: Self.lines) == "journal-9")
  }

  /// The status's fill finds the journal's fill of the same symbol, the closest in time.
  @Test func closestLineOfTheSameSymbol() {
    let entry = Self.event("trade-0-enter", 3, "ABCD 100 @ 4.11", .teal)
    #expect(Board.focus(of: entry, in: Self.lines) == "journal-8")
  }

  /// A command finds the line that opens with its title.
  @Test func commandFindsItsTitle() {
    let command = Self.event("command-1", 1, "Started", .blue)
    #expect(Board.focus(of: command, in: Self.lines) == "journal-6")
  }

  /// The journal read lags the status: a line of the same tone about another symbol is close in
  /// time, and is still not the event's line.
  @Test func anotherSymbolOfTheSameToneIsNoFocus() {
    let entry = Self.event("trade-2-enter", 31, "WXYZ 10 @ 1.00", .teal)
    #expect(Board.focus(of: entry, in: Self.lines) == nil)
  }

  /// Nothing within the window: no line is picked, never a guess.
  @Test func nothingCloseIsNoFocus() {
    let late = Self.event("trade-1-exit", Board.focusWindow + 40, "ABCD 100 @ 4.30", .teal)
    #expect(Board.focus(of: late, in: Self.lines) == nil)
    let other = Self.event("fence-x", 0, "WXYZ halted", .amber)
    #expect(Board.focus(of: other, in: Self.lines) == nil)
  }

  @Test func refusalsAreTold() {
    #expect(Board.isRefusal(Self.event("refusal-ABCD", 0, "ABCD", .amber)))
    #expect(!Board.isRefusal(Self.event("trade-0-enter", 0, "ABCD", .teal)))
  }
}

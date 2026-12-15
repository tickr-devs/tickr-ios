import Foundation
import Testing
@testable import TickrKit

/// Which content a swiped-away Live Activity starts again with (`ContentState.restorable`).
@Suite struct LiveActivityRestoreTests {
  typealias State = TickrActivityAttributes.ContentState

  /// Unix seconds of the newer content's status.
  static let statusAt = 1_763_305_260
  /// Seconds the older content's status is behind the newer one's.
  static let behind = 60

  static func content(cents: Int, statusAt: Int?) -> State {
    State(
      state: .open, dayPnlCents: cents, positions: [], stopsConfirmedAt: nil, reasonCode: nil,
      alarmSymbol: nil, statusAt: statusAt
    )
  }

  let older = Self.content(cents: 1, statusAt: Self.statusAt - Self.behind)
  let newer = Self.content(cents: 2, statusAt: Self.statusAt)
  let soon = Date(timeIntervalSince1970: TimeInterval(Self.statusAt + 1))

  @Test func aSwipedCardsContentCountsAndTheNewestWins() {
    #expect(State.restorable(listed: [(false, newer)], stored: older, at: soon) == newer)
    #expect(State.restorable(listed: [(false, older)], stored: newer, at: soon) == newer)
  }

  @Test func anEndedActivitysContentNeverCounts() {
    #expect(State.restorable(listed: [(true, newer)], stored: older, at: soon) == older)
    #expect(State.restorable(listed: [(true, newer)], stored: nil, at: soon) == nil)
  }

  @Test func nothingStartsPastTheCardsAgeOrWithoutAStatusTime() {
    let late = Date(timeIntervalSince1970: TimeInterval(Self.statusAt) + State.maxAge)
    #expect(State.restorable(listed: [(false, newer)], stored: nil, at: late) == nil)
    let timeless = Self.content(cents: 3, statusAt: nil)
    #expect(State.restorable(listed: [(false, timeless)], stored: nil, at: soon) == nil)
  }

  /// Content last pushed at `pushedAt` (unix seconds).
  static func pushed(cents: Int, at pushedAt: Int?) -> State {
    State(
      state: .open, dayPnlCents: cents, positions: [], stopsConfirmedAt: nil, reasonCode: nil,
      alarmSymbol: nil, statusAt: statusAt, pushedAt: pushedAt
    )
  }

  @Test func ofTwoLiveCardsTheNewestPushStays() {
    let frozen = Self.pushed(cents: 1, at: Self.statusAt - Self.behind)
    let fresh = Self.pushed(cents: 2, at: Self.statusAt)
    #expect(State.keeper(of: [(false, frozen), (false, fresh)]) == 1)
    #expect(State.keeper(of: [(false, fresh), (false, frozen)]) == 0)
  }

  @Test func anEndedCardNeverStaysEvenWithANewerPush() {
    let ended = Self.pushed(cents: 1, at: Self.statusAt)
    let live = Self.pushed(cents: 2, at: Self.statusAt - Self.behind)
    #expect(State.keeper(of: [(true, ended), (false, live)]) == 1)
    #expect(State.keeper(of: [(true, ended)]) == nil)
    #expect(State.keeper(of: []) == nil)
  }

  @Test func withoutAPushTimeTheStatusTimeCountsAndATieKeepsTheLastListed() {
    #expect(State.keeper(of: [(false, older), (false, newer)]) == 1)
    #expect(State.keeper(of: [(false, newer), (false, newer)]) == 1)
  }
}

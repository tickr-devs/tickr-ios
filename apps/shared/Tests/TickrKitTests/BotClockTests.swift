import Foundation
import Testing
@testable import TickrKit

struct BotClockTests {
  static let start = Date(timeIntervalSince1970: 1_800_000_000)

  @Test func aStampHeldUpOnItsWayNeverTurnsTheClockBack() {
    var clock = BotClock()
    #expect(clock.follow(servedAt: Self.start.addingTimeInterval(30), now: Self.start))
    #expect(clock.offset == 30)
    // Served 15 s before it was read: an older stamp, not an earlier bot clock.
    #expect(!clock.follow(servedAt: Self.start.addingTimeInterval(20), now: Self.start.addingTimeInterval(5)))
    #expect(clock.offset == 30)
  }

  @Test func aSmallChangeIsNotTakenAndALargerOneIs() {
    var clock = BotClock()
    #expect(!clock.follow(servedAt: Self.start.addingTimeInterval(1), now: Self.start))
    #expect(clock.offset == 0)
    #expect(clock.follow(servedAt: Self.start.addingTimeInterval(14), now: Self.start.addingTimeInterval(10)))
    #expect(clock.offset == 4)
  }

  @Test func aDeviceClockSetForwardIsTakenOnceTheOldStampsAreOutOfTheWindow() {
    var clock = BotClock()
    clock.follow(servedAt: Self.start.addingTimeInterval(30), now: Self.start)
    // The device's clock jumped 30 s ahead: the bot's stamps now match it.
    let later = Self.start.addingTimeInterval(BotClock.windowSeconds / 2)
    #expect(!clock.follow(servedAt: later, now: later))
    let past = Self.start.addingTimeInterval(BotClock.windowSeconds + 1)
    #expect(clock.follow(servedAt: past, now: past))
    #expect(clock.offset == 0)
  }

  @Test func aNewConnectionForgetsTheLastOnesStamps() {
    var clock = BotClock()
    clock.follow(servedAt: Self.start.addingTimeInterval(30), now: Self.start, source: 1)
    // A demo day plays an earlier day on a clock of its own.
    let demo = Self.start.addingTimeInterval(-BotClock.windowSeconds * BotClock.windowSeconds)
    #expect(clock.follow(servedAt: demo, now: Self.start, source: 2))
    #expect(clock.offset == demo.timeIntervalSince(Self.start))
  }
}

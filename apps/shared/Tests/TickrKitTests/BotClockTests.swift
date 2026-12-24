import Foundation
import Testing
@testable import TickrKit

struct BotClockTests {
  static let start = Date(timeIntervalSince1970: 1_800_000_000)

  @Test func aStampHeldUpOnItsWayNeverTurnsTheClockBack() {
    var clock = BotClock()
    let changed1 = clock.follow(servedAt: Self.start.addingTimeInterval(30), now: Self.start)
    #expect(changed1)
    #expect(clock.offset == 30)
    // Served 15 s before it was read: an older stamp, not an earlier bot clock.
    let changed2 = clock.follow(servedAt: Self.start.addingTimeInterval(20), now: Self.start.addingTimeInterval(5))
    #expect(!changed2)
    #expect(clock.offset == 30)
  }

  @Test func aSmallChangeIsNotTakenAndALargerOneIs() {
    var clock = BotClock()
    let changed3 = clock.follow(servedAt: Self.start.addingTimeInterval(1), now: Self.start)
    #expect(!changed3)
    #expect(clock.offset == 0)
    let changed4 = clock.follow(servedAt: Self.start.addingTimeInterval(14), now: Self.start.addingTimeInterval(10))
    #expect(changed4)
    #expect(clock.offset == 4)
  }

  @Test func aDeviceClockSetForwardIsTakenOnceTheOldStampsAreOutOfTheWindow() {
    var clock = BotClock()
    clock.follow(servedAt: Self.start.addingTimeInterval(30), now: Self.start)
    // The device's clock jumped 30 s ahead: the bot's stamps now match it.
    let later = Self.start.addingTimeInterval(BotClock.windowSeconds / 2)
    let changed5 = clock.follow(servedAt: later, now: later)
    #expect(!changed5)
    let past = Self.start.addingTimeInterval(BotClock.windowSeconds + 1)
    let changed6 = clock.follow(servedAt: past, now: past)
    #expect(changed6)
    #expect(clock.offset == 0)
  }

  @Test func aNewConnectionForgetsTheLastOnesStamps() {
    var clock = BotClock()
    clock.follow(servedAt: Self.start.addingTimeInterval(30), now: Self.start, source: 1)
    // A demo day plays an earlier day on a clock of its own.
    let demo = Self.start.addingTimeInterval(-BotClock.windowSeconds * BotClock.windowSeconds)
    let changed7 = clock.follow(servedAt: demo, now: Self.start, source: 2)
    #expect(changed7)
    #expect(clock.offset == demo.timeIntervalSince(Self.start))
  }

  @Test func aStandingClockStandsWithItsStamps() {
    var clock = BotClock()
    clock.follow(servedAt: Self.start, now: Self.start, standing: true)
    // The tour's held moment, served again half a window later: the bot's clock has not moved.
    let later = Self.start.addingTimeInterval(BotClock.windowSeconds / 2)
    clock.follow(servedAt: Self.start, now: later, standing: true)
    #expect(later.addingTimeInterval(clock.offset) == Self.start)
  }
}

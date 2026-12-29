import Foundation
import Testing
import TickrDesign

@testable import TickrScreens

/// The Risk card's room is an alarm only against a limit that was read.
@Suite("Room left against the limit") struct RoomLevelTests {
  @Test("no alarm while the limit is not read or its read failed")
  func unmeasuredWithoutALimit() {
    #expect(RoomLevel(room: 5000, limit: nil, current: true) == .unmeasured)
    #expect(RoomLevel(room: 0, limit: nil, current: true) == .unmeasured)
    #expect(RoomLevel.share(room: 5000, limit: nil) == nil)
  }

  @Test("with the limit: calm, low, then alarm")
  func measured() {
    #expect(RoomLevel(room: 5000, limit: 5000, current: true) == .calm)
    #expect(RoomLevel(room: 2000, limit: 5000, current: true) == .low)
    #expect(RoomLevel(room: 500, limit: 5000, current: true) == .alarm)
    #expect(RoomLevel(room: 0, limit: 5000, current: true) == .alarm)
  }

  @Test("an old room and no room never alarm, whatever the limit")
  func oldAndUnknown() {
    #expect(RoomLevel(room: 0, limit: 5000, current: false) == .old)
    #expect(RoomLevel(room: 0, limit: nil, current: false) == .old)
    #expect(RoomLevel(room: nil, limit: 5000, current: true) == .unknown)
  }

  @Test("the gauge has a needle only for a known share, a room used up included")
  func needle() {
    #expect(LossGauge.pointer(RoomLevel.share(room: 5000, limit: nil)) == 0)
    #expect(LossGauge.pointer(RoomLevel.share(room: nil, limit: 5000)) == 0)
    #expect(LossGauge.pointer(RoomLevel.share(room: 0, limit: 5000)) == 1)
  }
}

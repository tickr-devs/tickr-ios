import Foundation
import Testing
@testable import TickrKit

@Suite struct DeviceCardTests {
  private func cards() throws -> [DeviceCard] {
    try Wire.decoder().decode(DevicesV1.self, from: fixture("devices-v1.json")).devices.map(DeviceCard.init)
  }

  @Test func eachSignInIsNamedByWhatItSaidOfItself() throws {
    #expect(try cards().map(\.family) == [.iPhone, .mac, .web, .unknown])
    #expect(try cards()[2].name == "Safari")
    #expect(try cards().map(\.app) == ["1.0 (42)", "1.0 (42)", nil, nil])
  }

  @Test func anIPadIsToldFromAnIPhoneByItsSystemOrItsModel() {
    #expect(DeviceCard.family(model: nil, system: "iPadOS 26.1") == .iPad)
    #expect(DeviceCard.family(model: "iPad16,3", system: nil) == .iPad)
    #expect(DeviceCard.family(model: "iPhone17,1", system: "iOS 26.1") == .iPhone)
    #expect(DeviceCard.family(model: "Pixel", system: "Android") == .unknown)
  }

  @Test("A day or older is a day and a time, never a count of hours")
  func lastActive() throws {
    let card = try cards()[0]
    let last = try #require(card.lastActiveAt)
    let fourMinutes: TimeInterval = 240
    let day: TimeInterval = 86_400
    #expect(card.active(now: last + fourMinutes) == DeviceText.active(String(localized: SystemText.ago(.minutes(4)))))
    #expect(card.active(now: last + day) == DeviceText.active(DeviceCard.moment(last)))
    #expect(try cards()[3].active(now: last) == nil)
  }
}

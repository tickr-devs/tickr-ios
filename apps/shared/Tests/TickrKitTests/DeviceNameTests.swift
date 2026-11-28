import Testing
@testable import TickrKit

/// The name the bot lists a device under (SignIn.swift).
@Suite struct DeviceNameTests {
  @Test func theDeviceNameKeepsWhatTheBotTakes() {
    #expect(DeviceName.of("Dana\u{2019}s iPhone") == "Danas iPhone")
    #expect(DeviceName.of(" -MacBook Pro (2) ") == "MacBook Pro 2")
    #expect(DeviceName.of("\u{1F4F1}") == "device")
  }
}

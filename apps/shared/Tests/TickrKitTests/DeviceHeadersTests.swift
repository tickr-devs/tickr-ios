import Foundation
import Testing
@testable import TickrKit

/// The model and OS a device names at sign-in and refresh, in the bot's formats or not at all.
struct DeviceHeadersTests {
  static let version = OperatingSystemVersion(majorVersion: 26, minorVersion: 1, patchVersion: 0)

  @Test func valuesInTheBotsFormatAreKept() {
    let device = DeviceHeaders(model: "iPhone17,1", os: "iOS 26.1")
    #expect(device.model == "iPhone17,1" && device.os == "iOS 26.1")
    let mac = DeviceHeaders(model: "Mac16,10", os: "macOS 26.0.1")
    #expect(mac.model == "Mac16,10" && mac.os == "macOS 26.0.1")
    #expect(DeviceHeaders(model: "iPad16,3", os: "iPadOS 26").os == "iPadOS 26")
  }

  @Test func valuesOutsideItAreLeftOff() {
    // A Simulator's hw.machine is the CPU.
    #expect(DeviceHeaders(model: "arm64", os: "iOS 26").model == nil)
    #expect(DeviceHeaders(model: "iPhone17,1\nX", os: nil).model == nil)
    #expect(DeviceHeaders(model: String(repeating: "A", count: 30) + "1,1", os: nil).model == nil)
    #expect(DeviceHeaders(model: nil, os: "Android 15").os == nil)
    #expect(DeviceHeaders(model: nil, os: "iOS 26.1.2.3").os == nil)
  }

  @Test func osIsNamedByPlatformAndModel() {
    #expect(DeviceHeaders.osText(platform: .ios, model: "iPhone17,1", version: Self.version) == "iOS 26.1")
    #expect(DeviceHeaders.osText(platform: .ios, model: "iPad16,3", version: Self.version) == "iPadOS 26.1")
    #expect(DeviceHeaders.osText(platform: .ios, model: nil, version: Self.version) == "iOS 26.1")
    let patched = OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 1)
    #expect(DeviceHeaders.osText(platform: .macos, model: "Mac16,10", version: patched) == "macOS 26.0.1")
    #expect(DeviceHeaders.make(platform: nil, version: Self.version) == DeviceHeaders(model: nil, os: nil))
  }

  @Test func onlyTheNamedValuesAreSet() {
    var request = URLRequest(url: URL(fileURLWithPath: "/"))
    DeviceHeaders(model: "arm64", os: "iOS 26.1").name(&request)
    #expect(request.value(forHTTPHeaderField: "Tickr-Device-Model") == nil)
    #expect(request.value(forHTTPHeaderField: "Tickr-Device-OS") == "iOS 26.1")
  }
}

/// Which requests name the device. In the APIClient suite, which runs one test at a time, because
/// it answers through `StubProtocol`.
extension APIClientTests {
  @Test func onlySignInAndRefreshNameTheDevice() async throws {
    StubProtocol.answer = (200, Data(sessionJSON("a1", "r1").utf8))
    _ = try? await client.status()
    let sent = try #require(StubProtocol.seen.last)
    #expect(sent.value(forHTTPHeaderField: "Tickr-Device-Model") == nil)
    #expect(sent.value(forHTTPHeaderField: "Tickr-Device-OS") == nil)
    let refresh = try client.refreshRequest(refreshToken: "r1")
    #expect(refresh.value(forHTTPHeaderField: "Tickr-Device-OS") == DeviceHeaders.current.os)
  }
}

import StoreKit
import Testing
@testable import TickrScreens

@Suite("Where this build was installed from, for Check for Updates")
struct UpdateChannelTests {
  @Test("A build the App Store did not sign is installed directly, whatever StoreKit says")
  func direct() async {
    #expect(await UpdateChannel.read(storeSigned: false) { .production } == .direct)
    #expect(await UpdateChannel.read(storeSigned: false) { nil } == .direct)
  }

  @Test("A store-signed build takes its store from the verified transaction")
  func store() async {
    #expect(await UpdateChannel.read(storeSigned: true) { .production } == .appStore)
    #expect(await UpdateChannel.read(storeSigned: true) { .sandbox } == .testFlight)
  }

  @Test("A store-signed build whose transaction can't be read or verified stays unknown, never direct")
  func unreadable() async {
    #expect(await UpdateChannel.read(storeSigned: true) { nil } == .unknown)
    #expect(await UpdateChannel.read(storeSigned: true) { .xcode } == .unknown)
  }
}

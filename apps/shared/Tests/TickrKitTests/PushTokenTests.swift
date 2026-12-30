import FactoryTesting
import Foundation
import Testing
@testable import TickrKit

/// POST and DELETE /push-token, and the registrar that sends this device's tokens. In the
/// APIClient suite, which runs one test at a time, because both answer through `StubProtocol`.
extension APIClientTests {
  static let identity = PushIdentity(environment: .development, bundleId: "bot.tickr.ios", platform: .ios)
  static let registered = Data("""
    {"registered": true, "kind": "alert", "environment": "development", "bundle_id": "bot.tickr.ios",
     "platform": "ios", "registered_at": "2026-11-16T15:00:00.123Z", "api_version": 1}
    """.utf8)
  static let removed = Data("""
    {"registered": false, "kind": "activity_update", "environment": null, "bundle_id": null,
     "platform": null, "registered_at": null, "api_version": 1}
    """.utf8)

  /// The defaults suite the registrars here keep their sent push-to-start token in.
  static let suite = "PushTokenTests"

  /// The suite, emptied, so no test sees what another one sent. A test that sends a push-to-start
  /// token removes it again when it ends (`clearDefaults`).
  static func defaults() -> UserDefaults {
    clearDefaults()
    return UserDefaults(suiteName: suite)!
  }

  static func clearDefaults() {
    UserDefaults().removePersistentDomain(forName: suite)
  }

  /// A registrar on `defaults`, else on the emptied suite.
  @MainActor static func registrar(_ identity: PushIdentity?, defaults: UserDefaults? = nil) -> PushRegistrar {
    PushRegistrar(identity: identity, defaults: defaults ?? Self.defaults())
  }

  @Test func tokenIsLowercaseHexWithTwoDigitsPerByte() {
    #expect(PushRegistration.hex(Data([0x00, 0x0A, 0xFF, 0x7B])) == "000aff7b")
    #expect(PushRegistration.hex(Data()) == "")
  }

  @Test func registerPostsTheExactBody() async throws {
    StubProtocol.answer = (200, Self.registered)
    let registration = PushRegistration(token: "00ff", kind: .activityStart, identity: Self.identity)
    let answer = try await client.registerPushToken(registration)
    #expect(answer.registered && answer.kind == .alert && answer.platform == .ios)
    let sent = try #require(StubProtocol.seen.first)
    #expect(sent.httpMethod == "POST")
    #expect(sent.url?.absoluteString == "http://127.0.0.1:8766/push-token")
    let body = try JSONSerialization.jsonObject(with: StubProtocol.seenBodies[0]) as? [String: String]
    #expect(body == ["token": "00ff", "environment": "development", "bundle_id": "bot.tickr.ios",
      "platform": "ios", "kind": "activity_start"])
  }

  @Test func removeDeletesOneKind() async throws {
    StubProtocol.answer = (200, Self.removed)
    let answer = try await client.removePushToken(kind: .activityUpdate)
    #expect(!answer.registered && answer.environment == nil && answer.registeredAt == nil)
    let sent = try #require(StubProtocol.seen.first)
    #expect(sent.httpMethod == "DELETE")
    #expect(sent.url?.absoluteString == "http://127.0.0.1:8766/push-token?kind=activity_update")
  }

  @Test func refusedTokenIsATypedRefusal() async throws {
    StubProtocol.answer = (400, Data(#"{"error":"bad_request","cause":"token is not hex","api_version":1}"#.utf8))
    let registration = PushRegistration(token: "zz", kind: .alert, identity: Self.identity)
    await #expect(throws: APIError.refused(status: 400, error: "bad_request", cause: "token is not hex")) {
      try await client.registerPushToken(registration)
    }
  }

  @Test func testRunnerHasNoIdentity() {
    // The test runner is no app: it never registers.
    #expect(PushIdentity.of(.main, platform: .ios) == nil)
    #expect(PushIdentity.of(.main, platform: nil) == nil)
  }

  /// A signed profile as Xcode embeds it: binary signature around a plain XML plist.
  static func profile(_ entitlements: String) -> Data {
    let plist = """
      <?xml version="1.0" encoding="UTF-8"?>
      <plist version="1.0"><dict><key>Name</key><string>Tickr</string>
      <key>Entitlements</key><dict>\(entitlements)</dict></dict></plist>
      """
    return Data([0x30, 0x82, 0x00, 0x30]) + Data(plist.utf8) + Data([0xa0, 0x82, 0x00])
  }

  @Test func environmentComesFromTheSigningProfile() {
    let ios = Self.profile("<key>aps-environment</key><string>development</string>")
    let mac = Self.profile("<key>com.apple.developer.aps-environment</key><string>production</string>")
    #expect(ApsEnvironment.of(profile: ios) == .development)
    #expect(ApsEnvironment.of(profile: mac) == .production)
    // A profile without push, an unknown value or no plist at all: no environment, never a guess.
    #expect(ApsEnvironment.of(profile: Self.profile("")) == nil)
    #expect(ApsEnvironment.of(profile: Self.profile("<key>aps-environment</key><string>x</string>")) == nil)
    #expect(ApsEnvironment.of(profile: Data([0x30, 0x82])) == nil)
  }

  @Test func appWithoutAProfile() {
    // TestFlight and the App Store strip the iPhone app's profile: production.
    #expect(ApsEnvironment.of(profile: nil, platform: .ios, simulator: false) == .production)
    #expect(ApsEnvironment.of(profile: nil, platform: .ios, simulator: true) == .development)
    // A Mac app without a profile is not signed for push.
    #expect(ApsEnvironment.of(profile: nil, platform: .macos, simulator: false) == nil)
    // A profile wins: a Release build installed from Xcode is development.
    let dev = Self.profile("<key>aps-environment</key><string>development</string>")
    #expect(ApsEnvironment.of(profile: dev, platform: .ios, simulator: false) == .development)
  }

  @MainActor @Test func registrarSendsEachTokenOnceAfterTheBotAnswered() async throws {
    Container.shared.urlSession.register { StubProtocol.session() }
    StubProtocol.answer = (200, Self.registered)
    let registrar = Self.registrar(Self.identity)
    defer { Self.clearDefaults() }
    let mac = APIClient.Endpoint(baseURL: try #require(URL(string: "https://mac.ts.net")), token: "t")
    // A token before the bot answered waits for it.
    #expect(registrar.received(Data([0xAB]), kind: .alert) == nil)
    await registrar.reached(mac)?.value
    #expect(StubProtocol.seen.count == 1)
    #expect(StubProtocol.seen[0].value(forHTTPHeaderField: "Authorization") == "Bearer t")
    // The same token at the same address goes once, even after a failure.
    #expect(registrar.reached(mac) == nil)
    #expect(registrar.received(Data([0xAB]), kind: .alert) == nil)
    // A new token, another kind or another address goes again.
    await registrar.received(Data([0xCD]), kind: .alert)?.value
    await registrar.received(Data([0x01]), kind: .activityStart)?.value
    let other = APIClient.Endpoint(baseURL: try #require(URL(string: "https://other.ts.net")), token: "u")
    await registrar.reached(other)?.value
    let bodies = try StubProtocol.seenBodies.map {
      try #require(JSONSerialization.jsonObject(with: $0) as? [String: String])
    }
    #expect(bodies.map { $0["token"] } == ["ab", "cd", "01", "cd", "01"])
    #expect(bodies.map { $0["kind"] } == ["alert", "alert", "activity_start", "alert", "activity_start"])
  }

  @MainActor @Test func aForgottenKindGoesAgainWithTheSameToken() async throws {
    Container.shared.urlSession.register { StubProtocol.session() }
    StubProtocol.answer = (200, Self.registered)
    let registrar = Self.registrar(Self.identity)
    defer { Self.clearDefaults() }
    let bot = APIClient.Endpoint(baseURL: try #require(URL(string: "https://mac.ts.net")), token: "t")
    registrar.received(Data([0x01]), kind: .activityStart)
    registrar.received(Data([0xAB]), kind: .alert)
    await registrar.reached(bot)?.value
    #expect(registrar.received(Data([0x01]), kind: .activityStart) == nil)  // sent once
    registrar.forget(.activityStart)
    await registrar.received(Data([0x01]), kind: .activityStart)?.value
    let kinds = try StubProtocol.seenBodies.map {
      try #require(JSONSerialization.jsonObject(with: $0) as? [String: String])["kind"]
    }
    #expect(kinds == ["alert", "activity_start", "activity_start"])  // the alert token stays sent
  }

  @MainActor @Test func aLaterRunSendsAPushToStartTokenTheBotTookOnlyAfterForget() async throws {
    // The bot reads a later registration of a known push-to-start token as a swiped activity:
    // a new run (iOS launches the app in the background when the bot starts one) sends the same
    // token to the same address again only after `forget`. The alert token goes once per run.
    Container.shared.urlSession.register { StubProtocol.session() }
    StubProtocol.answer = (200, Self.registered)
    let defaults = Self.defaults()
    defer { Self.clearDefaults() }
    let bot = APIClient.Endpoint(baseURL: try #require(URL(string: "https://mac.ts.net")), token: "t")
    let first = Self.registrar(Self.identity, defaults: defaults)
    first.received(Data([0x01]), kind: .activityStart)
    await first.reached(bot)?.value
    // A later run with the same tokens sends only the alert token.
    let later = Self.registrar(Self.identity, defaults: defaults)
    #expect(later.received(Data([0x01]), kind: .activityStart) == nil)
    #expect(later.received(Data([0xAB]), kind: .alert) == nil)
    await later.reached(bot)?.value
    #expect(StubProtocol.seenBodies.count == 2)
    #expect(later.reached(bot) == nil)
    // A new token goes.
    let third = Self.registrar(Self.identity, defaults: defaults)
    third.received(Data([0x02]), kind: .activityStart)
    await third.reached(bot)?.value
    #expect(StubProtocol.seenBodies.count == 3)
    // After `forget`, the same token goes again.
    let swiped = Self.registrar(Self.identity, defaults: defaults)
    swiped.received(Data([0x02]), kind: .activityStart)
    #expect(swiped.reached(bot) == nil)
    swiped.forget(.activityStart)
    await swiped.received(Data([0x02]), kind: .activityStart)?.value
    #expect(StubProtocol.seenBodies.count == 4)
    // A new sign-in sends it again too: the bot dropped the device's tokens with the old one.
    let again = Self.registrar(Self.identity, defaults: defaults)
    again.received(Data([0x02]), kind: .activityStart)
    #expect(again.reached(bot) == nil)
    again.signedIn()
    await again.reached(bot)?.value
    let bodies = try StubProtocol.seenBodies.map {
      try #require(JSONSerialization.jsonObject(with: $0) as? [String: String])
    }
    #expect(bodies.map { $0["token"] } == ["01", "ab", "02", "02", "02"])
    #expect(bodies.map { $0["kind"] } == ["activity_start", "alert", "activity_start", "activity_start", "activity_start"])
  }

  @MainActor @Test func aNewSignInRegistersEveryTokenAgain() async throws {
    // The bot drops a device's push tokens when its sign-in ends: the next sign-in sends them again.
    Container.shared.urlSession.register { StubProtocol.session() }
    StubProtocol.answer = (200, Self.registered)
    let registrar = Self.registrar(Self.identity)
    let bot = APIClient.Endpoint(baseURL: try #require(URL(string: "https://api.tickr.bot")), token: "t")
    registrar.received(Data([0xAB]), kind: .alert)
    await registrar.reached(bot)?.value
    #expect(registrar.reached(bot) == nil)
    // Signed out and in again in the same run: nothing goes until the bot answers the new sign-in.
    registrar.signedIn()
    #expect(registrar.received(Data([0xAB]), kind: .alert) == nil)
    await registrar.reached(bot)?.value
    #expect(registrar.reached(bot) == nil)
    let bodies = try StubProtocol.seenBodies.map {
      try #require(JSONSerialization.jsonObject(with: $0) as? [String: String])
    }
    #expect(bodies.map { $0["token"] } == ["ab", "ab"])
  }

  @MainActor @Test func aKeptSignInSendsTokensFromLaunchWithoutAStatusRead() async throws {
    let bot = APIClient.Endpoint(baseURL: BotAddress.url, signedIn: true)
    // A background launch for a push-started Live Activity reads no status: the new activity's
    // update token still goes to the bot's address with the kept sign-in, and only once.
    Container.shared.urlSession.register { StubProtocol.session() }
    StubProtocol.answer = (200, Self.registered)
    let kept = BotSession(keychain: Keychain(items: MemoryKeychain()), transport: StubProtocol.session(),
      keys: MemoryKeys(), now: { .now })
    await kept.signedIn(try signedInAnswer("a1", "r1"))
    Container.shared.botSession.register { kept }
    let registrar = Self.registrar(Self.identity)
    await registrar.launched(bot)?.value
    await registrar.received(Data([0x0D]), kind: .activityUpdate)?.value
    #expect(StubProtocol.seen.count == 1)
    #expect(StubProtocol.seen[0].url?.host() == BotAddress.url.host())
    #expect(StubProtocol.seen[0].value(forHTTPHeaderField: "Authorization") == "Bearer a1")
    let body = try #require(JSONSerialization.jsonObject(with: StubProtocol.seenBodies[0]) as? [String: String])
    #expect(body["kind"] == "activity_update" && body["token"] == "0d")
    // The status read that follows once the app is opened sends nothing again.
    #expect(registrar.reached(bot) == nil)
    #expect(registrar.launched(bot) == nil)
    // Without a sign-in, at a development address (with or without its own token) or on the demo
    // day, a launch sends nothing until a status read has answered.
    let development = try #require(URL(string: "http://127.0.0.1:9000"))
    for launch in [nil, APIClient.Endpoint(baseURL: BotAddress.url), APIClient.Endpoint(baseURL: development),
      APIClient.Endpoint(baseURL: development, token: "t"), APIClient.Endpoint(baseURL: DemoDay.address)] {
      let other = Self.registrar(Self.identity)
      #expect(other.launched(launch) == nil)
      #expect(other.received(Data([0x0D]), kind: .activityUpdate) == nil)
    }
    #expect(StubProtocol.seen.count == 1)
  }

  @MainActor @Test func registrarNamesItsIdentitysEnvironment() {
    #expect(Self.registrar(Self.identity).environment == .development)
    #expect(Self.registrar(nil).environment == nil)
  }

  @MainActor @Test func registrarIgnoresTheDemoDayAndABuildWithoutIdentity() async throws {
    Container.shared.urlSession.register { StubProtocol.session() }
    let demo = Self.registrar(Self.identity)
    demo.received(Data([0xAB]), kind: .alert)
    #expect(demo.reached(APIClient.Endpoint(baseURL: DemoDay.address)) == nil)
    let unnamed = Self.registrar(nil)
    unnamed.received(Data([0xAB]), kind: .alert)
    #expect(unnamed.reached(APIClient.Endpoint(baseURL: try #require(URL(string: "http://127.0.0.1:8766")))) == nil)
    #expect(StubProtocol.seen.isEmpty)
  }

  @MainActor @Test func refusedRegistrationGoesAgainOnlyWhenTheAppComesBack() async throws {
    Container.shared.urlSession.register { StubProtocol.session() }
    StubProtocol.answer = (400, Data(#"{"error":"bad_request","cause":"bundle id","api_version":1}"#.utf8))
    let registrar = Self.registrar(Self.identity)
    let bot = APIClient.Endpoint(baseURL: try #require(URL(string: "http://127.0.0.1:8766")))
    registrar.received(Data([0xAB]), kind: .alert)
    await registrar.reached(bot)?.value
    // Every status read reaches the bot again: a failed registration never goes in a loop.
    #expect(registrar.reached(bot) == nil)
    #expect(StubProtocol.seen.count == 1)
    // Back in front, it goes once more; taken this time, it never goes again.
    StubProtocol.answer = (200, Self.registered)
    await registrar.activated()?.value
    #expect(StubProtocol.seen.count == 2)
    #expect(registrar.activated() == nil)
    #expect(registrar.reached(bot) == nil)
  }
}

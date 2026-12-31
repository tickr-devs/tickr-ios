import FactoryTesting
import Foundation
import Testing
@testable import TickrKit

/// An account whose bot answers at its own address (`BotTokens.bot`): the sign-in names it, and the
/// grant, the tokens, every request and the live socket go to that bot and to no other.
@Suite(.container) struct AccountBotTests {
  static let origin = "https://second.tickr.test"
  static let bot = URL(string: origin)!
  static let named =
    #"{"grant":"g.r.ant","expires_in":60,"email":"second@example.com","bot":"https://second.tickr.test"}"#
  let items = MemoryKeychain()
  let clock = TestClock()

  func session(_ transport: ScriptedTransport) -> BotSession {
    let clock = clock
    return BotSession(keychain: Keychain(items: items), transport: transport, keys: MemoryKeys(), now: { clock.now })
  }

  func addresses(_ transport: ScriptedTransport) -> [String] {
    transport.sent.map { $0.url?.absoluteString ?? "" }
  }

  /// A sign-in by password and code.
  func signIn(_ transport: ScriptedTransport) async throws -> AccountSignIn {
    let account = AccountSignIn(client: .ios, transport: transport, keys: NoKeys(), stepUpKeys: NoStepUpKeys(),
      attester: NoAttester(), now: { .now })
    _ = try await account.signIn(email: "second@example.com", password: "pw")
    _ = try await account.secondFactor(code: "123456")
    return account
  }

  @Test func theGrantGoesToTheBotTheSignInNames() async throws {
    let transport = ScriptedTransport([
      .http(200, AccountSignInTests.pending), .http(200, Self.named), .http(200, sessionJSON("a1", "r1")),
    ])
    let answer = try await signIn(transport).botSession(name: "iPhone")
    #expect(answer.bot == Self.bot)
    #expect(addresses(transport) == [
      "https://api.tickr.bot/auth/v1/password/sign-in", "https://api.tickr.bot/auth/v1/totp/sign-in",
      "\(Self.origin)/session",
    ])
  }

  @Test(arguments: [
    "http://second.tickr.test", "second.tickr.test", "https://", "https://second.tickr.test/other",
    "https://owner@second.tickr.test", "https://second.tickr.test?a=b", "",
  ])
  func anAddressThatIsNoSecureOriginIsUnreadable(_ address: String) async {
    let grant = #"{"grant":"g.r.ant","expires_in":60,"email":"second@example.com","bot":"\#(address)"}"#
    let transport = ScriptedTransport([.http(200, AccountSignInTests.pending), .http(200, grant)])
    await #expect(throws: AccountError.unreadable) { _ = try await signIn(transport) }
  }

  @Test func readsRenewalsAndTheSignOutGoToTheAccountsBot() async throws {
    let transport = ScriptedTransport([
      .http(204, ""), .http(200, sessionJSON("a2", "r2")), .http(204, ""),
    ])
    let kept = session(transport)
    #expect(await kept.signedIn(try signedInAnswer("a1", "r1"), bot: Self.bot))
    // The next launch reads the address from the Keychain, beside the tokens.
    let next = session(transport)
    let client = APIClient(baseURL: BotAddress.url, session: next, transport: transport)
    try await client.signOut()
    clock.advance(901)
    try await client.signOut()
    #expect(addresses(transport) == [
      "\(Self.origin)/session", "\(Self.origin)/session/refresh", "\(Self.origin)/session",
    ])
    #expect(BotTokens.kept(in: Keychain(items: items))?.bot == Self.bot)
  }

  @Test func aPairTheKeychainRefusedIsSignedOutAtItsOwnBot() async throws {
    let transport = ScriptedTransport([.http(204, "")])
    items.savesTaken.withLock { $0 = 0 }
    #expect(await !session(transport).signedIn(try signedInAnswer("a1", "r1"), bot: Self.bot))
    #expect(addresses(transport) == ["\(Self.origin)/session"])
  }

  @Test func theQueryStaysWhenTheAddressMoves() throws {
    let url = try #require(URL(string: "https://api.tickr.bot/bars?symbol=A%2BB&date=2026-11-20"))
    let bot = try #require(BotAddress.origin("https://second.tickr.test:8443"))
    #expect(BotAddress.moved(URLRequest(url: url), to: bot).url?.absoluteString
      == "https://second.tickr.test:8443/bars?symbol=A%2BB&date=2026-11-20")
  }

  @Test func aSignInKeptByAnEarlierBuildStaysAtTheFirstAddress() async throws {
    let old = #"{"accessToken":"a1","accessExpiresAt":900000000,"refreshToken":"r1","refreshExpiresAt":900000000}"#
    #expect(Keychain(items: items).saveToken(old))
    let transport = ScriptedTransport([.http(204, "")])
    try await APIClient(baseURL: BotAddress.url, session: session(transport), transport: transport).signOut()
    #expect(addresses(transport) == ["https://api.tickr.bot/session"])
  }

  @Test func theLiveSocketDialsTheAccountsBotAndTakesItsReads() async throws {
    let live = LiveSocketTests()
    let hello = try live.text("live-hello-v1.json")
    let dialer = FakeDialer([{ $0.push(.success(hello)) }])
    let http = FakeHTTP()
    let kept = session(ScriptedTransport([]))
    await kept.signedIn(try signedInAnswer("a1", "r1"), bot: Self.bot)
    let socket = live.makeSocket(dialer, session: kept, http: http)
    let client = APIClient(baseURL: LiveSocketTests.base, session: kept, transport: socket)
    let read = Task { try await client.pendingCommands() }
    try await live.until { dialer.wires.first.map { !$0.sent(LiveRequestV1.self).isEmpty } ?? false }
    let wire = try #require(dialer.wires.first)
    #expect(wire.request.url?.absoluteString == "\(Self.origin)/live")
    #expect(wire.sent(LiveRequestV1.self).first?.path == "/commands/pending")
    #expect(http.asked.isEmpty)
    await socket.stop()
    _ = await read.result
  }
}

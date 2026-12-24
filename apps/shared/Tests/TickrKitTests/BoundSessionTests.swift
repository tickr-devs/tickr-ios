import CryptoKit
import Foundation
import Synchronization
import Testing
@testable import TickrKit

/// Device keys in memory, so a test runs without a Secure Enclave.
final class MemoryKeys: DeviceKeys {
  struct Broken: Error {}

  struct Key: DeviceKey {
    let key: P256.Signing.PrivateKey
    let works: Bool

    var publicPoint: Data { key.publicKey.x963Representation }
    var stored: Data { key.rawRepresentation }
    func signature(of data: Data) throws -> Data {
      guard works else { throw Broken() }
      return try key.signature(for: data).rawRepresentation
    }
  }

  /// Whether a new key signs, and whether a restored one does.
  let newWorks = Mutex(true)
  let restoredWorks = Mutex(true)

  func make() -> (any DeviceKey)? { Key(key: P256.Signing.PrivateKey(), works: newWorks.withLock { $0 }) }

  func restore(_ stored: Data) throws -> any DeviceKey {
    Key(key: try P256.Signing.PrivateKey(rawRepresentation: stored), works: restoredWorks.withLock { $0 })
  }
}

/// A device without a Secure Enclave.
struct NoKeys: DeviceKeys {
  func make() -> (any DeviceKey)? { nil }
  func restore(_ stored: Data) throws -> any DeviceKey { throw MemoryKeys.Broken() }
}

/// A sign-in bound to this device's key (`DeviceKey`): its refresh token stays the same, every
/// renewal carries a new proof, and a renewal whose answer was lost is asked again.
@Suite struct BoundSessionTests {
  let clock = TestClock()
  let items = MemoryKeychain()
  let keys = MemoryKeys()
  let ends = Ends()

  static let revoked = #"{"error":"unauthorized","cause":"no signed-in device","api_version":1}"#
  static let busy = #"{"error":"unavailable","cause":"the bot is restarting","api_version":1}"#
  static let unavailable = 503

  static func asks(_ nonce: String) -> ScriptedTransport.Answer {
    .headed(400, #"{"error":"use_dpop_nonce","cause":"sign the nonce","api_version":1}"#, ["DPoP-Nonce": nonce])
  }

  static func bound(_ access: String) -> String {
    sessionJSON(access, "r1").replacing(#""api_version":1"#, with: #""refresh_bound":true,"api_version":1"#)
  }

  func session(_ transport: ScriptedTransport) -> BotSession {
    let clock = clock
    let ends = ends
    return BotSession(keychain: Keychain(items: items), transport: transport, keys: keys,
      now: { clock.now }, ended: { ends.add($0) })
  }

  /// A session signed in with a bound token whose access token has run out.
  func ranOut(_ transport: ScriptedTransport) async throws -> (BotSession, any DeviceKey) {
    let key = try #require(keys.make())
    let bot = session(transport)
    let answer = try Wire.decoder().decode(SessionV1.self, from: Data(Self.bound("a1").utf8))
    #expect(await bot.signedIn(answer, key: key.stored))
    clock.advance(900)
    return (bot, key)
  }

  static func part(_ text: Substring) throws -> Data {
    let plain = text.replacing("-", with: "+").replacing("_", with: "/")
    return try #require(Data(base64Encoded: plain + String(repeating: "=", count: (4 - plain.count % 4) % 4)))
  }

  /// The claims of the proof on `request`, once its signature by `key` holds.
  static func claims(_ request: URLRequest, by key: any DeviceKey) throws -> [String: Any] {
    let parts = try #require(request.value(forHTTPHeaderField: "DPoP")).split(separator: ".")
    #expect(parts.count == 3)
    let head = try #require(try JSONSerialization.jsonObject(with: part(parts[0])) as? [String: Any])
    #expect(head["typ"] as? String == "dpop+jwt" && head["alg"] as? String == "ES256")
    let jwk = try #require(head["jwk"] as? [String: String])
    let x = try part(#require(jwk["x"])[...])
    let y = try part(#require(jwk["y"])[...])
    #expect(Data([4]) + x + y == key.publicPoint && jwk["d"] == nil)
    let publicKey = try P256.Signing.PublicKey(x963Representation: key.publicPoint)
    let signature = try P256.Signing.ECDSASignature(rawRepresentation: part(parts[2]))
    #expect(publicKey.isValidSignature(signature, for: Data("\(parts[0]).\(parts[1])".utf8)))
    return try #require(try JSONSerialization.jsonObject(with: part(parts[1])) as? [String: Any])
  }

  @Test func theBotsBoundAnswerKeepsTheKeyAndItsUnboundOneDoesNot() throws {
    let key = try #require(keys.make())
    for (name, kept) in [("session-v1.bound.json", key.stored), ("session-v1.json", nil)] {
      let answer = try Wire.decoder().decode(SessionV1.self, from: fixture(name))
      #expect(BotTokens(answer, receivedAt: clock.now, key: key.stored).deviceKey == kept, "\(name)")
    }
  }

  @Test func aRenewalSignsTheNonceAndKeepsItsRefreshToken() async throws {
    let transport = ScriptedTransport([Self.asks("n1"), .http(200, Self.bound("a2"))])
    let (bot, key) = try await ranOut(transport)
    #expect(try await bot.accessToken() == "a2")
    let first = try Self.claims(transport.sent[0], by: key)
    let second = try Self.claims(transport.sent[1], by: key)
    #expect(first["nonce"] == nil && second["nonce"] as? String == "n1")
    #expect(second["htm"] as? String == "POST")
    #expect(second["htu"] as? String == "https://api.tickr.bot/session/refresh")
    #expect(first["jti"] as? String != second["jti"] as? String)
    #expect(transport.body(1)?["refresh_token"] as? String == "r1")
    // Kept across a restart, key included.
    let kept = try #require(BotTokens.kept(in: Keychain(items: items)))
    #expect(kept.accessToken == "a2" && kept.refreshToken == "r1" && kept.deviceKey == key.stored)
  }

  @Test func aLostAnswerIsAskedAgainAtOnce() async throws {
    let transport = ScriptedTransport([
      Self.asks("n1"), .failure(.networkConnectionLost), Self.asks("n2"), .http(200, Self.bound("a2")),
    ])
    let (bot, key) = try await ranOut(transport)
    #expect(try await bot.accessToken() == "a2")
    #expect(try Self.claims(transport.sent[3], by: key)["nonce"] as? String == "n2")
    #expect(ends.all.isEmpty)
  }

  @Test(arguments: [URLError.Code.networkConnectionLost, .timedOut, .cancelled, .badServerResponse])
  func anyLostAnswerKeepsTheSignIn(_ code: URLError.Code) async throws {
    let transport = ScriptedTransport([Self.asks("n1"), .failure(code), .failure(code), .failure(code)])
    let (bot, _) = try await ranOut(transport)
    await #expect(throws: BotSessionError.self) { try await bot.accessToken() }
    #expect(await bot.isSignedIn && items.text?.contains("r1") == true && ends.all.isEmpty)
    // The app was closed meanwhile: the next run renews with the same token.
    let next = ScriptedTransport([Self.asks("n2"), .http(200, Self.bound("a2"))])
    #expect(try await session(next).accessToken() == "a2")
    #expect(next.body(1)?["refresh_token"] as? String == "r1")
  }

  @Test(arguments: [ScriptedTransport.Answer.http(200, "{"), .http(unavailable, busy), asks("n2")])
  func anAnswerThatIsNoRefusalKeepsTheSignIn(_ answer: ScriptedTransport.Answer) async throws {
    let transport = ScriptedTransport([Self.asks("n1"), answer, Self.asks("n3"), .http(200, Self.bound("a2"))])
    let (bot, _) = try await ranOut(transport)
    await #expect(throws: BotSessionError.self) { try await bot.accessToken() }
    #expect(try await bot.accessToken() == "a2")
    #expect(ends.all.isEmpty)
  }

  @Test func aRefusedTokenEndsTheSignIn() async throws {
    let transport = ScriptedTransport([Self.asks("n1"), .http(401, Self.revoked)])
    let (bot, _) = try await ranOut(transport)
    await #expect(throws: BotSessionError.signInAgain) { try await bot.accessToken() }
    #expect(ends.all == [.revoked] && items.text == nil)
  }

  @Test func aFailedKeychainWriteKeepsTheSignIn() async throws {
    let transport = ScriptedTransport([Self.asks("n1"), .http(200, Self.bound("a2"))])
    let (bot, key) = try await ranOut(transport)
    items.savesTaken.withLock { $0 = .zero }
    #expect(try await bot.accessToken() == "a2")
    let kept = try #require(BotTokens.kept(in: Keychain(items: items)))
    #expect(kept.refreshToken == "r1" && kept.deviceKey == key.stored)
  }

  @Test func aKeyThatCannotSignNowWaits() async throws {
    let transport = ScriptedTransport([])
    let (bot, _) = try await ranOut(transport)
    keys.newWorks.withLock { $0 = false }
    keys.restoredWorks.withLock { $0 = false }
    await #expect(throws: BotSessionError.keyUnusable) { try await bot.accessToken() }
    #expect(await bot.isSignedIn && ends.all.isEmpty && transport.sent.isEmpty)
  }

  @Test func aKeyLostForGoodSignsInAgain() async throws {
    let transport = ScriptedTransport([])
    let (bot, _) = try await ranOut(transport)
    keys.restoredWorks.withLock { $0 = false }
    await #expect(throws: BotSessionError.signInAgain) { try await bot.accessToken() }
    #expect(ends.all == [.expired] && transport.sent.isEmpty)
  }

  /// Signs in with tickr.bot and then with the bot, which gives `answers`, and keeps the answer.
  func signIn(_ answers: [ScriptedTransport.Answer]) async throws -> (sent: [URLRequest], key: any DeviceKey) {
    let transport = ScriptedTransport(
      [.http(200, AccountSignInTests.signedIn), .http(200, AccountSignInTests.grant)] + answers
        + [.http(401, AccountSignInTests.signedOut)])
    let clock = clock
    let account = AccountSignIn(client: .mac, transport: transport, keys: keys, stepUpKeys: NoStepUpKeys(),
      attester: NoAttester(), now: { clock.now })
    #expect(try await account.signIn(email: "owner@example.com", password: "pw") == .signedIn)
    let answer = try await account.botSession(name: "Mac")
    #expect(await session(transport).signedIn(answer.session, key: answer.key))
    return (transport.sent, try keys.restore(try #require(answer.key)))
  }

  @Test func aSignInProvesTheKeyItKeepsAndSendsItsGrantAgainWithTheNonce() async throws {
    let (sent, key) = try await signIn([Self.asks("n1"), .http(200, Self.bound("a1"))])
    try #require(sent.count == 5)
    #expect(sent[2].httpBody == sent[3].httpBody && sent[3].httpBody != nil)
    let proof = try Self.claims(sent[3], by: key)
    #expect(proof["htu"] as? String == "https://api.tickr.bot/session" && proof["nonce"] as? String == "n1")
    // tickr.bot's session is deleted, and tickr.bot never sees a proof.
    #expect(sent[4].httpMethod == "DELETE" && sent[4].url?.host() == "tickr.bot")
    #expect([sent[0], sent[1], sent[4]].allSatisfy { $0.value(forHTTPHeaderField: "DPoP") == nil })
    #expect(BotTokens.kept(in: Keychain(items: items))?.deviceKey == key.stored)
  }

  @Test func aBotThatBindsNothingKeepsNoKey() async throws {
    _ = try await signIn([.http(200, sessionJSON("a1", "r1"))])
    let kept = try #require(BotTokens.kept(in: Keychain(items: items)))
    #expect(kept.refreshToken == "r1" && kept.deviceKey == nil)
  }

  @Test func aRequestWithoutAnAddressIsNeverSigned() throws {
    var request = URLRequest(url: BotAddress.url)
    request.url = nil
    let key = try #require(keys.make())
    #expect(throws: UnaddressedRequest.self) {
      try DeviceProof.sign(&request, with: key, nonce: nil, at: clock.now)
    }
    #expect(request.value(forHTTPHeaderField: "DPoP") == nil)
  }
}

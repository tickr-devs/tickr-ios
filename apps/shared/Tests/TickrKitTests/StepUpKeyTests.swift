import CryptoKit
import Foundation
import Synchronization
import Testing
#if canImport(LocalAuthentication)
import LocalAuthentication
#endif
@testable import TickrKit

/// Step-up keys in memory: Face ID says yes, or what `refuses` says.
final class MemoryStepUpKeys: StepUpKeys {
  let refuses = Mutex<StepUpError?>(nil)
  /// The texts signed, with the reason shown for each.
  let signed = Mutex<[(text: String, reason: String)]>([])

  func check() -> StepUpCheck? { .faceID }

  func make() -> StepUpKey? {
    let key = P256.Signing.PrivateKey()
    return StepUpKey(publicPoint: key.publicKey.x963Representation, stored: key.rawRepresentation)
  }

  func signature(of data: Data, by stored: Data, reason: String) async throws -> Data {
    if let refusal = refuses.withLock({ $0 }) { throw refusal }
    signed.withLock { $0.append((String(bytes: data, encoding: .utf8) ?? "", reason)) }
    return try P256.Signing.PrivateKey(rawRepresentation: stored).signature(for: data).derRepresentation
  }
}

/// A device without Face ID or Touch ID.
struct NoStepUpKeys: StepUpKeys {
  func check() -> StepUpCheck? { nil }
  func make() -> StepUpKey? { nil }
  func signature(of data: Data, by stored: Data, reason: String) async throws -> Data { throw StepUpError.unusable }
}

/// Apple proves whatever it is given; `digests` are what it was asked for.
final class MemoryAttester: DeviceAttester {
  let digests = Mutex<[Data]>([])
  var isSupported: Bool { true }

  func attest(_ digest: Data) async -> DeviceAttestation? {
    digests.withLock { $0.append(digest) }
    return DeviceAttestation(keyID: "a2V5", object: Data("proof".utf8))
  }
}

/// A device without App Attest.
struct NoAttester: DeviceAttester {
  var isSupported: Bool { false }
  func attest(_ digest: Data) async -> DeviceAttestation? { nil }
}

/// Apple's answer never comes.
struct SilentAttester: DeviceAttester {
  var isSupported: Bool { true }
  func attest(_ digest: Data) async -> DeviceAttestation? {
    await withCheckedContinuation { (never: CheckedContinuation<Void, Never>) in Self.held.withLock { $0.append(never) } }
    return nil
  }
  private static let held = Mutex<[CheckedContinuation<Void, Never>]>([])
}

/// The Face ID or Touch ID key a sign-in registers for live trading (StepUpKey.swift).
@Suite struct StepUpKeyTests {
  static func session(stepUp: Bool) -> String {
    sessionJSON("a1", "r1").replacing(#""api_version":1"#, with: #""step_up_key":\#(stepUp),"api_version":1"#)
  }

  func signIn(
    _ transport: ScriptedTransport, keys: any StepUpKeys, attester: any DeviceAttester,
    proofWait: Duration = StepUpProof.longestWait
  ) async throws -> AccountSignIn.SignedIn {
    let account = AccountSignIn(client: .ios, transport: transport, keys: NoKeys(), stepUpKeys: keys,
      attester: attester, proofWait: proofWait, now: { .now })
    _ = try await account.signIn(email: "owner@example.com", password: "pw")
    _ = try await account.secondFactor(code: "123456")
    return try await account.botSession(name: "iPhone")
  }

  static func answers(stepUp: Bool) -> ScriptedTransport {
    ScriptedTransport([
      .http(200, AccountSignInTests.pending), .http(200, AccountSignInTests.grant),
      .http(200, session(stepUp: stepUp)),
    ])
  }

  @Test func aSignInRegistersItsKeyWithApplesProofOverTheGrant() async throws {
    let transport = Self.answers(stepUp: true)
    let attester = MemoryAttester()
    let signedIn = try await signIn(transport, keys: MemoryStepUpKeys(), attester: attester)
    let key = try #require(signedIn.stepUp)
    let point = key.publicPoint.base64EncodedString()
    let body = try #require(transport.body(2))
    #expect(body["step_up_key"] as? String == point)
    #expect(body["step_up_attestation"] as? [String: String]
      == ["key_id": "a2V5", "object": Data("proof".utf8).base64EncodedString()])
    let covered = Data(SHA256.hash(data: Data("tickr-step-up-key/v1\n\(point)\ng.r.ant".utf8)))
    #expect(attester.digests.withLock { $0 } == [covered])
  }

  @Test func aSignInGoesOnWithoutAProofAndWithoutAKey() async throws {
    let unproven = Self.answers(stepUp: true)
    #expect(try await signIn(unproven, keys: MemoryStepUpKeys(), attester: NoAttester()).stepUp != nil)
    #expect(unproven.body(2)?["step_up_key"] != nil && unproven.body(2)?["step_up_attestation"] == nil)

    let keyless = Self.answers(stepUp: false)
    #expect(try await signIn(keyless, keys: NoStepUpKeys(), attester: MemoryAttester()).stepUp == nil)
    #expect(keyless.body(2)?.keys.sorted() == ["grant", "name"])
  }

  /// The grant lives a minute, so a silent Apple must not use it up.
  @Test func aProofThatDoesNotComeInTimeIsLeftOut() async throws {
    let transport = Self.answers(stepUp: true)
    let signedIn = try await signIn(transport, keys: MemoryStepUpKeys(), attester: SilentAttester(),
      proofWait: .milliseconds(1))
    #expect(signedIn.stepUp != nil)
    #expect(transport.body(2)?["step_up_key"] != nil && transport.body(2)?["step_up_attestation"] == nil)
  }

  /// A renewal says whether the bot still holds the key.
  @Test(arguments: [true, false]) func aRenewalKeepsTheKeyOnlyWhileTheBotHoldsIt(_ held: Bool) async throws {
    let items = MemoryKeychain()
    let clock = TestClock()
    let bot = BotSession(keychain: Keychain(items: items), transport: ScriptedTransport([.http(200, Self.session(stepUp: held))]),
      keys: MemoryKeys(), now: { clock.now })
    let answer = try Wire.decoder().decode(SessionV1.self, from: Data(Self.session(stepUp: true).utf8))
    await bot.signedIn(answer, stepUp: MemoryStepUpKeys().make())
    clock.advance(900)
    _ = try await bot.accessToken()
    #expect((await bot.stepUpKey() != nil) == held)
    #expect((BotTokens.kept(in: Keychain(items: items))?.stepUp != nil) == held)
  }

  #if canImport(LocalAuthentication)
  @Test(arguments: [
    (LAError.Code.userCancel, StepUpError.declined), (.systemCancel, .declined), (.authenticationFailed, .declined),
    (.biometryLockout, .unavailable), (.biometryNotAvailable, .unavailable),
    (.biometryNotEnrolled, .unusable), (.passcodeNotSet, .unusable),
  ])
  func aRefusalOfFaceIDNamesItsCause(_ code: LAError.Code, _ cause: StepUpError) {
    #expect(StepUpError(LAError(code)) == cause)
    // As canEvaluatePolicy gives it.
    #expect(StepUpError(NSError(domain: LAError.errorDomain, code: code.rawValue)) == cause)
  }
  #endif

  @Test func theKeyIsKeptWithTheSignInAcrossRenewalsAndLeavesWithIt() async throws {
    let items = MemoryKeychain()
    let clock = TestClock()
    let key = try #require(MemoryStepUpKeys().make())
    let bot = BotSession(keychain: Keychain(items: items), transport: ScriptedTransport([.http(200, sessionJSON("a2", "r2"))]),
      keys: MemoryKeys(), now: { clock.now })
    let answer = try Wire.decoder().decode(SessionV1.self, from: Data(Self.session(stepUp: true).utf8))
    #expect(await bot.signedIn(answer, stepUp: key))
    #expect(await bot.stepUpKey() == key)
    clock.advance(900)
    #expect(try await bot.accessToken() == "a2")
    #expect(BotTokens.kept(in: Keychain(items: items))?.stepUp == key)
    await bot.forget()
    #expect(await bot.stepUpKey() == nil)
  }

  /// The bot without the key, and an older one that says nothing of it.
  @Test(arguments: [session(stepUp: false), sessionJSON("a1", "r1")])
  func aKeyTheBotDidNotRegisterIsNotKept(_ json: String) async throws {
    let bot = BotSession(keychain: Keychain(items: MemoryKeychain()), transport: ScriptedTransport([]),
      keys: MemoryKeys(), now: { .now })
    await bot.signedIn(try Wire.decoder().decode(SessionV1.self, from: Data(json.utf8)), stepUp: MemoryStepUpKeys().make())
    #expect(await bot.isSignedIn)
    #expect(await bot.stepUpKey() == nil)
  }
}

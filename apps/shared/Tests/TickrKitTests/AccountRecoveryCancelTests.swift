import CryptoKit
import FactoryTesting
import Foundation
import Testing
@testable import TickrKit

/// A recovery of the account and its cancel from this device (AccountRecoveryCancel.swift).
@MainActor
@Suite(.container) struct AccountRecoveryCancelTests {
  let keys = MemoryStepUpKeys()

  nonisolated static let pending = #"{"pending":true,"opens_at":"2026-11-17T14:45:00.123Z","#
    + #""started_from":{"browser":"Safari","system":"macOS"},"api_version":1}"#
  nonisolated static let none = #"{"pending":false,"opens_at":null,"started_from":null,"api_version":1}"#
  nonisolated static let challenge = #"{"challenge":"c1","expires_at":"2026-11-16T15:02:00.123Z","api_version":1}"#
  nonisolated static let token = #"{"cancel":"made-up-token","api_version":1}"#
  nonisolated static let cancelled = #"{"status":"cancelled"}"#

  nonisolated static func refusal(_ error: String) -> String {
    #"{"error":"\#(error)","cause":"refused","api_version":1}"#
  }

  /// A device signed in with a step-up key, unless `signedIn` is false; both the bot and the
  /// sign-in service answer from `transport`, in turn.
  func device(_ transport: ScriptedTransport, signedIn: Bool = true) async throws -> (AccountRecoveryCancel, StepUpKey?) {
    let session = BotSession(keychain: Keychain(items: MemoryKeychain()), transport: ScriptedTransport([]),
      keys: MemoryKeys(), now: { .now })
    let key = signedIn ? keys.make() : nil
    let answer = try Wire.decoder().decode(SessionV1.self, from: Data(StepUpKeyTests.session(stepUp: signedIn).utf8))
    await session.signedIn(answer, stepUp: key)
    let keys = keys
    Container.shared.botSession.register { session }
    Container.shared.stepUpKeys.register { keys }
    let watch = AccountRecoveryCancel {
      AccountSignIn(client: .ios, transport: transport, keys: NoKeys(), stepUpKeys: NoStepUpKeys(),
        attester: NoAttester(), now: { .now })
    }
    return (watch, key)
  }

  func client(_ transport: ScriptedTransport) -> APIClient {
    APIClient(baseURL: BotAddress.url, token: "t", transport: transport)
  }

  @Test func aPendingRecoveryShowsItsSheetAndNoneShowsNothing() async throws {
    let transport = ScriptedTransport([.http(200, Self.none), .http(200, Self.pending)])
    let (watch, _) = try await device(transport)
    await watch.look(client(transport))
    #expect(!watch.shows && watch.recovery == nil)
    await watch.look(client(transport))
    #expect(watch.shows && watch.recovery?.startedFrom?.browser == "Safari" && watch.check == .faceID)
    // While the sheet shows, nothing is read again.
    await watch.look(client(transport))
    #expect(transport.sent.count == 2)
  }

  @Test func aCancelSignsTheChallengeAndSendsTheTokenToTheSignInService() async throws {
    let transport = ScriptedTransport([
      .http(200, Self.pending), .http(200, Self.challenge), .http(200, Self.token), .http(200, Self.cancelled),
    ])
    let (watch, key) = try await device(transport)
    let bot = client(transport)
    await watch.look(bot)
    await watch.cancel(bot, reason: "why")
    #expect(watch.outcome == .cancelled && !watch.busy)
    #expect(transport.sent.map { $0.url?.path ?? "" }
      == ["/signin/recovery", "/signin/recovery/challenge", "/signin/recovery/cancel", "/auth/v1/recovery/cancel"])
    let body = try #require(transport.body(2) as? [String: String])
    #expect(body["challenge"] == "c1")
    let signature = try P256.Signing.ECDSASignature(derRepresentation: #require(Data(base64Encoded: body["signature"] ?? "")))
    let point = try P256.Signing.PublicKey(x963Representation: #require(key).publicPoint)
    #expect(point.isValidSignature(signature, for: Data("tickr-recovery-cancel\nc1".utf8)))
    #expect(transport.body(3) as? [String: String] == ["cancel": "made-up-token"])
    #expect(keys.signed.withLock { $0.map(\.reason) } == ["why"])
  }

  @Test func nothingPendingAtTheBotAsksNoFaceID() async throws {
    let transport = ScriptedTransport([.http(200, Self.pending), .http(409, Self.refusal("conflict"))])
    let (watch, _) = try await device(transport)
    await watch.look(client(transport))
    await watch.cancel(client(transport), reason: "why")
    #expect(watch.outcome == .over && keys.signed.withLock { $0.isEmpty })
  }

  @Test(arguments: [(none, AccountRecoveryCancel.Outcome.over), (pending, .tryAgain)])
  func aRefusedTokenReadsTheStateAgain(_ after: String, _ outcome: AccountRecoveryCancel.Outcome) async throws {
    let transport = ScriptedTransport([
      .http(200, Self.pending), .http(200, Self.challenge), .http(200, Self.token),
      .http(401, #"{"error":"recovery_refused"}"#), .http(200, after),
    ])
    let (watch, _) = try await device(transport)
    await watch.look(client(transport))
    await watch.cancel(client(transport), reason: "why")
    #expect(watch.outcome == outcome)
  }

  @Test func aFailedReadAfterARefusedTokenEndsNothing() async throws {
    let transport = ScriptedTransport([
      .http(200, Self.pending), .http(200, Self.challenge), .http(200, Self.token),
      .http(401, #"{"error":"recovery_refused"}"#), .http(503, Self.refusal("unavailable")),
    ])
    let (watch, _) = try await device(transport)
    await watch.look(client(transport))
    await watch.cancel(client(transport), reason: "why")
    guard case .failed = watch.outcome else { Issue.record("not a failure: \(String(describing: watch.outcome))"); return }
    #expect(watch.recovery?.pending == true)
  }

  @Test func aReplacedRecoveryShowsItsOwnFacts() async throws {
    let replaced = Self.pending.replacingOccurrences(of: "Safari", with: "Firefox")
    let transport = ScriptedTransport([
      .http(200, Self.pending), .http(200, Self.challenge), .http(200, Self.token),
      .http(401, #"{"error":"recovery_refused"}"#), .http(200, replaced),
    ])
    let (watch, _) = try await device(transport)
    await watch.look(client(transport))
    await watch.cancel(client(transport), reason: "why")
    #expect(watch.outcome == .tryAgain && watch.recovery?.startedFrom?.browser == "Firefox")
  }

  @Test func aSignOutClosesTheSheetAndForgetsTheRecovery() async throws {
    let transport = ScriptedTransport([.http(200, Self.pending), .http(409, Self.refusal("conflict"))])
    let (watch, _) = try await device(transport)
    await watch.look(client(transport))
    await watch.cancel(client(transport), reason: "why")
    watch.signedOut()
    #expect(!watch.shows && watch.recovery == nil && watch.outcome == nil)
  }

  @Test func aClosedFaceIDSaysNothing() async throws {
    let transport = ScriptedTransport([.http(200, Self.pending), .http(200, Self.challenge)])
    let (watch, _) = try await device(transport)
    keys.refuses.withLock { $0 = .declined }
    await watch.look(client(transport))
    await watch.cancel(client(transport), reason: "why")
    #expect(watch.outcome == nil && !watch.busy && transport.sent.count == 2)
  }

  @Test func withoutAKeyTheDeviceSaysWhatItLacks() async throws {
    let transport = ScriptedTransport([.http(200, Self.pending)])
    let (watch, _) = try await device(transport, signedIn: false)
    await watch.look(client(transport))
    await watch.cancel(client(transport), reason: "why")
    #expect(watch.outcome == .signInAgain && transport.sent.count == 1)
    #expect(AccountRecoveryCancel.outcome(of: StepUpError.unusable, check: nil) == .noCheck)
    let refused = APIError.refused(status: 403, error: APIClient.stepUpNeeded, cause: "")
    #expect(AccountRecoveryCancel.outcome(of: refused, check: .touchID) == .signInAgain)
  }
}

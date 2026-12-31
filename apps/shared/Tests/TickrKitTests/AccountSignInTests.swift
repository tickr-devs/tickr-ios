import Foundation
import Testing
@testable import TickrKit

/// Signing in at the bot's sign-in service on the app's own screens (AccountSignIn.swift),
/// against answers in the shape of the service's routes (the bot repo's docs/auth.md).
@Suite struct AccountSignInTests {
  static let challenge = #"{"challenge":"rx8Mbze0LVeLtgUaFhsF_U4mUHaqkW-IasCsUjXWFmw","rp_id":"tickr.bot","#
    + #""timeout_ms":120000,"user_verification":"required"}"#
  static let pending = #"{"pending":"p-1","second_step":"totp","expires_in":300}"#
  static let grant = #"{"grant":"g.r.ant","expires_in":60,"email":"owner@example.com"}"#

  func make(_ answers: [ScriptedTransport.Answer], client: AccountSignIn.Client = .ios) -> (AccountSignIn, ScriptedTransport) {
    let transport = ScriptedTransport(answers)
    return (AccountSignIn(client: client, transport: transport, keys: NoKeys(), stepUpKeys: NoStepUpKeys(),
      attester: NoAttester(), now: { .now }), transport)
  }

  @Test func passwordThenAuthenticatorThenTheBot() async throws {
    let (account, transport) = make([
      .http(200, Self.pending), .http(200, Self.grant), .http(200, sessionJSON("a1", "r1")),
    ])
    #expect(try await account.signIn(email: "owner@example.com", password: "pw") == .secondFactor([.authenticator]))
    #expect(try await account.secondFactor(code: "123456") == .signedIn)
    let answer = try await account.botSession(name: "iPhone 3F2A1B7C")
    #expect(answer.session.accessToken == "a1" && answer.session.refreshToken == "r1")
    #expect(answer.email == "owner@example.com")

    let sent = transport.sent
    #expect(sent.map { $0.url?.absoluteString ?? "" } == [
      "https://api.tickr.bot/auth/v1/password/sign-in",
      "https://api.tickr.bot/auth/v1/totp/sign-in",
      "https://api.tickr.bot/session",
    ])
    #expect(sent.map { $0.httpMethod ?? "" } == ["POST", "POST", "POST"])
    #expect(transport.body(0)?["password"] as? String == "pw")
    #expect(transport.body(0)?["client"] as? String == "tickr-ios")
    #expect(transport.body(1)?["pending"] as? String == "p-1")
    #expect(transport.body(1)?["code"] as? String == "123456")
    #expect(transport.body(2)?["grant"] as? String == "g.r.ant")
    #expect(transport.body(2)?["name"] as? String == "iPhone 3F2A1B7C")
  }

  @Test func theGrantIsDroppedWhenTheBotRefuses() async throws {
    let refusal = #"{"error":"unauthorized","cause":"this tickr.bot account may not reach the bot","api_version":1}"#
    let (account, transport) = make([.http(200, Self.pending), .http(200, Self.grant), .http(401, refusal)],
      client: .mac)
    _ = try await account.signIn(email: "owner@example.com", password: "pw")
    #expect(transport.body(0)?["client"] as? String == "tickr-mac")
    _ = try await account.secondFactor(code: "123456")
    await #expect(throws: APIError.self) { try await account.botSession(name: "Mac") }
    await #expect(throws: AccountError.notOffered) { try await account.botSession(name: "Mac") }
    #expect(transport.sent.count == 3)
  }

  @Test func eachRefusalCodeIsToldApart() async {
    let (account, _) = make([.http(401, #"{"error":"password_refused"}"#)])
    await #expect(throws: AccountError.refused(code: "password_refused",
      message: String(localized: L10n.signInBadAnswer))) {
      try await account.signIn(email: "owner@example.com", password: "no")
    }
    #expect(AccountError.refused(code: "password_refused", message: "").refusal == .wrongPassword)
    #expect(AccountError.refused(code: "code_refused", message: "").refusal == .wrongCode)
    #expect(AccountError.refused(code: "passkey_refused", message: "").refusal == .wrongPasskey)
    #expect(AccountError.refused(code: "rate_limited", message: "").refusal == .tooMany)
    #expect(AccountError.refused(code: "busy", message: "").refusal == .busy)
    #expect(AccountError.refused(code: nil, message: "").refusal == .other)
  }

  @Test func aRateLimitCarriesTheWaitTheServiceNamed() async {
    let body = #"{"error":"rate_limited"}"#
    let (named, _) = make([.headed(429, body, ["Retry-After": "900"])])
    await #expect(throws: AccountError.refused(code: "rate_limited",
      message: String(localized: L10n.signInBadAnswer), retryAfter: 900)) {
      try await named.signIn(email: "owner@example.com", password: "no")
    }
    let (unnamed, _) = make([.http(429, body)])
    await #expect(throws: AccountError.refused(code: "rate_limited",
      message: String(localized: L10n.signInBadAnswer), retryAfter: nil)) {
      try await unnamed.signIn(email: "owner@example.com", password: "no")
    }
  }

  @Test func aPasswordAnswerWithAnotherSecondStepIsUnreadable() async {
    let (account, _) = make([.http(200, #"{"pending":"p-1","second_step":"sms","expires_in":300}"#)])
    await #expect(throws: AccountError.unreadable) {
      try await account.signIn(email: "owner@example.com", password: "pw")
    }
  }

  @Test func stepsTheServiceDoesNotOfferSendNothing() async {
    let (account, transport) = make([])
    await #expect(throws: AccountError.notOffered) { try await account.requestCode(email: "owner@example.com") }
    await #expect(throws: AccountError.notOffered) { try await account.confirmCode("123456") }
    await #expect(throws: AccountError.notOffered) { try await account.secondFactorPasskeyChallenge() }
    await #expect(throws: AccountError.notOffered) { try await account.requestPasswordReset(email: "a@b.c") }
    await #expect(throws: AccountError.notOffered) { try await account.secondFactor(code: "123456") }
    #expect(transport.sent.isEmpty)
  }

  @Test func theServiceListsTheWaysInItServes() async throws {
    let (account, transport) = make([.http(200, #"{"methods":["passkey","password"]}"#)])
    let methods = try await account.methods()
    #expect(methods == .unconfirmed && methods.passkey && methods.password)
    #expect(!methods.emailCode && !methods.passwordReset && !methods.secondStepPasskey && !methods.secondStepRecovery)
    #expect(transport.sent.map { $0.url?.absoluteString ?? "" } == ["https://api.tickr.bot/auth/v1/methods"])
    #expect(transport.sent.first?.httpMethod == "POST")
  }

  @Test func aPasskeyChallengeAndItsAssertion() async throws {
    let (account, transport) = make([.http(200, Self.challenge), .http(200, Self.grant)])
    let challenge = try await account.passkeyChallenge()
    #expect(challenge.relyingParty == "tickr.bot")
    #expect(Base64URL.encode(challenge.challenge) == "rx8Mbze0LVeLtgUaFhsF_U4mUHaqkW-IasCsUjXWFmw")
    #expect(transport.sent[0].httpMethod == "POST")
    #expect(transport.sent[0].url?.absoluteString == "https://api.tickr.bot/auth/v1/passkey/challenge")
    #expect(transport.body(0)?["client"] as? String == "tickr-ios")
    let assertion = PasskeyAssertion(credentialID: Data([0xFB, 0xFF]), clientDataJSON: Data("c".utf8),
      authenticatorData: Data("a".utf8), signature: Data("s".utf8), userID: nil)
    #expect(try await account.signIn(passkey: assertion) == .signedIn)
    let credential = try #require(transport.body(1)?["credential"] as? [String: Any])
    #expect(credential["id"] as? String == "-_8" && credential["type"] as? String == "public-key")
    let response = try #require(credential["response"] as? [String: String])
    #expect(response == ["clientDataJSON": "Yw", "authenticatorData": "YQ", "signature": "cw"])
    #expect(transport.sent[1].url?.absoluteString == "https://api.tickr.bot/auth/v1/passkey/sign-in")
  }

  @Test func forgettingAnAttemptSendsNothing() async {
    let (account, transport) = make([])
    await account.forget()
    #expect(transport.sent.isEmpty)
  }

  @Test func anEmptyGrantIsUnreadable() async throws {
    let empty = #"{"grant":"","expires_in":60,"email":"owner@example.com"}"#
    let (account, _) = make([.http(200, Self.challenge), .http(200, empty), .http(200, Self.pending), .http(200, empty)])
    _ = try await account.passkeyChallenge()
    let assertion = PasskeyAssertion(credentialID: Data([1]), clientDataJSON: Data("c".utf8),
      authenticatorData: Data("a".utf8), signature: Data("s".utf8), userID: nil)
    await #expect(throws: AccountError.unreadable) { try await account.signIn(passkey: assertion) }
    _ = try await account.signIn(email: "owner@example.com", password: "pw")
    await #expect(throws: AccountError.unreadable) { try await account.secondFactor(code: "123456") }
  }

  @Test func onlyTheWaysThisBuildHasCount() {
    let all = SignInMethods(names: ["passkey", "password", "email_code", "password_reset", "second_step_passkey",
      "second_step_recovery_code"])
    #expect(all == .unconfirmed)
    #expect(!SignInMethods(names: ["passkey"]).password)
  }

  @Test func base64URLRoundTripsWithoutPadding() {
    for bytes in [Data(), Data([0]), Data([0, 1]), Data([0xFB, 0xFF, 0xBF])] {
      #expect(Base64URL.decode(Base64URL.encode(bytes)) == bytes)
      #expect(!Base64URL.encode(bytes).contains("="))
    }
  }
}

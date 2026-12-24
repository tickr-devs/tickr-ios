import FactoryTesting
import Foundation
import Synchronization
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens

/// The sign-in service's answers by path for the sign-in tests, each path's answers in turn.
final class SignInRoutes: URLProtocol {
  static let answers = Mutex<[String: [(Int, String)]]>([:])

  static func session(_ answers: [String: [(Int, String)]]) -> URLSession {
    Self.answers.withLock { $0 = answers }
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [SignInRoutes.self]
    return URLSession(configuration: configuration)
  }

  override static func canInit(with request: URLRequest) -> Bool { true }
  override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}

  override func startLoading() {
    guard let url = request.url else { return }
    let path = url.path()
    let answer = Self.answers.withLock { answers -> (Int, String)? in
      guard var list = answers[path], !list.isEmpty else { return nil }
      let first = list.removeFirst()
      answers[path] = list
      return first
    }
    guard let (status, body) = answer,
      let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)
    else {
      client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
      return
    }
    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    client?.urlProtocol(self, didLoad: Data(body.utf8))
    client?.urlProtocolDidFinishLoading(self)
  }
}

/// A passkey sheet the owner closes.
@MainActor
struct ClosedSheet: PasskeySheet {
  func assertion(for challenge: PasskeyChallenge) async throws(PasskeyFailure) -> PasskeyAssertion {
    throw .closed
  }
}

/// One key in memory, which signs nothing a test reads.
struct OneKey: DeviceKeys, DeviceKey {
  static let name = Data("key".utf8)

  let publicPoint = Data(count: 65)
  let stored = OneKey.name
  func signature(of data: Data) -> Data { Data(count: 64) }
  func make() -> (any DeviceKey)? { self }
  func restore(_ stored: Data) -> any DeviceKey { self }
}

/// The sign-in screens' steps (SignInModel.swift) against answers shaped like the sign-in service's.
@MainActor
@Suite("Sign-in model", .container, .serialized)
struct SignInModelTests {
  static let login = "/auth/v1/password/sign-in"
  static let passkeyChallenge = "/auth/v1/passkey/challenge"
  static let methods = "/auth/v1/methods"
  static let wrongPassword = #"{"error":"password_refused"}"#
  static let challenge = #"{"challenge":"rx8Mbze0LVeLtgUaFhsF_U4mUHaqkW-IasCsUjXWFmw","rp_id":"tickr.bot","#
    + #""timeout_ms":120000,"user_verification":"required"}"#

  func model(_ answers: [String: [(Int, String)]]) -> SignInModel {
    let session = SignInRoutes.session(answers)
    Container.shared.urlSession.register { session }
    return SignInModel(device: .mac, ended: nil)
  }

  @Test("A wrong password shows its banner and stays on the sign-in")
  func wrongPassword() async {
    let model = model([Self.login: [(400, Self.wrongPassword)]])
    model.email = "owner@example.com"
    model.password = "no"
    await model.signInWithPassword()
    #expect(model.problem == .wrongPassword && model.step == .main && model.busy == nil)
  }

  @Test("An emailed code the sign-in service does not list stays disabled and sends nothing")
  func noEmailedCode() async {
    let model = model([:])
    model.email = "owner@example.com"
    #expect(!model.canEmailCode && !model.canReset)
    await model.requestCode()
    await model.sendReset()
    #expect(model.problem == nil && model.step == .main && model.busy == nil)
  }

  @Test("The ways in follow what the sign-in service lists, and stay as they were when it cannot be read")
  func methodsFromTheService() async {
    let model = model([Self.methods: [(200, #"{"methods":["passkey","password","email_code"]}"#)]])
    model.email = "owner@example.com"
    #expect(model.methods == .unconfirmed && !model.canEmailCode)
    await model.readMethods()
    #expect(model.methods.emailCode && model.canEmailCode && !model.canReset)
    #expect(!model.offersPasskeyStep && !model.offersRecoveryStep)
    await model.readMethods()  // no answer left: unreachable
    #expect(model.methods.emailCode)
  }

  @Test("A sign-in keeps the key the bot bound it to")
  func boundSignIn() async throws {
    let keychain = Keychain(items: HeldItems())
    Container.shared.keychain.register { keychain }
    Container.shared.deviceKeys.register { OneKey() }
    let bound = AppModelTests.sessionBody.replacing(#""api_version":1"#, with: #""refresh_bound":true,"api_version":1"#)
    let model = model([
      Self.login: [(200, #"{"pending":"p-1","second_step":"totp","expires_in":300}"#)],
      "/auth/v1/totp/sign-in": [(200, #"{"grant":"g.r.ant","expires_in":60,"email":"owner@example.com"}"#)],
      "/session": [(200, bound)],
    ])
    model.email = "owner@example.com"
    model.password = "pw"
    await model.signInWithPassword()
    model.code = "123456"
    await model.verify()
    #expect(model.problem == nil)
    #expect(BotTokens.kept(in: keychain)?.deviceKey == OneKey.name)
  }

  @Test("Closing the passkey sheet says nothing")
  func closedPasskeySheet() async {
    Container.shared.passkeySheet.register { ClosedSheet() }
    let model = model([Self.passkeyChallenge: [(200, Self.challenge)]])
    await model.signInWithPasskey()
    #expect(model.problem == nil && model.step == .main)
  }

  @Test("A rate limit's banner waits as long as the service said, and names no time when it said none")
  func rateLimitWait() {
    let named = AccountError.refused(code: "rate_limited", message: "", retryAfter: Self.fifteenMinutes)
    #expect(SignInProblem.of(named) == .tooMany(wait: Self.fifteenMinutes))
    #expect(SignInProblem.of(AccountError.refused(code: "rate_limited", message: "")) == .tooMany(wait: nil))
  }

  /// A Retry-After of 15 minutes, in seconds.
  static let fifteenMinutes = 900

  @Test("A kept sign-in that ended says why, in blue")
  func endedSignIn() {
    let model = SignInModel(device: .iPad, ended: .revoked)
    #expect(model.problem == .ended(.revoked) && model.problem?.tone == .info)
    #expect(model.problem.map { String(localized: $0.title(on: .iPad)) } == "Signed out on this iPad")
    #expect(String(localized: SignInProblem.line(.revoked)) == String(localized: SignedOutText.line))
    let expired = SignInModel(device: .iPad, ended: .expired).problem
    #expect(expired.map { String(localized: $0.title(on: .iPad)) } == "Your session expired.")
    #expect(String(localized: SignInProblem.line(.expired)) == "Sign in again.")
  }
}

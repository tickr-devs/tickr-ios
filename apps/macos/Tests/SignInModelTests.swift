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

  @Test("A way the service lists but this build has no route for stays disabled")
  func methodsFromTheService() async {
    let listed = #"{"methods":["password","email_code","password_reset","second_step_passkey"]}"#
    let model = model([Self.methods: [(200, listed), (404, "{}")]])
    model.email = "owner@example.com"
    await model.readMethods()
    // Read: the passkey is off, so the answer was taken; the listed ways without a route stay off.
    #expect(!model.canUsePasskey && model.methods.password)
    #expect(!model.canEmailCode && !model.canReset && !model.offersPasskeyStep && !model.offersRecoveryStep)
    await model.readMethods()  // a 404 keeps the ways as they were
    #expect(!model.canUsePasskey && model.methods.password)
    await model.readMethods()  // no answer left: unreachable, the ways stay
    #expect(!model.canUsePasskey && model.methods.password)
  }

  @Test("Before the service answers, passkey and password are on")
  func methodsUnread() async {
    let model = model([:])
    await model.readMethods()
    #expect(model.methods == .unconfirmed && model.canUsePasskey && model.methods.password)
  }

  @Test("Passkey or password not listed: that way is disabled and sends nothing")
  func passkeyOrPasswordOff() async {
    let model = model([Self.methods: [(200, #"{"methods":["passkey"]}"#), (200, #"{"methods":["password"]}"#)]])
    model.email = "owner@example.com"
    model.password = "pw"
    #expect(model.canSignIn && model.canUsePasskey)
    await model.readMethods()
    #expect(!model.canSignIn && model.canUsePasskey)
    await model.signInWithPassword()
    #expect(model.problem == nil && model.busy == nil)
    await model.readMethods()
    #expect(model.canSignIn && !model.canUsePasskey)
    await model.signInWithPasskey()  // no challenge answer scripted: a send would show .offline
    #expect(model.problem == nil && model.busy == nil)
  }

  @Test("A second step this app cannot take says so")
  func noSecondStep() async {
    let model = model([Self.login: [(200, #"{"pending":"p-1","second_step":"webauthn","expires_in":300}"#)]])
    model.email = "owner@example.com"
    model.password = "pw"
    await model.signInWithPassword()
    #expect(model.problem == .unreadable && model.step == .main)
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
    // The eye hid it while it was typed: the sign-in's own emptying ends that guard too.
    model.passwordHidden()
    await model.signInWithPassword()
    model.code = "123456"
    await model.verify()
    #expect(model.problem == nil)
    #expect(BotTokens.kept(in: keychain)?.deviceKey == OneKey.name)
    #expect(model.password.isEmpty && model.keptPassword == nil)
    #expect(model.passwordChanged(to: "") == .stand)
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

  @Test("The service's codes map to their banners")
  func refusalCodes() {
    #expect(SignInProblem.of(AccountError.refused(code: "passkey_refused", message: "")) == .noPasskey)
    let busy = AccountError.refused(code: "busy", message: "busy words")
    #expect(SignInProblem.of(busy) == .refused("busy words"))
    #expect(SignInProblem.of(AccountError.refused(code: "code_refused", message: ""), secondStep: true)
      == .authenticatorWrong)
    #expect(SignInProblem.of(AccountError.notOffered) == .refused(AccountError.notOffered.text))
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

/// The first key in the hidden password field after the eye hid it (`PasswordKeep`), and the
/// code tiles' keyboard.
@Suite("Sign-in fields", .container, .serialized)
@MainActor struct SignInFieldTests {
  @Test("A character after the kept password goes after it; a delete takes its last character")
  func keyAfterTheEye() {
    #expect(PasswordKeep.after(kept: "made-up", typed: "c") == .replace("made-upc"))
    #expect(PasswordKeep.after(kept: "made-up", typed: "") == .waitForKey)
    #expect(PasswordKeep.afterTurn(kept: "made-up", typed: "") == .replace("made-u"))
    #expect(PasswordKeep.afterTurn(kept: "made-up", typed: "c") == .stand)
    // A one-character password followed by the same character, after the emptying.
    #expect(PasswordKeep.after(kept: "a", typed: "a") == .replace("aa"))
  }

  @Test("Plain typing, a paste and an empty kept password stand as typed")
  func typingStands() {
    #expect(PasswordKeep.after(kept: "made-up", typed: "made-upc") == .stand)
    #expect(PasswordKeep.after(kept: "made-up", typed: "pasted secret") == .stand)
    #expect(PasswordKeep.after(kept: "", typed: "c") == .stand)
    #expect(PasswordKeep.after(kept: "made-up", typed: "made-up") == .keep)
  }

  /// What the secure field does on iOS: it writes the text, then `onChange` sees the change.
  @discardableResult
  func write(_ typed: String, into model: SignInModel) -> PasswordKeep.Decision {
    model.password = typed
    return model.passwordChanged(to: typed)
  }

  @Test("The model keeps the password only between the eye hiding it and the next key")
  func modelGuard() {
    let model = SignInModel(device: .iPhone, ended: nil)
    model.password = "old"
    model.passwordHidden()
    #expect(write("n", into: model) == .replace("oldn"))
    #expect(model.password == "oldn" && model.keptPassword == nil)
    #expect(write("oldnx", into: model) == .stand && model.password == "oldnx")

    model.passwordHidden()
    #expect(write("", into: model) == .waitForKey && model.password.isEmpty)
    model.turnEnded(after: "oldnx")
    #expect(model.password == "oldn" && model.keptPassword == nil)

    model.passwordHidden()
    model.dropKeptPassword()
    #expect(write("n", into: model) == .stand && model.password == "n")

    model.passwordHidden()
    model.show(.forgot)
    #expect(model.keptPassword == nil)
  }

  @Test("The same character after a one-character password is a key when the field was emptied first")
  func sameCharacter() {
    let model = SignInModel(device: .iPhone, ended: nil)
    model.password = "a"
    model.passwordHidden()
    #expect(write("", into: model) == .waitForKey)
    #expect(write("a", into: model) == .replace("aa"))
    model.turnEnded(after: "a")
    #expect(model.password == "aa" && model.keptPassword == nil)
  }

  @Test("The iPad's code tiles take the docked keyboard; the iPhone's the number pad")
  func codeKeyboard() {
    #expect(CodeCells.docksKeyboard(on: .iPad))
    #expect(!CodeCells.docksKeyboard(on: .iPhone))
    #expect(!CodeCells.docksKeyboard(on: .mac))
  }
}

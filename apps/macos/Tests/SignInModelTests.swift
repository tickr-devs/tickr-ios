import FactoryTesting
import Foundation
import Synchronization
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens

/// tickr.bot's answers by path for the sign-in tests, each path's answers in turn.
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

/// The sign-in screens' steps (SignInModel.swift) against tickr.bot's recorded answers.
@MainActor
@Suite("Sign-in model", .container, .serialized)
struct SignInModelTests {
  static let login = "/api/auth/app/v1/auth/login"
  static let codeRequest = "/api/auth/app/v1/auth/code/request"
  static let codeConfirm = "/api/auth/app/v1/auth/code/confirm"
  static let passkeyLogin = "/api/auth/app/v1/auth/webauthn/login"
  static let wrongPassword = #"{"status":400,"errors":[{"message":"No.","code":"email_password_mismatch"}]}"#
  static let wrongCode = #"{"status":400,"errors":[{"message":"No.","code":"incorrect_code"}]}"#
  static let codeSent = #"{"status":401,"data":{"flows":[{"id":"login_by_code","is_pending":true}]},"#
    + #""meta":{"session_token":"s-1"}}"#
  static let passkeyOptions = #"{"status":200,"data":{"request_options":{"publicKey":{"#
    + #""challenge":"rx8Mbze0LVeLtgUaFhsF_U4mUHaqkW-IasCsUjXWFmw","rpId":"tickr.bot"}}}}"#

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

  @Test("An emailed code takes three wrong tries, then asks for a new one")
  func codeTries() async {
    let wrong = Array(repeating: (400, Self.wrongCode), count: SignInLimits.codeAttempts)
    let model = model([Self.codeRequest: [(401, Self.codeSent)], Self.codeConfirm: wrong])
    model.email = "owner@example.com"
    await model.requestCode()
    #expect(model.step == .code && model.attemptsLeft == SignInLimits.codeAttempts)
    for left in (0..<SignInLimits.codeAttempts).reversed() {
      model.code = "123-456"
      await model.confirmCode()
      #expect(model.attemptsLeft == left && model.code.isEmpty)
    }
    #expect(model.problem == .codeExpired && !model.canConfirmCode)
  }

  @Test("A sign-in keeps the key the bot bound it to")
  func boundSignIn() async throws {
    let keychain = Keychain(items: HeldItems())
    Container.shared.keychain.register { keychain }
    Container.shared.deviceKeys.register { OneKey() }
    let bound = AppModelTests.sessionBody.replacing(#""api_version":1"#, with: #""refresh_bound":true,"api_version":1"#)
    let model = model([
      Self.login: [(200, #"{"status":200,"meta":{"is_authenticated":true,"session_token":"s-1"}}"#)],
      "/api/app/bot-grant": [(200, #"{"grant":"g.r.ant","expires_in":60,"email":"owner@example.com"}"#)],
      "/session": [(200, bound)],
    ])
    model.email = "owner@example.com"
    model.password = "pw"
    // The eye hid it while it was typed: the sign-in's own emptying ends that guard too.
    model.passwordHidden()
    await model.signInWithPassword()
    #expect(model.problem == nil)
    #expect(BotTokens.kept(in: keychain)?.deviceKey == OneKey.name)
    #expect(model.password.isEmpty && model.keptPassword == nil)
    #expect(model.passwordChanged(to: "") == .stand)
  }

  @Test("Closing the passkey sheet says nothing")
  func closedPasskeySheet() async {
    Container.shared.passkeySheet.register { ClosedSheet() }
    let model = model([Self.passkeyLogin: [(200, Self.passkeyOptions)]])
    await model.signInWithPasskey()
    #expect(model.problem == nil && model.step == .main)
  }

  @Test("A rate limit's banner waits as long as tickr.bot said, and names no time when it said none")
  func rateLimitWait() {
    let named = AccountError.refused(code: "too_many_login_attempts", message: "", retryAfter: Self.fifteenMinutes)
    #expect(SignInProblem.of(named) == .tooMany(wait: Self.fifteenMinutes))
    #expect(SignInProblem.of(AccountError.refused(code: "too_many_login_attempts", message: "")) == .tooMany(wait: nil))
  }

  /// tickr.bot's login_failed window (5 per 15 min), in seconds.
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
    // A one-character password followed by the same character, in one write or after the emptying.
    #expect(PasswordKeep.after(kept: "a", typed: "a") == .replace("aa"))
  }

  @Test("Plain typing, a paste and an empty kept password stand as typed")
  func typingStands() {
    #expect(PasswordKeep.after(kept: "made-up", typed: "made-upc") == .stand)
    #expect(PasswordKeep.after(kept: "made-up", typed: "pasted secret") == .stand)
    #expect(PasswordKeep.after(kept: "", typed: "c") == .stand)
    #expect(PasswordKeep.after(kept: "made-up", typed: "made-up") == .keep)
  }

  /// What the secure field does on iOS: its setter writes, then `onChange` sees a change.
  @discardableResult
  func write(_ typed: String, into model: SignInModel) -> (sameKey: Bool, decision: PasswordKeep.Decision?) {
    let before = model.password
    let sameKey = model.writeHidden(typed)
    return (sameKey, typed == before ? nil : model.passwordChanged(to: typed))
  }

  @Test("The model keeps the password only between the eye hiding it and the next key")
  func modelGuard() {
    let model = SignInModel(device: .iPhone, ended: nil)
    model.password = "old"
    model.passwordHidden()
    #expect(write("n", into: model).decision == .replace("oldn"))
    #expect(model.password == "oldn" && model.keptPassword == nil)
    #expect(write("oldnx", into: model).decision == .stand && model.password == "oldnx")

    model.passwordHidden()
    #expect(write("", into: model).decision == .waitForKey && model.password.isEmpty)
    model.turnEnded(after: "oldnx")
    #expect(model.password == "oldn" && model.keptPassword == nil)

    model.passwordHidden()
    model.dropKeptPassword()
    #expect(write("n", into: model).decision == .stand && model.password == "n")

    model.passwordHidden()
    model.show(.forgot)
    #expect(model.keptPassword == nil)
  }

  @Test("The same character after a one-character password is a key, in one write or two")
  func sameCharacter() {
    let model = SignInModel(device: .iPhone, ended: nil)
    model.password = "a"
    model.passwordHidden()
    let oneWrite = write("a", into: model)
    #expect(oneWrite.sameKey && oneWrite.decision == nil)
    model.sameKeyCame()
    #expect(model.password == "aa" && model.keptPassword == nil)

    model.password = "a"
    model.passwordHidden()
    #expect(write("", into: model).decision == .waitForKey)
    #expect(write("a", into: model).decision == .replace("aa"))
    model.sameKeyCame()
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

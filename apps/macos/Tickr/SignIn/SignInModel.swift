import Foundation
import Observation
import TickrKit

/// The numbers of a code step the screen shows. The authenticator code has six digits (RFC 6238
/// as the sign-in service uses it); the emailed code's lifetime and tries
/// are the screen's own until the service sends codes (its `[email]` section names them then).
enum SignInLimits {
  /// Digits of an emailed code and of an authenticator code.
  static let codeLength = 6
  /// Seconds the screen counts an emailed code down from.
  static let codeLifetime: TimeInterval = 900
  /// Wrong emailed codes the screen takes before it asks for a new one.
  static let codeAttempts = 3
  /// Seconds between the code pill's countdown ticks.
  static let tick: Duration = .seconds(1)
}

/// The sign-in screens' state and steps (mockup v174): a passkey, email and password, or an
/// emailed code; then a second step when the account asks for one; then the bot's tokens for this
/// device (`AccountSignIn.botSession`, kept by `BotSession`), and `SignInState` turns the app to
/// its screens. A way the sign-in service does not list, or lists but this build has no route
/// for (`SignInMethods`: today an emailed code, a password reset, a passkey or recovery code as the
/// second step), stays on the card, disabled, says "Not available yet" and sends nothing. Each way in starts a new sign-in; going back drops the one half done.
@MainActor
@Observable
final class SignInModel {
  enum Step: Equatable { case main, code, twoStep, recovery, forgot, sent }
  /// What is being sent: its button shows the spinner and the others wait.
  enum Action: Equatable { case passkey, password, requestCode, confirmCode, verify, reset }

  let device: SignInDevice
  private(set) var step: Step = .main
  var email = ""
  var password = ""
  var code = ""
  var recoveryCode = ""
  var showsPassword = false
  /// The card's field with the cursor, nil for none (`SignInCard`'s focus); the iPhone column
  /// scrolls it into view when the keyboard rises.
  var focusedField: SignInFieldID?
  /// The password as the eye hid it while it was being typed: iOS empties a secure field at the
  /// first key after it takes the cursor, and `passwordChanged` acts on that key as the dots on
  /// screen suggest (`PasswordKeep`). Nil once that key came, another field took the cursor, the
  /// password was shown, or the model emptied it.
  private(set) var keptPassword: String?
  private(set) var busy: Action?
  private(set) var problem: SignInProblem?
  /// When the emailed code was sent, for its expiry pill.
  private(set) var codeSentAt: Date?
  private(set) var attemptsLeft = SignInLimits.codeAttempts
  /// The second steps the account offers.
  private(set) var factors: [SecondFactor] = []
  /// The ways in this app can take now (`SignInMethods`); the others are drawn disabled.
  private(set) var methods = SignInMethods.unconfirmed

  @ObservationIgnored private var account: AccountSignIn?
  @ObservationIgnored @Injected(\.botSession) private var session
  @ObservationIgnored @Injected(\.now) private var now
  @ObservationIgnored @Injected(\.passkeySheet) private var passkeys

  init(device: SignInDevice, ended: SignInEnd?) {
    self.device = device
    problem = ended.map(SignInProblem.ended)
  }

  /// The email as the sign-in service takes it.
  private var address: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
  /// "Sign in" with email and password: only where the service takes passwords.
  var canSignIn: Bool { methods.password && !address.isEmpty && !password.isEmpty && busy == nil }
  /// "Sign in with passkey": only where the service takes passkeys.
  var canUsePasskey: Bool { methods.passkey && busy == nil }
  var canRequestCode: Bool { !address.isEmpty && busy == nil }
  /// "Email me a sign-in code" and "Resend code": only where the service sends codes.
  var canEmailCode: Bool { methods.emailCode && canRequestCode }
  /// "Forgot password?": only where the service resets passwords.
  var canReset: Bool { methods.passwordReset && canRequestCode }
  /// The second step by passkey, or by a recovery code: the account has it and the service takes it.
  var offersPasskeyStep: Bool { methods.secondStepPasskey && factors.contains(.passkey) }
  var offersRecoveryStep: Bool { methods.secondStepRecovery && factors.contains(.recoveryCode) }
  /// The code with the spaces and dashes a paste brings dropped.
  var digits: String { code.filter(\.isNumber) }
  var canConfirmCode: Bool { digits.count == SignInLimits.codeLength && busy == nil && attemptsLeft > .zero }
  var canVerify: Bool {
    busy == nil && (step == .recovery ? !recoveryCode.trimmingCharacters(in: .whitespaces).isEmpty
      : digits.count == SignInLimits.codeLength)
  }

  /// Seconds the emailed code has left at `moment`; zero once it ran out.
  func codeSecondsLeft(at moment: Date) -> Int {
    guard let codeSentAt else { return .zero }
    return max(.zero, Int((SignInLimits.codeLifetime - moment.timeIntervalSince(codeSentAt)).rounded(.up)))
  }

  // MARK: Ways in

  /// Which ways in this app can take now: those the service lists that this build has a route
  /// for. Unread (unreachable, an older service), the screen keeps `SignInMethods.unconfirmed`.
  func readMethods() async {
    let account = Container.shared.accountSignIn(device.client)
    if let served = try? await account.methods() { methods = served }
  }

  func signInWithPasskey() async {
    guard canUsePasskey else { return }
    await run(.passkey) { account in
      let challenge = try await account.passkeyChallenge()
      let assertion = try await self.passkeys.assertion(for: challenge)
      return try await account.signIn(passkey: assertion)
    }
  }

  func signInWithPassword() async {
    guard canSignIn else { return }
    let email = address
    let password = password
    await run(.password) { account in try await account.signIn(email: email, password: password) }
  }

  /// "Email me a sign-in code" and "Resend code": a new code, a new count of tries.
  func requestCode() async {
    guard canEmailCode else { return }
    let email = address
    await run(.requestCode) { account in try await account.requestCode(email: email) }
  }

  func confirmCode() async {
    guard canConfirmCode, let account else { return }
    guard codeSecondsLeft(at: now()) > .zero else {
      problem = .codeExpired
      return
    }
    let digits = digits
    await send(.confirmCode, on: account) { try await account.confirmCode(digits) }
    if problem == .codeWrong {
      attemptsLeft -= 1
      code = ""
      if attemptsLeft == .zero { problem = .codeExpired }
    } else if problem == .codeExpired {
      attemptsLeft = .zero
    }
  }

  /// The second step with the authenticator's code, or a recovery code on that step.
  func verify() async {
    guard canVerify, let account else { return }
    let value = step == .recovery ? recoveryCode.trimmingCharacters(in: .whitespaces) : digits
    await send(.verify, on: account, secondStep: true) { try await account.secondFactor(code: value) }
    if problem == .authenticatorWrong { code = "" }
  }

  func verifyWithPasskey() async {
    guard busy == nil, offersPasskeyStep, let account else { return }
    await send(.passkey, on: account, secondStep: true) {
      let challenge = try await account.secondFactorPasskeyChallenge()
      let assertion = try await self.passkeys.assertion(for: challenge)
      return try await account.secondFactor(passkey: assertion)
    }
  }

  func sendReset() async {
    guard canReset else { return }
    let email = address
    let account = Container.shared.accountSignIn(device.client)
    busy = .reset
    defer { busy = nil }
    do {
      try await account.requestPasswordReset(email: email)
      problem = nil
      step = .sent
    } catch {
      problem = SignInProblem.of(error)
    }
  }

  // MARK: Moving between steps

  func show(_ next: Step) {
    problem = nil
    dropKeptPassword()
    if next == .twoStep || next == .recovery { code = "" }
    step = next
  }

  /// The back capsule: the recovery step goes back to the second step, every other step to the
  /// sign-in, dropping a half-done one.
  func back() {
    if step == .recovery {
      show(.twoStep)
      return
    }
    dropAccount()
    code = ""
    show(.main)
  }

  private func dropAccount() {
    guard let account else { return }
    self.account = nil
    Task { await account.forget() }
  }

  // MARK: The hidden password

  /// The eye hid the password while it was being typed: the next key in the hidden field is the
  /// one iOS would empty it at.
  func passwordHidden() {
    keptPassword = password.isEmpty ? nil : password
  }

  /// The password was shown, or another field took the cursor.
  func dropKeptPassword() {
    keptPassword = nil
  }

  /// The hidden field's text changed to `typed` (`onChange` on iOS). Returns `.waitForKey` when
  /// the field was emptied: the caller then calls `turnEnded(after:)` at the end of this turn.
  @discardableResult
  func passwordChanged(to typed: String) -> PasswordKeep.Decision {
    guard let kept = keptPassword else { return .stand }
    let decision = PasswordKeep.after(kept: kept, typed: typed)
    switch decision {
    case .keep, .waitForKey: break
    case .stand: dropKeptPassword()
    case .replace(let whole):
      dropKeptPassword()
      password = whole
    }
    return decision
  }

  /// The end of the turn in which the hidden field was emptied: no key came with it, so it was a
  /// delete.
  func turnEnded(after kept: String) {
    guard keptPassword == kept, case .replace(let whole) = PasswordKeep.afterTurn(kept: kept, typed: password)
    else { return }
    dropKeptPassword()
    password = whole
  }

  // MARK: Steps

  /// A first step: a new sign-in.
  private func run(_ action: Action, _ first: @escaping (AccountSignIn) async throws -> AccountStep) async {
    guard busy == nil else { return }
    dropAccount()
    let account = Container.shared.accountSignIn(device.client)
    self.account = account
    await send(action, on: account) { try await first(account) }
  }

  private func send(
    _ action: Action, on account: AccountSignIn, secondStep: Bool = false,
    _ step: @escaping () async throws -> AccountStep
  ) async {
    busy = action
    defer { busy = nil }
    do {
      let next = try await step()
      problem = nil
      try await advance(next, on: account)
    } catch {
      problem = SignInProblem.of(error, secondStep: secondStep)
    }
  }

  private func advance(_ next: AccountStep, on account: AccountSignIn) async throws {
    switch next {
    case .codeSent:
      codeSentAt = now()
      attemptsLeft = SignInLimits.codeAttempts
      code = ""
      step = .code
    case .secondFactor(let offered):
      factors = offered
      code = ""
      recoveryCode = ""
      if offered.contains(.authenticator) {
        step = .twoStep
      } else if offersPasskeyStep {
        step = .twoStep
        await verifyWithPasskey()
      } else if offersRecoveryStep {
        step = .recovery
      } else {
        throw AccountError.notOffered
      }
    case .signedIn:
      try await finish(on: account)
    }
  }

  /// The service signed in: the bot's tokens for this device for its grant, kept; the grant is
  /// dropped (`AccountSignIn.botSession`).
  private func finish(on account: AccountSignIn) async throws {
    self.account = nil
    let answer = try await account.botSession(name: device.botName)
    guard await session.signedIn(answer.session, key: answer.key, stepUp: answer.stepUp, bot: answer.bot) else {
      problem = .keychain
      return
    }
    dropKeptPassword()
    password = ""
    Container.shared.signInState().signedIn(email: answer.email)
  }
}

/// The first key in the hidden password field after the eye hid it (`SignInModel.keptPassword`).
/// iOS empties a secure field at that key; it acts instead as the dots on screen suggest: a
/// character goes after the password, a delete takes its last character. iOS may report the
/// emptying and a typed character as two changes in one turn, so an emptied field waits for the
/// end of the turn. Text that grows from the kept password is plain typing, and anything
/// else (a paste, AutoFill) stands.
enum PasswordKeep {
  enum Decision: Equatable {
    /// The text stands as typed and the guard ends.
    case stand
    /// The kept password written back unchanged: no key yet, the guard stays.
    case keep
    /// The field was emptied: decide at the end of the turn (`afterTurn`).
    case waitForKey
    /// The password becomes this.
    case replace(String)
  }

  /// The field wrote `typed` while `kept` was kept.
  static func after(kept: String, typed: String) -> Decision {
    guard !kept.isEmpty else { return .stand }
    if typed.isEmpty { return .waitForKey }
    if typed.count == 1 { return .replace(kept + typed) }
    return typed == kept ? .keep : .stand
  }

  /// At the end of the turn the field was emptied in, its text is `typed`: still empty means a
  /// delete.
  static func afterTurn(kept: String, typed: String) -> Decision {
    typed.isEmpty ? .replace(String(kept.dropLast())) : .stand
  }
}

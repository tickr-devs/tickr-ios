import Foundation
import Observation
import TickrKit

/// The numbers of the code step the screen shows.
enum SignInLimits {
  /// Digits of an authenticator code (RFC 6238 as the sign-in service uses it).
  static let codeLength = 6
}

/// A page of tickr.bot the sign-in opens in a sheet (`SiteSheet`, boards PSU*Forgot): recovery
/// and setup live on the site, which asks for the email link, the waits and the new factors. Each
/// case's raw value is the page's path on the site.
enum SiteLink: String, Identifiable {
  /// "Forgot password?": an emailed link, then the authenticator code and a new password.
  case forgot = "account/forgot"
  /// "Can't sign in?": the ways back the service lists.
  case help = "account/help"
  /// "No access to the authenticator?": the page that explains the account's recovery (the email
  /// link and a wait) and leads on to its start.
  case recover = "account/noauth"
  /// "Open tickr.bot" on "Finish setting up": the site's sign-in, where the passkey gets a new setup
  /// token and the remaining steps go on.
  case setup = "login"

  var id: String { rawValue }

  /// The site's address; each page is its path.
  static let site = URL(string: "https://tickr.bot")!

  var url: URL { Self.site.appending(path: rawValue) }

  /// Whether the sheet may load `url`: tickr.bot itself, over https.
  static func allows(_ url: URL?) -> Bool {
    url?.scheme == site.scheme && url?.host() == site.host()
  }
}

/// The sign-in screens' state and steps (boards PSUiPhoneSignIn, PSUMacSignIn, PSUiPadSignIn): a
/// passkey, or email and password and then the authenticator app's code; then the bot's tokens
/// for this device (`AccountSignIn.botSession`, kept by `BotSession`), and `SignInState` turns the
/// app to its screens. The card shows only the ways the sign-in service lists (`SignInMethods`);
/// a lost password or account is recovered on tickr.bot, opened in a sheet (`SiteLink`). An
/// account whose setup is not finished gets "Finish setting up" (board PSU*Finish). Each way in
/// starts a new sign-in; going back drops the one half done.
@MainActor
@Observable
final class SignInModel {
  enum Step: Equatable { case main, twoStep, finish }
  /// What is being sent: its button shows the spinner and the others wait.
  enum Action: Equatable { case passkey, password, verify }

  let device: SignInDevice
  private(set) var step: Step = .main {
    // A new step draws new fields (`SignInStep` swaps the card whole), so no cursor stays in one.
    didSet { if step != oldValue { focusedField = nil } }
  }
  var email = ""
  var password = ""
  var code = ""
  var showsPassword = false
  /// The tickr.bot page open in a sheet, nil for none.
  var opened: SiteLink?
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
  /// The ways in this app can take now (`SignInMethods`); the card shows only these.
  private(set) var methods = SignInMethods.unconfirmed

  @ObservationIgnored private var account: AccountSignIn?
  @ObservationIgnored @Injected(\.botSession) private var session
  @ObservationIgnored @Injected(\.passkeySheet) private var passkeys

  init(device: SignInDevice, ended: SignInEnd?) {
    self.device = device
    problem = ended.map(SignInProblem.ended)
  }

  /// The email as the sign-in service takes it.
  var address: String { email.trimmingCharacters(in: .whitespacesAndNewlines) }
  /// "Sign in" with email and password: only where the service takes passwords.
  var canSignIn: Bool { methods.password && !address.isEmpty && !password.isEmpty && busy == nil }
  /// "Sign in with passkey": only where the service takes passkeys.
  var canUsePasskey: Bool { methods.passkey && busy == nil }
  /// The service lists no way in this build knows: the card says the app needs an update.
  var noWayIn: Bool { !methods.passkey && !methods.password }
  /// The code with the spaces and dashes a paste brings dropped.
  var digits: String { code.filter(\.isNumber) }
  var canVerify: Bool { busy == nil && digits.count == SignInLimits.codeLength }

  // MARK: Ways in

  /// Which ways in this app can take now: those the service lists that this build knows.
  /// Unread (unreachable, an older service), the screen keeps `SignInMethods.unconfirmed`.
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

  /// The second step with the authenticator's code.
  func verify() async {
    guard canVerify, let account else { return }
    let value = digits
    await send(.verify, on: account) { try await account.secondFactor(code: value) }
    if problem == .authenticatorWrong { code = "" }
  }

  /// "Use passkey instead" on the code step: a new sign-in with the passkey.
  func usePasskeyInstead() async {
    back()
    await signInWithPasskey()
  }

  /// Open `link` in the sheet.
  func open(_ link: SiteLink) {
    opened = link
  }

  // MARK: Moving between steps

  func show(_ next: Step) {
    problem = nil
    dropKeptPassword()
    if next == .twoStep { code = "" }
    step = next
  }

  /// The back capsule, and "Use another account": back to the sign-in, dropping a half-done one.
  func back() {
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
    _ action: Action, on account: AccountSignIn, _ step: @escaping () async throws -> AccountStep
  ) async {
    busy = action
    defer { busy = nil }
    do {
      let next = try await step()
      problem = nil
      try await advance(next, on: account)
    } catch let error as AccountError where error.refusal == .setupRequired {
      dropAccount()
      show(.finish)
    } catch {
      problem = SignInProblem.of(error)
    }
  }

  private func advance(_ next: AccountStep, on account: AccountSignIn) async throws {
    switch next {
    case .authenticatorCode:
      code = ""
      step = .twoStep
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

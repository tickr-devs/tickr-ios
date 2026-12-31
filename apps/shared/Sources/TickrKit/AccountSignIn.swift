import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Signing in with the owner's account on the app's own screens, at the bot's own
/// sign-in service (tickr-auth, `/auth/v1` on the bot's address; the bot repo's docs/auth.md).
/// The ways in: a passkey, or email and password followed by an authenticator app's code (a
/// password alone never signs in). Each finished way in returns a one-minute grant for the bot,
/// which the bot trades for this device's tokens (`APIClient.signIn`, `BotSession`); the grant
/// is dropped right after, whatever happened.
///
/// One instance per sign-in attempt. The pending password step and the grant live in memory only
/// and are never logged. The service sends codes, not words: each refusal is shown in the
/// person's language from `AccountError.Refusal`.
public actor AccountSignIn {
  /// The sign-in service's routes, below the bot's address.
  static let servicePath = "auth/v1"
  static let challengePath = "passkey/challenge"
  static let passkeySignInPath = "passkey/sign-in"
  static let passwordSignInPath = "password/sign-in"
  static let totpSignInPath = "totp/sign-in"
  static let methodsPath = "methods"
  /// Header and body keys of the service.
  static let contentTypeHeader = "Content-Type"
  static let acceptHeader = "accept"
  static let json = "application/json"
  static let emailKey = "email"
  static let passwordKey = "password"
  static let codeKey = "code"
  static let credentialKey = "credential"
  static let clientKey = "client"
  static let pendingKey = "pending"
  static let post = "POST"
  /// HTTP status of a done step.
  static let ok = 200
  /// The only second step the service offers after a password.
  static let totpStep = "totp"

  /// Which app signs in: the service's client of that name.
  public enum Client: String, Sendable {
    case ios = "tickr-ios"
    case mac = "tickr-mac"
  }

  private let client: Client
  private let transport: any APITransport
  private let keys: any DeviceKeys
  private let stepUpKeys: any StepUpKeys
  private let attester: any DeviceAttester
  private let proofWait: Duration
  private let now: @Sendable () -> Date
  private var pending: String?
  private var signedIn: GrantAnswer?

  public init(
    client: Client, transport: any APITransport, keys: any DeviceKeys, stepUpKeys: any StepUpKeys,
    attester: any DeviceAttester, proofWait: Duration = StepUpProof.longestWait, now: @escaping @Sendable () -> Date
  ) {
    self.client = client
    self.transport = transport
    self.keys = keys
    self.stepUpKeys = stepUpKeys
    self.attester = attester
    self.proofWait = proofWait
    self.now = now
  }

  // MARK: Ways in

  /// The ways in the service lists (`POST methods`) that this build has a route for
  /// (`SignInMethods`); the screen shows every other way as not available yet.
  public func methods() async throws(AccountError) -> SignInMethods {
    let answer: MethodsAnswer = try await send(Self.methodsPath, [:])
    return SignInMethods(names: Set(answer.methods))
  }

  /// The challenge for a passkey sign-in, for the system's passkey sheet.
  public func passkeyChallenge() async throws(AccountError) -> PasskeyChallenge {
    let answer: ChallengeAnswer = try await send(Self.challengePath, [Self.clientKey: client.rawValue])
    return try PasskeyChallenge(challenge: answer.challenge, relyingParty: answer.rpId)
  }

  /// Sign in with the passkey the system's sheet returned for `passkeyChallenge`.
  public func signIn(passkey: PasskeyAssertion) async throws(AccountError) -> AccountStep {
    let grant: GrantAnswer = try await send(Self.passkeySignInPath, [Self.credentialKey: passkey.credential])
    guard !grant.grant.isEmpty else { throw .unreadable }
    signedIn = grant
    return .signedIn
  }

  /// The password step; the service always asks for the authenticator code next.
  public func signIn(email: String, password: String) async throws(AccountError) -> AccountStep {
    let answer: PendingAnswer = try await send(
      Self.passwordSignInPath,
      [Self.emailKey: email, Self.passwordKey: password, Self.clientKey: client.rawValue])
    guard answer.secondStep == Self.totpStep, !answer.pending.isEmpty else { throw .unreadable }
    pending = answer.pending
    return .secondFactor([.authenticator])
  }

  /// No emailed codes at this service: this build has no route for it, so the screen keeps it disabled
  /// (`SignInMethods.built`).
  public func requestCode(email: String) async throws(AccountError) -> AccountStep {
    throw .notOffered
  }

  /// No emailed codes at this service: this build has no route for it, so the screen keeps it disabled
  /// (`SignInMethods.built`).
  public func confirmCode(_ code: String) async throws(AccountError) -> AccountStep {
    throw .notOffered
  }

  /// The second step after the password: the authenticator app's current code.
  public func secondFactor(code: String) async throws(AccountError) -> AccountStep {
    guard let pending else { throw .notOffered }
    let grant: GrantAnswer = try await send(Self.totpSignInPath, [Self.pendingKey: pending, Self.codeKey: code])
    guard !grant.grant.isEmpty else { throw .unreadable }
    signedIn = grant
    self.pending = nil
    return .signedIn
  }

  /// No passkey as a second step at this service: this build has no route for it, so the screen keeps it disabled
  /// (`SignInMethods.built`).
  public func secondFactorPasskeyChallenge() async throws(AccountError) -> PasskeyChallenge {
    throw .notOffered
  }

  /// No passkey as a second step at this service: this build has no route for it, so the screen keeps it disabled
  /// (`SignInMethods.built`).
  public func secondFactor(passkey: PasskeyAssertion) async throws(AccountError) -> AccountStep {
    throw .notOffered
  }

  /// No password reset by email at this service: this build has no route for it, so the screen keeps it disabled
  /// (`SignInMethods.built`).
  public func requestPasswordReset(email: String) async throws(AccountError) {
    throw .notOffered
  }

  // MARK: The bot

  /// Once signed in: this device's tokens from the account's own bot under `name` for the grant, with the
  /// account's email for "Signed in as" and the new key it proved to the bot (`DeviceKey.stored`),
  /// if it can keep one, and likewise its new Face ID or Touch ID key (`StepUpProof`). The grant
  /// is dropped afterwards in every case, the bot's refusal included.
  public func botSession(name: String) async throws -> SignedIn {
    defer { forget() }
    guard let grant = signedIn else { throw AccountError.notOffered }
    let stepUp = await StepUpProof.make(grant: grant.grant, keys: stepUpKeys, attester: attester, wait: proofWait)
    let key = keys.make()
    let sender: any APITransport = key.map { ProvenTransport(base: transport, key: $0, now: now) } ?? transport
    let answer = try await APIClient(baseURL: grant.bot ?? BotAddress.url, transport: sender)
      .signIn(grant: grant.grant, name: DeviceName.of(name), stepUp: stepUp)
    return SignedIn(session: answer, email: grant.email, key: key?.stored, stepUp: stepUp?.key, bot: grant.bot)
  }

  /// Drop what this attempt holds (a pending password step, a grant). The service keeps no
  /// session for the app, so nothing is sent. Also for a sign-in left half way.
  public func forget() {
    pending = nil
    signedIn = nil
  }

  // MARK: Requests

  private func send<Answer: Decodable>(_ path: String, _ body: [String: Any]) async throws(AccountError) -> Answer {
    var request = URLRequest(
      url: BotAddress.url.appendingPathComponent(Self.servicePath).appendingPathComponent(path))
    request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
    request.httpMethod = Self.post
    request.httpBody = (try? JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])) ?? Data()
    request.setValue(Self.json, forHTTPHeaderField: Self.acceptHeader)
    request.setValue(Self.json, forHTTPHeaderField: Self.contentTypeHeader)
    let (data, status, retryAfter) = try await exchange(request)
    guard status == Self.ok else {
      let code = (try? JSONDecoder().decode(Refused.self, from: data))?.error
      throw .refused(code: code, message: String(localized: AccountError.Refusal(code).words),
        retryAfter: retryAfter)
    }
    guard let answer = try? JSONDecoder().decode(Answer.self, from: data) else { throw .unreadable }
    return answer
  }

  /// The answer's body, status and `Retry-After` seconds (absent, or not a number of seconds: nil).
  private func exchange(_ request: URLRequest) async throws(AccountError) -> (Data, Int, Int?) {
    do {
      let (data, response) = try await transport.response(to: request)
      guard let http = response as? HTTPURLResponse else { throw AccountError.unreadable }
      return (data, http.statusCode, http.value(forHTTPHeaderField: APIClient.retryAfterHeader).flatMap { Int($0) })
    } catch let error as AccountError {
      throw error
    } catch {
      throw .unreachable(error.localizedDescription)
    }
  }

  // MARK: Answers

  struct ChallengeAnswer: Decodable {
    let challenge: String
    let rpId: String
    enum CodingKeys: String, CodingKey {
      case challenge
      case rpId = "rp_id"
    }
  }

  struct PendingAnswer: Decodable {
    let pending: String
    let secondStep: String
    enum CodingKeys: String, CodingKey {
      case pending
      case secondStep = "second_step"
    }
  }

  struct GrantAnswer: Decodable {
    let grant: String
    let email: String
    /// The account's own bot (`BotAddress.origin`), the only one that takes the grant; nil from a
    /// service that names none.
    let bot: URL?

    enum CodingKeys: String, CodingKey {
      case grant, email, bot
    }

    init(from decoder: Decoder) throws {
      let c = try decoder.container(keyedBy: CodingKeys.self)
      grant = try c.decode(String.self, forKey: .grant)
      email = try c.decode(String.self, forKey: .email)
      bot = try c.decodeIfPresent(String.self, forKey: .bot).map { text in
        guard let origin = BotAddress.origin(text) else {
          throw DecodingError.dataCorruptedError(forKey: .bot, in: c, debugDescription: CodingKeys.bot.rawValue)
        }
        return origin
      }
    }
  }

  struct Refused: Decodable { let error: String }

  struct MethodsAnswer: Decodable { let methods: [String] }
}

/// The ways in this app can take now: the names the sign-in service lists at `POST methods` that
/// this build also has a route for (`built`). Any other way stays on the screen, disabled: one the
/// service does not list yet, or one it lists that comes to the app with a later build.
public struct SignInMethods: Equatable, Sendable {
  /// The service's names (the bot repo's docs/auth.md, "Routes").
  public static let passkeyName = "passkey"
  public static let passwordName = "password"
  public static let emailCodeName = "email_code"
  public static let passwordResetName = "password_reset"
  public static let secondStepPasskeyName = "second_step_passkey"
  public static let secondStepRecoveryName = "second_step_recovery_code"

  /// Until the service has answered: its two ways in that every release has (each call still
  /// gets the service's own answer); every other option stays disabled.
  public static let unconfirmed = SignInMethods(names: [passkeyName, passwordName])

  /// The ways this build has routes for (`AccountSignIn`).
  public static let built: Set<String> = [passkeyName, passwordName]

  public let names: Set<String>

  /// `listed`: the service's names; only those this build has stay.
  public init(names listed: Set<String>) {
    names = listed.intersection(Self.built)
  }

  public var passkey: Bool { names.contains(Self.passkeyName) }
  public var password: Bool { names.contains(Self.passwordName) }
  public var emailCode: Bool { names.contains(Self.emailCodeName) }
  public var passwordReset: Bool { names.contains(Self.passwordResetName) }
  public var secondStepPasskey: Bool { names.contains(Self.secondStepPasskeyName) }
  public var secondStepRecovery: Bool { names.contains(Self.secondStepRecoveryName) }
}

/// Where a sign-in stands after a step.
public enum AccountStep: Equatable, Sendable {
  /// Signed in: next, `AccountSignIn.botSession`.
  case signedIn
  /// The account asks for a second step, by one of these.
  case secondFactor([SecondFactor])
  /// A code is on its way to the email address (not offered by this service).
  case codeSent
}

/// A second step a sign-in may ask for.
public enum SecondFactor: String, Equatable, Sendable {
  case authenticator = "totp"
  case passkey = "webauthn"
  case recoveryCode = "recovery_codes"
}

/// Why a sign-in step did not go through.
public enum AccountError: Error, Equatable, Sendable {
  /// The service refused: its code (`Refusal`), the words shown for it in the person's language
  /// and `retryAfter`, the seconds of its `Retry-After` header when it sent one.
  case refused(code: String?, message: String, retryAfter: Int? = nil)
  /// A step this service does not offer (emailed codes, password reset, a passkey or recovery
  /// code as the second step).
  case notOffered
  /// The sign-in service could not be reached.
  case unreachable(String)
  /// An answer this app cannot read.
  case unreadable
}

extension AccountError {
  /// What the person reads.
  public var text: String {
    switch self {
    case .refused(_, let words, _): words
    case .notOffered: String(localized: L10n.accountNotOffered)
    case .unreachable: String(localized: L10n.accountUnreachable)
    case .unreadable: String(localized: L10n.signInBadAnswer)
    }
  }
}

extension AccountError {
  /// The refusals the sign-in screen tells apart, by the service's codes.
  public enum Refusal: Equatable, Sendable {
    case wrongPassword, tooMany, wrongCode, wrongPasskey, busy, other

    /// The service's codes (`{"error": code}`).
    static let wrongPasswordCode = "password_refused"
    static let tooManyCode = "rate_limited"
    static let wrongCodeCode = "code_refused"
    static let wrongPasskeyCode = "passkey_refused"
    static let busyCode = "busy"

    init(_ code: String?) {
      switch code {
      case Self.wrongPasswordCode: self = .wrongPassword
      case Self.tooManyCode: self = .tooMany
      case Self.wrongCodeCode: self = .wrongCode
      case Self.wrongPasskeyCode: self = .wrongPasskey
      case Self.busyCode: self = .busy
      default: self = .other
      }
    }

    /// The words shown for it where a screen has none of its own (the service sends none).
    var words: LocalizedStringResource {
      self == .busy ? L10n.accountBusy : L10n.signInBadAnswer
    }
  }

  /// Which refusal this is, for a refused value; nil for every other error.
  public var refusal: Refusal? {
    guard case .refused(let code, _, _) = self else { return nil }
    return Refusal(code)
  }
}

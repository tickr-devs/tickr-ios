import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// POST /session and POST /session/refresh on the remote port: a signed-in device's token pair,
/// answered once. The access token is the bearer token until `accessExpiresIn` seconds from the
/// answer; the refresh token buys the next pair until `refreshExpiresIn` (docs/api.md).
public struct SessionV1: Codable, Hashable, Sendable {
  public let accessToken: String
  public let accessExpiresIn: Int
  public let refreshToken: String
  public let refreshExpiresIn: Int
  public let apiVersion: Int
  /// Whether this device has a Face ID or Touch ID key registered for live-on; nil from an older
  /// API.
  public let stepUpKey: Bool?
  /// Whether Apple confirmed that key, which turning live trading on asks for; nil from an older API.
  public let stepUpAttested: Bool?
  /// Whether the refresh token is bound to a key this device proved at sign-in: it then stays the
  /// same at every renewal. Nil from an older API, which replaces it each time.
  public let refreshBound: Bool?

  enum CodingKeys: String, CodingKey {
    case stepUpKey = "step_up_key"
    case stepUpAttested = "step_up_attested"
    case refreshBound = "refresh_bound"
    case accessToken = "access_token"
    case accessExpiresIn = "access_expires_in"
    case refreshToken = "refresh_token"
    case refreshExpiresIn = "refresh_expires_in"
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    accessToken = try c.decode(String.self, forKey: .accessToken)
    accessExpiresIn = try c.decode(Int.self, forKey: .accessExpiresIn)
    refreshToken = try c.decode(String.self, forKey: .refreshToken)
    refreshExpiresIn = try c.decode(Int.self, forKey: .refreshExpiresIn)
    stepUpKey = try c.decodeIfPresent(Bool.self, forKey: .stepUpKey)
    stepUpAttested = try c.decodeIfPresent(Bool.self, forKey: .stepUpAttested)
    refreshBound = try c.decodeIfPresent(Bool.self, forKey: .refreshBound)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(accessToken, forKey: .accessToken)
    try c.encode(accessExpiresIn, forKey: .accessExpiresIn)
    try c.encode(refreshToken, forKey: .refreshToken)
    try c.encode(refreshExpiresIn, forKey: .refreshExpiresIn)
    try c.encode(apiVersion, forKey: .apiVersion)
    if let stepUpKey { try c.encode(stepUpKey, forKey: .stepUpKey) }
    if let stepUpAttested { try c.encode(stepUpAttested, forKey: .stepUpAttested) }
    if let refreshBound { try c.encode(refreshBound, forKey: .refreshBound) }
  }
}

/// A signed-in device's two bot tokens (docs/api.md, POST /session and /session/refresh), as the
/// Keychain keeps them. Expiries are this device's clock at the answer plus the seconds the bot
/// gave, so a skew between the two clocks never matters, only the answer's travel time.
public struct BotTokens: Codable, Hashable, Sendable {
  public let accessToken: String
  public let accessExpiresAt: Date
  public let refreshToken: String
  public let refreshExpiresAt: Date
  /// What restores the key the refresh token is bound to (`DeviceKey.stored`); nil when the bot
  /// replaces the token at each renewal. Kept with the token, so neither is ever without the other.
  public let deviceKey: Data?
  /// The Face ID or Touch ID key the bot registered for this sign-in; nil when it has none.
  public let stepUp: StepUpKey?
  /// The account's own bot, which gave these tokens and is the only one they are sent to; nil when
  /// the sign-in named none (an older service): the address the request was made for.
  public let bot: URL?

  /// `key` is the one this device proved; it is kept only when the bot bound the token to it.
  public init(_ answer: SessionV1, receivedAt now: Date, key: Data? = nil, stepUp: StepUpKey? = nil, bot: URL? = nil) {
    self.stepUp = stepUp
    self.bot = bot
    deviceKey = answer.refreshBound == true ? key : nil
    accessToken = answer.accessToken
    accessExpiresAt = now.addingTimeInterval(TimeInterval(answer.accessExpiresIn))
    refreshToken = answer.refreshToken
    refreshExpiresAt = now.addingTimeInterval(TimeInterval(answer.refreshExpiresIn))
  }
}

/// Why a sign-in ended on its own (not by signing out here): what the sign-in screen says.
extension BotTokens {
  /// The pair kept in `keychain`; nil without one, or for a token the pairing left (not a pair).
  public static func kept(in keychain: Keychain) -> BotTokens? {
    keychain.readToken().flatMap { try? JSONDecoder().decode(BotTokens.self, from: Data($0.utf8)) }
  }
}

public enum SignInEnd: Equatable, Sendable {
  /// It ran out, or the answer to a renewal of an unbound sign-in was lost.
  case expired
  /// The bot refused this device's tokens: signed out elsewhere or revoked.
  case revoked
}

/// Why the device has no usable access token.
public enum BotSessionError: Error, Equatable, Sendable {
  /// Not signed in, or the sign-in ended (expired, revoked, its device's key lost for good, or an
  /// unbound sign-in's renewal whose answer was lost): the owner signs in again.
  case signInAgain
  /// No answer to the renewal: it never left this device, or the sign-in is bound to the device's
  /// key, so a lost answer retired nothing. The tokens are kept, try later.
  case noAnswer(String)
  /// The key this sign-in is bound to cannot sign now, so no renewal was sent: the tokens are
  /// kept, try later.
  case keyUnusable
  /// The bot answered the renewal with a status that retires no token (a limit, a restart, a
  /// failure: anything but 200 and 401), or a bound renewal with a 200 this app cannot read: the
  /// tokens are kept, try again after `retryAfter` seconds when the bot named them (`Retry-After`,
  /// at most `ReadFailure.longestWaitSeconds`).
  case unavailable(status: Int, retryAfter: Int?)
}

extension BotSessionError: LocalizedError {
  /// HTTP status of a renewal over the bot's budget of checks from this address.
  static let tooManyRequests = 429

  public var errorDescription: String? {
    switch self {
    case .signInAgain: String(localized: L10n.sessionSignInAgain)
    case .noAnswer(let detail): String(localized: L10n.apiUnreachable(detail))
    case .keyUnusable: String(localized: L10n.sessionKeyUnusable)
    case .unavailable(let status, _):
      String(localized: status == Self.tooManyRequests ? L10n.sessionTooMany : L10n.sessionUnavailable)
    }
  }
}

/// This device's sign-in with the bot: its tokens in the Keychain, the access token handed to
/// every request (`APIClient`) and renewed once it has run out. One per app run
/// (`Container.botSession`), so two screens never renew at once: a refresh token sent twice is
/// reuse to the bot, which signs the device out.
///
/// A sign-in bound to this device's key (`BotTokens.deviceKey`) keeps one refresh token, which no
/// renewal retires: each carries a new proof by the key, and one whose answer was lost is simply
/// asked again. Any failure but the bot's 401 keeps the sign-in.
///
/// The renewal of an unbound sign-in (an older bot, or no Secure Enclave) is sent once and never
/// resent; when its answer may have been lost, the refresh token may already be retired, so the
/// device signs in again (docs/api.md) instead of guessing. An attempt that wrote no byte reached
/// no one: it is not a send, and goes once more.
public actor BotSession {
  private let keychain: Keychain
  private let transport: any APITransport
  private let keys: any DeviceKeys
  private let now: @Sendable () -> Date
  private var tokens: BotTokens?
  private var loaded = false
  private var renewing: Task<BotTokens, any Error>?
  /// Counts sign-ins and sign-outs here: a renewal answered after either belongs to a sign-in
  /// that is gone, so it keeps nothing and ends nothing.
  private var generation = 0
  /// No renewal is sent before `until`: the bot's `Retry-After` on the last one, at most
  /// `ReadFailure.longestWaitSeconds`, with its status.
  private var renewWait: (until: Date, status: Int)?
  /// Told once each time a kept sign-in ends on its own (`SignInEnd`), so the app shows the sign-in.
  private let ended: @Sendable (SignInEnd) -> Void

  public init(
    keychain: Keychain, transport: any APITransport, keys: any DeviceKeys, now: @escaping @Sendable () -> Date,
    ended: @escaping @Sendable (SignInEnd) -> Void = { _ in }
  ) {
    self.keychain = keychain
    self.transport = transport
    self.keys = keys
    self.now = now
    self.ended = ended
  }

  /// Whether a sign-in is kept (it may still have run out; `accessToken` says).
  public var isSignedIn: Bool { current() != nil }

  /// The key that signs a live trading confirmation for this sign-in, if it has one.
  public func stepUpKey() -> StepUpKey? { current()?.stepUp }

  /// The signed-in account's own bot (`BotTokens.bot`).
  func bot() -> URL? { current()?.bot }

  /// The access token for the next request, renewed first when it has run out.
  public func accessToken() async throws -> String { try await access().token }

  /// The access token for the next request, renewed first when it has run out, with its bot.
  func access() async throws -> BotAccess {
    let tokens = try await usable()
    return BotAccess(token: tokens.accessToken, bot: tokens.bot)
  }

  private func usable() async throws -> BotTokens {
    guard let held = current() else { throw BotSessionError.signInAgain }
    if now() < held.accessExpiresAt { return held }
    if let renewing { return try await renewing.value }
    guard now() < held.refreshExpiresAt else {
      end(.expired)
      throw BotSessionError.signInAgain
    }
    if let renewWait, now() < renewWait.until {
      throw BotSessionError.unavailable(status: renewWait.status,
        retryAfter: Int(renewWait.until.timeIntervalSince(now()).rounded(.up)))
    }
    return try await renewOnce(held)
  }

  /// The bot refused `token` (401): if it is still the current access token, renew once. The
  /// access token may only have run out on the bot's clock a moment early; a device the bot
  /// revoked has no refresh token left either, and its sign-in ends here.
  public func rejected(_ token: String) async {
    guard let held = current(), held.accessToken == token, renewing == nil else { return }
    _ = try? await renewOnce(held)
  }

  /// Keep the pair `bot` answered to POST /session, with the key this device proved. False when
  /// the Keychain did not keep it: then the pair is dropped and the bot is asked to sign the device
  /// out (once, never resent), so the bot lists no device this app does not hold.
  @discardableResult
  public func signedIn(
    _ answer: SessionV1, key: Data? = nil, stepUp: StepUpKey? = nil, bot: URL? = nil
  ) async -> Bool {
    generation += 1
    renewing = nil
    renewWait = nil
    // A key the bot does not say it holds signs nothing the bot would take.
    let registered = answer.stepUpKey == true ? stepUp : nil
    if store(BotTokens(answer, receivedAt: now(), key: key, stepUp: registered, bot: bot)) { return true }
    forget()
    try? await APIClient(baseURL: bot ?? BotAddress.url, token: answer.accessToken, transport: transport).signOut()
    return false
  }

  /// Forget the tokens on this device (signing out here). A renewal still in flight keeps nothing.
  public func forget() {
    generation += 1
    tokens = nil
    loaded = true
    renewing = nil
    renewWait = nil
    keychain.deleteToken()
  }

  private func end(_ why: SignInEnd) {
    forget()
    ended(why)
  }

  private func renewOnce(_ held: BotTokens) async throws -> BotTokens {
    if let renewing { return try await renewing.value }
    let task = Task { try await self.renew(held) }
    renewing = task
    defer { if renewing == task { renewing = nil } }
    return try await task.value
  }

  private func current() -> BotTokens? {
    if !loaded {
      loaded = true
      tokens = BotTokens.kept(in: keychain)
    }
    return tokens
  }

  @discardableResult
  private func store(_ new: BotTokens) -> Bool {
    tokens = new
    loaded = true
    guard let data = try? JSONEncoder().encode(new), let text = String(bytes: data, encoding: .utf8) else {
      return false
    }
    return keychain.saveToken(text)
  }

  private func renew(_ held: BotTokens) async throws -> BotTokens {
    let request = try APIClient(baseURL: held.bot ?? BotAddress.url, transport: transport)
      .refreshRequest(refreshToken: held.refreshToken)
    let started = generation
    let data: Data
    let response: URLResponse
    do {
      (data, response) = try await send(request, for: held)
    } catch {
      // Signed out or in again meanwhile: this renewal's sign-in is gone, nothing to keep or end.
      guard generation == started else { throw BotSessionError.signInAgain }
      throw failed(error, bound: held.deviceKey != nil)
    }
    guard generation == started else { throw BotSessionError.signInAgain }
    let http = response as? HTTPURLResponse
    if http == nil, held.deviceKey != nil {
      throw BotSessionError.noAnswer(URLError(.badServerResponse).localizedDescription)
    }
    if let http, http.statusCode != APIClient.ok { throw refused(http) }
    guard http != nil, let answer = try? Wire.decoder().decode(SessionV1.self, from: data) else {
      // A bound refresh token is still live: ask again later.
      if held.deviceKey != nil { throw BotSessionError.unavailable(status: APIClient.ok, retryAfter: nil) }
      // The bot answered 200, so it retired the refresh token, but the new pair is unreadable.
      end(.expired)
      throw BotSessionError.signInAgain
    }
    renewWait = nil
    let renewed = BotTokens(answer, receivedAt: now(), key: held.deviceKey,
      stepUp: answer.stepUpKey == false ? nil : held.stepUp, bot: held.bot)
    // A bound refresh token is the one the Keychain already holds, so a failed write loses nothing.
    if !store(renewed), renewed.deviceKey == nil {
      // The Keychain may still hold the refresh token the bot just retired: presented after the
      // next launch, it would read as reuse and revoke this device. Delete it and run on the pair
      // in memory; if even the delete fails, end the sign-in here.
      guard keychain.deleteToken() else {
        end(.expired)
        throw BotSessionError.signInAgain
      }
    }
    return renewed
  }

  /// The answer to `held`'s renewal, with a proof by its key when it is bound to one. A bound
  /// renewal whose connection was lost is asked once more at once, whatever was sent.
  private func send(_ request: URLRequest, for held: BotTokens) async throws -> (Data, URLResponse) {
    guard let stored = held.deviceKey else { return try await sendOnce(request, on: transport) }
    let key: any DeviceKey
    do {
      key = try keys.restore(stored)
    } catch {
      throw UnusableKey(error: error)
    }
    let proven = ProvenTransport(base: transport, key: key, now: now)
    do {
      return try await sendOnce(request, on: proven)
    } catch let error as URLError where error.code == .networkConnectionLost {
      return try await sendOnce(request, on: proven)
    }
  }

  /// The renewal's answer. A first attempt that wrote no byte (a connection that died while the
  /// app was suspended fails so on its first request) reached no one, so it is sent once more,
  /// on a new connection; a failure after any byte left is never resent.
  private func sendOnce(_ request: URLRequest, on transport: any APITransport) async throws -> (Data, URLResponse) {
    do {
      return try await transport.answerOnce(to: request)
    } catch is UnsentRequest {
      return try await transport.answerOnce(to: request)
    }
  }

  /// A renewal that got no answer: kept when it is bound or never left this device, else ended
  /// (never resent).
  private func failed(_ error: any Error, bound: Bool) -> BotSessionError {
    if error is UnusableKey {
      // Another key works, so this one is gone for good (a Mac's data moved to another Mac). None
      // works: the Secure Enclave cannot be used now, and the sign-in waits for it.
      guard canSign else { return .keyUnusable }
      end(.expired)
      return .signInAgain
    }
    if let unsent = error as? UnsentRequest { return .noAnswer(unsent.error.localizedDescription) }
    if let code = (error as? URLError)?.code, Self.neverSent.contains(code) {
      return .noAnswer(error.localizedDescription)
    }
    if bound { return .noAnswer(error.localizedDescription) }
    // The request may have reached the bot and retired the refresh token.
    end(.expired)
    return .signInAgain
  }

  /// Whether a new key of this device can sign now.
  private var canSign: Bool {
    guard let key = keys.make() else { return false }
    return (try? key.signature(of: Data())) != nil
  }

  /// A renewal the bot answered with another status than 200.
  private func refused(_ http: HTTPURLResponse) -> BotSessionError {
    if http.statusCode == APIClient.unauthorized {
      // The only answer that retires a refresh token without a new pair: revoked, reused or run out.
      end(.revoked)
      return .signInAgain
    }
    // A limit (429), a restart behind the proxy (502, 503, 504) or any other failure: the bot
    // retired nothing, so the tokens stay and the renewal waits as long as the bot asked,
    // up to the connection card's cap, so the card never counts down to a renewal still held back.
    let retryAfter = http.value(forHTTPHeaderField: APIClient.retryAfterHeader).flatMap { Int($0) }
      .map(ReadFailure.capped)
    renewWait = retryAfter.map { (now().addingTimeInterval(TimeInterval($0)), http.statusCode) }
    return .unavailable(status: http.statusCode, retryAfter: retryAfter)
  }

  /// Failures where the request never left this device, so the refresh token is still live.
  /// A failed TLS handshake (a captive Wi-Fi portal among them) sends no HTTP byte either.
  static let neverSent: Set<URLError.Code> = [
    .notConnectedToInternet, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
    .internationalRoamingOff, .dataNotAllowed, .callIsActive,
    .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
    .serverCertificateNotYetValid, .serverCertificateHasUnknownRoot, .clientCertificateRejected,
    .appTransportSecurityRequiresSecureConnection,
  ]
}

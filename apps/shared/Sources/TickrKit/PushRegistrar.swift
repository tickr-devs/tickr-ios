import CryptoKit
import Foundation
import os

/// Hands this device's APNs tokens to the bot (POST /push-token): the alert token from the app
/// delegate, and on iOS the Live Activity's push-to-start and update tokens. A token goes once
/// the app has reached the bot (an answered status read, or a refusal of this build as too old:
/// a too-old build keeps its push alerts), or from launch when the launch's connection is the
/// bot's own address with a kept sign-in (`launched`), and each token of a kind goes once to one
/// address per run; a push-to-start token goes once per address across runs too (`startSentKey`).
/// A registration counts as sent only once the bot took it: a failed one is recorded in the
/// diagnostics log and sent again when the app next comes to the front (`activated`), never in a
/// loop. The token is never logged.
@MainActor
public final class PushRegistrar {
  /// Where a refused or failed registration is recorded (subsystem `ApiText.diagnosticsSubsystem`).
  static let logCategory = "push-token"
  /// Logged once when this build registers nothing: no APNs environment in its signing profile.
  static let noIdentity = "no-aps-environment"
  /// Where the last push-to-start registration the bot took is kept across runs, as a SHA-256 of
  /// the token and the address, never the token. The bot reads a later registration of a known
  /// push-to-start token as "the activity was swiped away": a launch that sent the same token
  /// again (each run starts with nothing sent, and iOS launches the app in the background when
  /// the bot starts an activity) made the bot start a second one. `forget` clears it.
  static let startSentKey = "push-token.activity-start-sent"

  /// One registration sent: a kind's token to one address.
  struct Sent: Hashable {
    let kind: PushTokenKind
    let token: String
    let endpoint: APIClient.Endpoint
  }

  /// This build's environment, bundle id and platform; nil registers nothing.
  private let identity: PushIdentity?
  /// The newest token of each kind, in hex.
  private var tokens: [PushTokenKind: String] = [:]
  /// The bot's address, once a status read there has answered, or from launch with a kept
  /// sign-in (`launched`).
  private var endpoint: APIClient.Endpoint?
  private var sent: Set<Sent> = []
  /// Registrations on their way, so a second trigger meanwhile sends none of them again.
  private var sending: Set<Sent> = []
  /// Registrations the bot did not take, waiting for the app to come to the front again.
  private var failedSends: Set<Sent> = []
  private let log = Logger(subsystem: ApiText.diagnosticsSubsystem, category: logCategory)
  private let defaults: UserDefaults

  /// This build's APNs environment; nil when it registers nothing.
  public var environment: ApsEnvironment? { identity?.environment }

  public init(identity: PushIdentity?, defaults: UserDefaults = .standard) {
    self.identity = identity
    self.defaults = defaults
    if identity == nil { log.error("\(Self.noIdentity, privacy: .public)") }
  }

  /// A new token of `kind` from the system. Returns the registration it starts, if any.
  @discardableResult
  public func received(_ deviceToken: Data, kind: PushTokenKind) -> Task<Void, Never>? {
    tokens[kind] = PushRegistration.hex(deviceToken)
    return registerDue()
  }

  /// The bot answered at `endpoint`. The demo day's address is no bot and registers nothing.
  @discardableResult
  public func reached(_ endpoint: APIClient.Endpoint) -> Task<Void, Never>? {
    guard !DemoDay.isDemo(endpoint.baseURL) else { return nil }
    self.endpoint = endpoint
    return registerDue()
  }

  /// The app launched with `endpoint`, its connection's (nil while it waits for a sign-in): when
  /// that is the bot's own address with the kept sign-in, tokens go there before any status
  /// read. A launch the system makes in the background, as when the bot starts a Live Activity by
  /// push, shows no screen and reads no status, so without this the new activity's update token
  /// would wait for the app to be opened and the bot could not update the activity until then.
  /// A development address, the Simulator's token and the demo day register nothing here: they
  /// wait for a status read (`reached`), as before. A later status read at the same address sends
  /// nothing twice.
  @discardableResult
  public func launched(_ endpoint: APIClient.Endpoint?) -> Task<Void, Never>? {
    guard let endpoint, endpoint.signedIn, endpoint.baseURL == BotAddress.url, self.endpoint == nil else { return nil }
    self.endpoint = endpoint
    return registerDue()
  }

  /// This device signed in with the bot again. The bot drops a device's push tokens when its
  /// sign-in ends (sign-out, expiry, the name taken by another device), so every token goes again,
  /// once the next status read answers with the new sign-in (`reached`).
  public func signedIn() {
    sent.removeAll()
    failedSends.removeAll()
    defaults.removeObject(forKey: Self.startSentKey)
    endpoint = nil
  }

  /// The next registration of `kind` goes to the bot again, even with the same token: the bot
  /// reads the time of a push-to-start token's registration (a token registered after its last
  /// start, with no activity on the phone, starts the day's activity again).
  public func forget(_ kind: PushTokenKind) {
    sent = sent.filter { $0.kind != kind }
    failedSends = failedSends.filter { $0.kind != kind }
    if kind == .activityStart { defaults.removeObject(forKey: Self.startSentKey) }
  }

  /// The app came to the front: registrations that failed go once more.
  @discardableResult
  public func activated() -> Task<Void, Never>? {
    failedSends.removeAll()
    return registerDue()
  }

  /// The system could not give a token of `kind` (no entitlement, no network): recorded only.
  public func failed(_ error: any Error, kind: PushTokenKind) {
    log.error("\(kind.rawValue, privacy: .public) \(error.localizedDescription, privacy: .public)")
  }

  /// Sends every token not yet sent to the current address, each once, one after another.
  private func registerDue() -> Task<Void, Never>? {
    guard let identity, let endpoint else { return nil }
    let due = PushTokenKind.allCases.compactMap { kind in
      tokens[kind].map { Sent(kind: kind, token: $0, endpoint: endpoint) }
    }.filter { !sent.contains($0) && !sending.contains($0) && !failedSends.contains($0) && !sentBefore($0) }
    guard !due.isEmpty else { return nil }
    sending.formUnion(due)
    let client = Container.shared.apiClient(endpoint)
    return Task { [log] in
      for item in due {
        let registration = PushRegistration(token: item.token, kind: item.kind, identity: identity)
        do {
          _ = try await client.registerPushToken(registration)
          self.sent.insert(item)
          if item.kind == .activityStart { self.defaults.set(Self.digest(item), forKey: Self.startSentKey) }
        } catch {
          self.failedSends.insert(item)
          log.error("\(registration.kind.rawValue, privacy: .public) \(error.localizedDescription, privacy: .public)")
        }
        self.sending.remove(item)
      }
    }
  }

  /// Whether an earlier run already sent `item`, a push-to-start token, to its address.
  private func sentBefore(_ item: Sent) -> Bool {
    item.kind == .activityStart && defaults.string(forKey: Self.startSentKey) == Self.digest(item)
  }

  /// SHA-256 of `item`'s token and address, in base64: what `startSentKey` keeps.
  private static func digest(_ item: Sent) -> String {
    let text = "\(item.token) \(item.endpoint.baseURL.absoluteString)"
    return Data(SHA256.hash(data: Data(text.utf8))).base64EncodedString()
  }
}

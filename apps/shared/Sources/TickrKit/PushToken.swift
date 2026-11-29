import Foundation

// Swift mirror of push-token-v1 (POST and DELETE /push-token) in src/tickr/api/contract.py: this
// device's APNs registration as the bot stored it. The device token itself is never echoed.

/// What an APNs token is for: alerts, or a Live Activity's push-to-start or update token.
public enum PushTokenKind: String, Codable, Sendable, CaseIterable {
  case alert
  case activityStart = "activity_start"
  case activityUpdate = "activity_update"
}

/// The platform of the app that registered a push token.
public enum PushPlatform: String, Codable, Sendable {
  case ios, macos

  /// The platform this build runs on; nil on any other (a test host), where nothing registers.
  public static var current: PushPlatform? {
    #if os(iOS)
    .ios
    #elseif os(macOS)
    .macos
    #else
    nil
    #endif
  }
}

/// This device's push registration of one kind. `registered` false (after DELETE) has every key
/// but `kind` null.
/// `environment` is the aps-environment the build is signed with ("development" or "production").
public struct PushTokenV1: Codable, Hashable, Sendable {
  public let registered: Bool
  public let kind: PushTokenKind
  public let environment: String?
  public let bundleId: String?
  public let platform: PushPlatform?
  public let registeredAt: WireTime?
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case registered, kind, environment, platform
    case bundleId = "bundle_id"
    case registeredAt = "registered_at"
    case apiVersion = "api_version"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    registered = try c.decode(Bool.self, forKey: .registered)
    kind = try c.decode(PushTokenKind.self, forKey: .kind)
    environment = try c.decodeNullable(String.self, forKey: .environment)
    bundleId = try c.decodeNullable(String.self, forKey: .bundleId)
    platform = try c.decodeNullable(PushPlatform.self, forKey: .platform)
    registeredAt = try c.decodeNullable(WireTime.self, forKey: .registeredAt)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(registered, forKey: .registered)
    try c.encode(kind, forKey: .kind)
    try c.encodeNullable(environment, forKey: .environment)
    try c.encodeNullable(bundleId, forKey: .bundleId)
    try c.encodeNullable(platform, forKey: .platform)
    try c.encodeNullable(registeredAt, forKey: .registeredAt)
    try c.encode(apiVersion, forKey: .apiVersion)
  }
}

/// The APNs environment a build's tokens belong to: the `aps-environment` entitlement it was
/// signed with. A build installed from Xcode (Debug or Release) is signed for development;
/// TestFlight and the App Store for production.
public enum ApsEnvironment: String, Sendable, CaseIterable {
  case development, production

  /// The entitlement in the profile an app is signed with, or nil when the profile names none
  /// (or is not a profile). The plist sits inside the profile's signature as plain XML.
  static func of(profile: Data) -> ApsEnvironment? {
    guard let start = profile.range(of: Data(Profile.plistStart.utf8)),
      let end = profile.range(of: Data(Profile.plistEnd.utf8), in: start.lowerBound..<profile.endIndex),
      let plist = try? PropertyListSerialization.propertyList(
        from: profile.subdata(in: start.lowerBound..<end.upperBound), format: nil) as? [String: Any],
      let entitlements = plist[Profile.entitlementsKey] as? [String: Any]
    else { return nil }
    let raw = Profile.environmentKeys.lazy.compactMap { entitlements[$0] as? String }.first
    return raw.flatMap(ApsEnvironment.init(rawValue:))
  }

  /// The environment of an app with `profile` (nil: none embedded) on `platform`. An iPhone app
  /// from TestFlight or the App Store carries no profile and is production; the Simulator has none
  /// and is development; a Mac app without a profile is not signed for push. Nil registers nothing.
  static func of(profile: Data?, platform: PushPlatform, simulator: Bool) -> ApsEnvironment? {
    if let profile { return of(profile: profile) }
    switch platform {
    case .ios: return simulator ? .development : .production
    case .macos: return nil
    }
  }
}

/// Where a signed app keeps its provisioning profile, and the keys read from it.
enum Profile {
  /// The iPhone app's profile in its bundle, `embedded.mobileprovision`: its name.
  static let iosName = "embedded"
  /// Its extension.
  static let iosExtension = "mobileprovision"
  /// The Mac app's profile, relative to the .app.
  static let macPath = "Contents/embedded.provisionprofile"
  /// Bounds of the plist inside the signed profile: its XML declaration, and its closing tag.
  static let plistStart = "<?"
  static let plistEnd = "</" + plistTag + ">"
  /// The plist's root element.
  static let plistTag = "plist"
  /// The plist's key of the entitlements the profile grants.
  static let entitlementsKey = "Entitlements"
  /// The push entitlement on iOS, then on macOS.
  static let environmentKeys = ["aps-environment", "com.apple.developer.aps-environment"]
  /// Extension of an app bundle: only an app registers (never a test runner).
  static let appExtension = "app"
}

/// What every registration of this build says besides the token: its APNs environment, bundle id
/// and platform.
public struct PushIdentity: Hashable, Sendable {
  public let environment: ApsEnvironment
  public let bundleId: String
  public let platform: PushPlatform

  public init(environment: ApsEnvironment, bundleId: String, platform: PushPlatform) {
    self.environment = environment
    self.bundleId = bundleId
    self.platform = platform
  }

  /// The identity of the app `bundle`, its environment read from the profile it was signed with
  /// (the same source APNs uses for its tokens), or nil when `bundle` is not an app (a test
  /// runner), has no bundle id, its environment is unknown, or `platform` is nil: such a build
  /// never registers, rather than guess.
  public static func of(_ bundle: Bundle, platform: PushPlatform?) -> PushIdentity? {
    guard let platform, bundle.bundleURL.pathExtension == Profile.appExtension,
      let bundleId = bundle.bundleIdentifier else { return nil }
    let url: URL? = switch platform {
    case .ios: bundle.url(forResource: Profile.iosName, withExtension: Profile.iosExtension)
    case .macos: bundle.bundleURL.appending(path: Profile.macPath)
    }
    let profile = url.flatMap { try? Data(contentsOf: $0) }
    #if targetEnvironment(simulator)
    let simulator = true
    #else
    let simulator = false
    #endif
    guard let environment = ApsEnvironment.of(profile: profile, platform: platform, simulator: simulator)
    else { return nil }
    return PushIdentity(environment: environment, bundleId: bundleId, platform: platform)
  }
}

/// One token to register: the body of POST /push-token.
public struct PushRegistration: Hashable, Sendable {
  /// Body keys of POST /push-token (docs/api.md, "Push tokens").
  static let tokenKey = "token"
  static let environmentKey = "environment"
  static let bundleIdKey = "bundle_id"
  static let platformKey = "platform"
  static let kindKey = "kind"

  /// The device token in lowercase hex (`hex(_:)`).
  public let token: String
  public let kind: PushTokenKind
  public let identity: PushIdentity

  public init(token: String, kind: PushTokenKind, identity: PushIdentity) {
    self.token = token
    self.kind = kind
    self.identity = identity
  }

  /// The exact JSON body the API requires.
  var body: [String: String] {
    [
      Self.tokenKey: token, Self.environmentKey: identity.environment.rawValue,
      Self.bundleIdKey: identity.bundleId, Self.platformKey: identity.platform.rawValue,
      Self.kindKey: kind.rawValue,
    ]
  }

  /// Base of a token's digits.
  static let hexRadix = 16
  /// Digits of one byte in hex.
  static let byteDigits = 2
  /// What pads a byte below 0x10 to two digits.
  static let pad: Character = "0"

  /// `token` as APNs and the bot write it: two lowercase hex digits per byte.
  public static func hex(_ token: Data) -> String {
    token.map { byte in
      let digits = String(byte, radix: hexRadix)
      return String(repeating: pad, count: byteDigits - digits.count) + digits
    }.joined()
  }
}

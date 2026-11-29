import Foundation

/// This app's build as the bot sees it: the platform, the marketing version and the build number
/// (`CFBundleShortVersionString`, `CFBundleVersion`). Every request names it in the `Tickr-App`
/// header, and the bot refuses a build older than its platform's minimum with 409
/// `app_update_required` (docs/api.md, "App builds").
public struct AppBuild: Hashable, Sendable {
  /// Info.plist keys of the marketing version and the build number.
  static let versionKey = "CFBundleShortVersionString"
  static let buildKey = "CFBundleVersion"
  /// The request header that names the build (docs/api.md).
  static let header = "tickr-app"
  /// Separator of a marketing version's numbers ("1.2.3").
  static let versionSeparator: Character = "."

  public let platform: PushPlatform
  public let version: String
  public let build: Int

  public init(platform: PushPlatform, version: String, build: Int) {
    self.platform = platform
    self.version = version
    self.build = build
  }

  /// The build of `bundle` on `platform`; nil when either is missing or the build is not a whole
  /// number (a test host), and then no request names a build.
  public static func of(_ bundle: Bundle, platform: PushPlatform?) -> AppBuild? {
    guard let platform,
      let version = bundle.object(forInfoDictionaryKey: versionKey) as? String,
      let text = bundle.object(forInfoDictionaryKey: buildKey) as? String,
      let build = Int(text)
    else { return nil }
    return AppBuild(platform: platform, version: version, build: build)
  }

  /// This app's own build.
  public static let main = of(.main, platform: .current)

  /// The header's value: "ios 1.2 (45)".
  var headerValue: String { "\(platform.rawValue) \(version) (\(build))" }

  /// "0.1 (12)", as Settings shows it.
  public var shown: String { "\(version) (\(build))" }

  /// The oldest build of this platform that `support` serves.
  public func minimum(in support: AppSupportV1) -> Int {
    switch platform {
    case .ios: support.minBuildIos
    case .macos: support.minBuildMacos
    }
  }

  /// Whether the bot that answered `support` serves this build.
  public func isServed(by support: AppSupportV1) -> Bool { build >= minimum(in: support) }

  /// Whether marketing version `other` is newer than this build's, number by number ("1.10" is
  /// newer than "1.9"; "1.2" and "1.2.0" are the same). A version that is not numbers is never newer.
  public func isOlder(than other: String) -> Bool {
    guard let mine = Self.numbers(version), let theirs = Self.numbers(other) else { return false }
    let length = max(mine.count, theirs.count)
    let padded = { (numbers: [Int]) in numbers + Array(repeating: .zero, count: length - numbers.count) }
    return padded(mine).lexicographicallyPrecedes(padded(theirs))
  }

  /// A version's numbers, or nil when a part is not a whole number.
  static func numbers(_ version: String) -> [Int]? {
    let parts = version.split(separator: versionSeparator, omittingEmptySubsequences: false).map { Int($0) }
    guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
    return parts.compactMap { $0 }
  }
}

/// GET /app-support (app-support-v1): the oldest app build per platform the bot serves; 0 is no
/// minimum. Read before sign-in and for "Check again", never to probe with a command.
public struct AppSupportV1: Codable, Hashable, Sendable {
  public let minBuildIos: Int
  public let minBuildMacos: Int
  public let apiVersion: Int

  public init(minBuildIos: Int, minBuildMacos: Int, apiVersion: Int = Wire.apiVersion) {
    self.minBuildIos = minBuildIos
    self.minBuildMacos = minBuildMacos
    self.apiVersion = apiVersion
  }

  enum CodingKeys: String, CodingKey {
    case minBuildIos = "min_build_ios"
    case minBuildMacos = "min_build_macos"
    case apiVersion = "api_version"
  }
}

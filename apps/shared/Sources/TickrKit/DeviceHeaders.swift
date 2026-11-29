import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// This device as the bot's device list shows it: its hardware model id ("iPhone17,1",
/// "Mac16,10") and its OS ("iOS 26.1"). Named only on sign-in and refresh, in the
/// `Tickr-Device-Model` and `Tickr-Device-OS` headers; the app version stays in `Tickr-App`.
/// Both are optional at the bot, so a value outside the bot's format (a Simulator's "arm64") is
/// not sent at all.
public struct DeviceHeaders: Hashable, Sendable {
  /// The request headers (docs/api.md).
  static let modelHeader = "tickr-device-model"
  static let osHeader = "tickr-device-os"
  /// The longest value the bot keeps in either header, in characters.
  static let maxLength = 32
  /// Separators in the bot's formats: a model's "major,minor", the OS name from its version,
  /// and the version's numbers.
  static let modelSeparator: Character = ","
  static let osSeparator: Character = " "
  static let versionSeparator: Character = "."
  /// The most numbers in an OS version ("26.0.1").
  static let versionParts = 3
  /// Parts either side of a separator: a model's two numbers, the OS name and its version.
  static let pairParts = 2
  /// OS names the bot knows, and the model id prefix of a device that runs iPadOS.
  static let iOSName = "iOS"
  static let iPadOSName = "iPadOS"
  static let macOSName = "macOS"
  static let iPadPrefix = "iPad"
  /// sysctl names of the hardware model id: `hw.machine` on iPhone and iPad (on a Mac it is the
  /// CPU, "arm64"), `hw.model` on a Mac.
  static let mobileModelKey = "hw.machine"
  static let macModelKey = "hw.model"

  /// Nil when unknown or outside the bot's format; that header is then left off.
  public let model: String?
  public let os: String?

  init(model: String?, os: String?) {
    self.model = model.flatMap { Self.isModel($0) ? $0 : nil }
    self.os = os.flatMap { Self.isOS($0) ? $0 : nil }
  }

  /// This device; a test host (no platform) names nothing.
  public static let current = make(platform: .current, version: ProcessInfo.processInfo.operatingSystemVersion)

  static func make(platform: PushPlatform?, version: OperatingSystemVersion) -> DeviceHeaders {
    guard let platform else { return DeviceHeaders(model: nil, os: nil) }
    let model = sysctl(platform == .macos ? macModelKey : mobileModelKey)
    return DeviceHeaders(model: model, os: osText(platform: platform, model: model, version: version))
  }

  /// "iOS 26.1", "iPadOS 26.0.1", "macOS 26.2": the patch number only when there is one.
  static func osText(platform: PushPlatform, model: String?, version: OperatingSystemVersion) -> String {
    let name = switch platform {
    case .macos: macOSName
    case .ios: model?.hasPrefix(iPadPrefix) == true ? iPadOSName : iOSName
    }
    let patch = version.patchVersion > .zero ? ".\(version.patchVersion)" : ""
    return "\(name) \(version.majorVersion).\(version.minorVersion)\(patch)"
  }

  /// Letters, then "major,minor" whole numbers ("iPhone17,1"), at most `maxLength` long.
  static func isModel(_ value: String) -> Bool {
    let name = value.prefix { $0.isASCII && $0.isLetter }
    let numbers = value.dropFirst(name.count).split(separator: modelSeparator, omittingEmptySubsequences: false)
    return value.count <= maxLength && !name.isEmpty && numbers.count == pairParts && numbers.allSatisfy(isNumber)
  }

  /// A known OS name, a space, then one to three whole numbers ("iOS 26.1"), at most `maxLength` long.
  static func isOS(_ value: String) -> Bool {
    let parts = value.split(separator: osSeparator, omittingEmptySubsequences: false)
    guard value.count <= maxLength, parts.count == pairParts,
      [iOSName, iPadOSName, macOSName].contains(String(parts[0]))
    else { return false }
    let numbers = parts[1].split(separator: versionSeparator, omittingEmptySubsequences: false)
    return numbers.count <= versionParts && numbers.allSatisfy(isNumber)
  }

  /// One or more ASCII digits.
  static func isNumber(_ text: Substring) -> Bool {
    !text.isEmpty && text.allSatisfy { $0.isASCII && $0.isNumber }
  }

  /// A sysctl string value, or nil where there is none (or no sysctl, as on Linux).
  static func sysctl(_ name: String) -> String? {
    #if canImport(Darwin)
    var size = Int.zero
    guard sysctlbyname(name, nil, &size, nil, .zero) == .zero, size > .zero else { return nil }
    var bytes = [UInt8](repeating: .zero, count: size)
    guard sysctlbyname(name, &bytes, &size, nil, .zero) == .zero else { return nil }
    return String(decoding: bytes.prefix { $0 != .zero }, as: UTF8.self)
    #else
    return nil
    #endif
  }

  /// Names this device on `request`, leaving off a header it has no value for.
  func name(_ request: inout URLRequest) {
    if let model { request.setValue(model, forHTTPHeaderField: Self.modelHeader) }
    if let os { request.setValue(os, forHTTPHeaderField: Self.osHeader) }
  }
}

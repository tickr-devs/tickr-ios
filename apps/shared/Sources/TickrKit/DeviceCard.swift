import Foundation

/// How one sign-in of the account reads in the devices list: what it is and its facts, from what the
/// device said of itself. A fact it did not send is left out, never guessed.
public struct DeviceCard: Hashable, Sendable, Identifiable {
  /// What the device is, for its name and symbol.
  public enum Family: Hashable, Sendable {
    case iPhone, iPad, mac, web, unknown
  }

  /// The kind the bot gives a browser's sign-in.
  static let webKind = "web"
  /// How an iPad's system and its model id begin, in lower case ("iPadOS 26.1", "iPad16,3").
  static let padPrefix = "ipad"
  /// How an iPhone's system begins, in lower case.
  static let iosPrefix = "ios"
  /// How an iPhone's model id begins, in lower case.
  static let phonePrefix = "iphone"
  /// How a Mac's system and its model id begin, in lower case ("macOS 26.1", "Mac16,10").
  static let macPrefix = "mac"
  /// The families by how a system or a model id begins.
  static let families: [(prefixes: [String], family: Family)] = [
    ([padPrefix], .iPad), ([iosPrefix, phonePrefix], .iPhone), ([macPrefix], .mac),
  ]
  /// Hours after which the last activity is given as its day and time, not as an age.
  static let ageHours = 24

  public let id: String
  public let family: Family
  /// The browser's name of a web sign-in, as the bot read it.
  public let browser: String?
  /// The app's version and build ("1.0 (42)"); the bot's text starts with the platform's name.
  public let app: String?
  public let system: String?
  public let signedInAt: Date?
  public let lastActiveAt: Date?

  public init(_ device: DeviceV1) {
    id = device.id
    let web = device.kind == Self.webKind
    family = web ? .web : Self.family(model: device.model, system: device.os)
    browser = web ? device.model : nil
    app = device.app.map(Self.version)
    system = device.os
    signedInAt = device.signedInAt?.date
    lastActiveAt = device.lastActiveAt?.date
  }

  static func family(model: String?, system: String?) -> Family {
    let texts = [system, model].compactMap { $0?.lowercased() }
    return families.first { entry in
      texts.contains { text in entry.prefixes.contains { text.hasPrefix($0) } }
    }?.family ?? .unknown
  }

  /// "ios 1.0 (42)" without the platform's name; any other text as it came.
  static func version(_ app: String) -> String {
    guard let space = app.firstIndex(of: " "), app[..<space].allSatisfy(\.isLetter) else { return app }
    return String(app[app.index(after: space)...])
  }

  public var name: String {
    switch family {
    case .iPhone: String(localized: DeviceText.iPhone)
    case .iPad: String(localized: DeviceText.iPad)
    case .mac: String(localized: DeviceText.mac)
    case .web: browser ?? String(localized: DeviceText.browser)
    case .unknown: String(localized: DeviceText.device)
    }
  }

  /// When it was last active, as of `now`: an age within a day, then the day and the time.
  public func active(now: Date) -> LocalizedStringResource? {
    guard let lastActiveAt else { return nil }
    let age = SystemCard.Age(since: lastActiveAt, now: now)
    if case .hours(let hours) = age, hours >= Self.ageHours { return DeviceText.active(Self.moment(lastActiveAt)) }
    return DeviceText.active(String(localized: SystemText.ago(age)))
  }

  /// "Fri Nov 13 · 14:06", New York time as every time in the apps.
  public static func moment(_ date: Date) -> String {
    WireDate.dayText(date) + separator + ClockText.minutes(date)
  }

  static let separator = " · "
}

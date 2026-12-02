import Foundation

/// The iPhone app's screens a Live Activity button opens: `tickrbot://positions`,
/// `tickrbot://chart`, `tickrbot://activity`. The app registers the scheme (project.yml) and
/// selects the tab.
public enum AppLink: String, CaseIterable, Sendable {
  case positions, chart, activity

  /// The app's URL scheme.
  public static let scheme = "tickrbot"

  /// The link that opens this screen.
  public var url: URL {
    var parts = URLComponents()
    parts.scheme = Self.scheme
    parts.host = rawValue
    // Only a scheme and a host from this enum: the URL always forms.
    return parts.url ?? URL(filePath: "/")
  }

  /// The screen a link opens; nil for any other URL.
  public init?(url: URL) {
    guard url.scheme == Self.scheme, let host = url.host(), let link = Self(rawValue: host) else { return nil }
    self = link
  }
}

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Where the apps reach the bot: its API behind TLS on the cloud server, the same for every build
/// (no address to type, no pairing link). The owner signs in once with his
/// tickr.bot account (`AccountSignIn`) and the bot gives this device its own tokens (`BotSession`).
public enum BotAddress {
  /// The bot's API, and the sign-in service of every account. Each account's own bot may answer at
  /// another address, which the sign-in names (`BotTokens.bot`): the app's models keep naming this
  /// one, and a request with the account's token goes to that bot instead (`moved`).
  public static let url = URL(string: "https://api.tickr.bot")!

  /// The scheme an account's bot must be reached by: the tokens never cross the network in clear.
  static let scheme = "https"

  /// The bot's address as the sign-in service names it: an `https` origin with nothing after the
  /// host and port; nil for any other text.
  static func origin(_ text: String) -> URL? {
    guard let parts = URLComponents(string: text), parts.scheme == scheme, parts.host?.isEmpty == false,
      parts.path.isEmpty, parts.user == nil, parts.password == nil, parts.query == nil, parts.fragment == nil else {
      return nil
    }
    return parts.url
  }

  /// `request` for the same route and query at `bot`, an `origin`.
  static func moved(_ request: URLRequest, to bot: URL) -> URLRequest {
    guard let url = request.url, var parts = URLComponents(url: url, resolvingAgainstBaseURL: true) else {
      return request
    }
    parts.scheme = bot.scheme
    parts.host = bot.host
    parts.port = bot.port
    var request = request
    request.url = parts.url
    return request
  }
}

/// The access token for one request and the bot it is for, taken together, so a token never goes to
/// another account's bot.
struct BotAccess: Sendable {
  let token: String
  /// `BotTokens.bot`.
  let bot: URL?
}

/// The name the bot lists a device under (docs/api.md, POST /session).
public enum DeviceName {
  /// `raw` (the system's name for the device) with only what a bot device name may hold (letters,
  /// digits, space, dot, dash, underscore; a letter or digit at each end), or `fallback` when
  /// nothing is left.
  public static func of(_ raw: String) -> String {
    let kept = String(String.UnicodeScalarView(raw.unicodeScalars.filter { characters.contains($0) }))
    let trimmed = kept.trimmingCharacters(in: ends)
    return trimmed.isEmpty ? fallback : trimmed
  }

  /// The letters and digits a bot device name may hold (src/tickr/api/devices.py NAME): ASCII only.
  static let lettersAndDigits = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
  /// The marks a bot device name may hold between them.
  static let marks = " ._-"
  static let characters = CharacterSet(charactersIn: lettersAndDigits + marks)
  /// What a device name may not start or end with.
  static let ends = CharacterSet(charactersIn: marks)
  /// The device name when the system's name has no character a bot device name may hold.
  static let fallback = "device"
}

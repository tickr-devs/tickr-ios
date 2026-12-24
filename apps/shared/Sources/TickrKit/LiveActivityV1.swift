import Foundation

/// GET /live-activity: the Live Activity the bot last pushed; `content` only while one is live.
/// `channels`: the APNs broadcast channel the live card listens on, by APNs environment; empty
/// when none is live, the card listens on none, or the bot is older than the key.
public struct LiveActivityV1: Codable, Hashable, Sendable {
  public let active: Bool
  public let content: TickrActivityAttributes.ContentState?
  public let channels: [String: String]
  public let apiVersion: Int

  enum CodingKeys: String, CodingKey {
    case active, content, channels
    case apiVersion = "api_version"
  }

  public init(
    active: Bool, content: TickrActivityAttributes.ContentState?, channels: [String: String] = [:], apiVersion: Int
  ) {
    self.active = active
    self.content = content
    self.channels = channels
    self.apiVersion = apiVersion
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    active = try c.decode(Bool.self, forKey: .active)
    content = try c.decodeNullable(TickrActivityAttributes.ContentState.self, forKey: .content)
    channels = try c.decodeIfPresent([String: String].self, forKey: .channels) ?? [:]
    apiVersion = try c.decodeVersion(forKey: .apiVersion, expected: Wire.apiVersion)
    if content != nil { try Self.requireKeys(in: c) }
  }

  /// The schema requires `status_at` and each position's `stop_verified`. The content state
  /// reads them leniently (a card pushed by an older bot has neither), so this document, which
  /// starts a card, is refused without them instead.
  private static func requireKeys(in c: KeyedDecodingContainer<CodingKeys>) throws {
    typealias State = TickrActivityAttributes.ContentState
    let content = try c.nestedContainer(keyedBy: State.CodingKeys.self, forKey: .content)
    _ = try content.decodeNullable(Int.self, forKey: .statusAt)
    var positions = try content.nestedUnkeyedContainer(forKey: .positions)
    while !positions.isAtEnd {
      let position = try positions.nestedContainer(keyedBy: ActivityPosition.CodingKeys.self)
      _ = try position.decode(Bool.self, forKey: .stopVerified)
    }
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(active, forKey: .active)
    try c.encodeNullable(content, forKey: .content)
    try c.encode(channels, forKey: .channels)
    try c.encode(apiVersion, forKey: .apiVersion)
  }

  /// The content to start a card with: the bot's while one is live, else nil.
  public var shown: TickrActivityAttributes.ContentState? { active ? content : nil }

  /// The channel a card this app starts listens on: the live card's for this build's APNs
  /// `environment` (a channel of the other environment takes no push here); nil while none is
  /// live or it listens on none, and the card then takes its pushes on its update token.
  public func channel(for environment: ApsEnvironment?) -> String? {
    guard active, let environment else { return nil }
    return channels[environment.rawValue]
  }
}

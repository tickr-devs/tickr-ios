import Foundation

/// Frames of the live socket (GET /live, docs/api.md "Live socket"), mirrors of the bot's
/// `Live*V1` contract types. Every frame is one JSON text with its kind in `type`; the documents
/// it carries (`body`) are the existing route schemas, kept as JSON until the route's own model
/// reads them.
public enum LiveFrameType {
  /// The bot's first frame on a socket.
  public static let hello = "hello"
  /// The answer to one request frame.
  public static let reply = "reply"
  /// The current answer of one watched route.
  public static let doc = "doc"
  /// What changed in one watched route's answer since the last one sent.
  public static let patch = "patch"
  /// The bot's sign of life with each watch's last build time.
  public static let beat = "beat"
  /// One read or one command from the app.
  public static let request = "request"
  /// The app's whole set of watched routes.
  public static let watch = "watch"
}

/// Any JSON value, kept as sent: the body of a frame before its route's model decodes it.
public enum JSONValue: Codable, Hashable, Sendable {
  case null
  case bool(Bool)
  case int(Int64)
  case double(Double)
  case string(String)
  case array([JSONValue])
  case object([String: JSONValue])

  public init(from decoder: Decoder) throws {
    let c = try decoder.singleValueContainer()
    if c.decodeNil() {
      self = .null
    } else if let value = try? c.decode(Bool.self) {
      self = .bool(value)
    } else if let value = try? c.decode(Int64.self) {
      self = .int(value)
    } else if let value = try? c.decode(Double.self) {
      self = .double(value)
    } else if let value = try? c.decode(String.self) {
      self = .string(value)
    } else if let value = try? c.decode([JSONValue].self) {
      self = .array(value)
    } else {
      self = .object(try c.decode([String: JSONValue].self))
    }
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.singleValueContainer()
    switch self {
    case .null: try c.encodeNil()
    case .bool(let value): try c.encode(value)
    case .int(let value): try c.encode(value)
    case .double(let value): try c.encode(value)
    case .string(let value): try c.encode(value)
    case .array(let value): try c.encode(value)
    case .object(let value): try c.encode(value)
    }
  }

  /// The value as JSON bytes, for the route model that reads it.
  public func data() throws -> Data { try Wire.encoder().encode(self) }
}

extension KeyedDecodingContainer {
  /// The frame's `type`, which must be `expected`.
  func decodeFrameType(forKey key: Key, expected: String) throws -> String {
    let value = try decode(String.self, forKey: key)
    guard value == expected else {
      throw DecodingError.dataCorrupted(.init(
        codingPath: codingPath + [key], debugDescription: String(localized: L10n.fieldUnknownValue(key.stringValue))))
    }
    return value
  }
}

/// The bot's first frame on a socket.
public struct LiveHelloV1: Codable, Hashable, Sendable {
  public let `protocol`: Int
  /// Random id of the API process: a new one means every watch's `rev` started over.
  public let epoch: String
  public let serverNow: WireTime
  /// When the access token behind this socket expires (the bot then closes it with 4401).
  public let accessExpiresAt: WireTime?
  public let beatSeconds: DecimalString
  /// The bot closes a socket silent this long (4408).
  public let silentSeconds: DecimalString
  /// Whether this bot sends patches to an app that asks for them; an older bot names no such key
  /// and refuses a watch frame that has it.
  public let patches: Bool

  enum CodingKeys: String, CodingKey {
    case `protocol`, epoch, type, patches
    case serverNow = "server_now"
    case accessExpiresAt = "access_expires_at"
    case beatSeconds = "beat_seconds"
    case silentSeconds = "silent_seconds"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    _ = try c.decodeFrameType(forKey: .type, expected: LiveFrameType.hello)
    `protocol` = try c.decode(Int.self, forKey: .protocol)
    epoch = try c.decode(String.self, forKey: .epoch)
    serverNow = try c.decode(WireTime.self, forKey: .serverNow)
    accessExpiresAt = try c.decodeNullable(WireTime.self, forKey: .accessExpiresAt)
    beatSeconds = try c.decode(DecimalString.self, forKey: .beatSeconds)
    silentSeconds = try c.decode(DecimalString.self, forKey: .silentSeconds)
    patches = try c.decodeIfPresent(Bool.self, forKey: .patches) ?? false
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(LiveFrameType.hello, forKey: .type)
    try c.encode(`protocol`, forKey: .protocol)
    try c.encode(epoch, forKey: .epoch)
    try c.encode(serverNow, forKey: .serverNow)
    try c.encodeNullable(accessExpiresAt, forKey: .accessExpiresAt)
    try c.encode(beatSeconds, forKey: .beatSeconds)
    try c.encode(silentSeconds, forKey: .silentSeconds)
    try c.encode(patches, forKey: .patches)
  }
}

/// The answer to one request frame: the HTTP status and JSON body the route would have answered.
public struct LiveReplyV1: Codable, Hashable, Sendable {
  public let id: String
  public let status: Int
  /// Seconds to wait before asking again (the route's `Retry-After`), when it gave one.
  public let retryAfterSeconds: Int?
  public let body: JSONValue

  enum CodingKeys: String, CodingKey {
    case id, status, body, type
    case retryAfterSeconds = "retry_after_seconds"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    _ = try c.decodeFrameType(forKey: .type, expected: LiveFrameType.reply)
    id = try c.decode(String.self, forKey: .id)
    status = try c.decode(Int.self, forKey: .status)
    retryAfterSeconds = try c.decodeNullable(Int.self, forKey: .retryAfterSeconds)
    body = try c.decode(JSONValue.self, forKey: .body)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(LiveFrameType.reply, forKey: .type)
    try c.encode(id, forKey: .id)
    try c.encode(status, forKey: .status)
    try c.encodeNullable(retryAfterSeconds, forKey: .retryAfterSeconds)
    try c.encode(body, forKey: .body)
  }
}

/// The current answer of one watched route, sent when it differs from the last one sent.
public struct LiveDocV1: Codable, Hashable, Sendable {
  public let watch: String
  /// Grows by one per doc of this watch within the epoch.
  public let rev: Int
  public let status: Int
  public let builtAt: WireTime
  /// SHA-256 of status and body, which a reconnect names in `have` to skip an unchanged document.
  public let sha256: String
  public let body: JSONValue

  enum CodingKeys: String, CodingKey {
    case watch, rev, status, sha256, body, type
    case builtAt = "built_at"
  }

  /// The document `patch` gives with `body`, the held one with its change.
  init(_ patch: LivePatchV1, body: JSONValue) {
    watch = patch.watch
    rev = patch.rev
    status = patch.status
    builtAt = patch.builtAt
    sha256 = patch.sha256
    self.body = body
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    _ = try c.decodeFrameType(forKey: .type, expected: LiveFrameType.doc)
    watch = try c.decode(String.self, forKey: .watch)
    rev = try c.decode(Int.self, forKey: .rev)
    status = try c.decode(Int.self, forKey: .status)
    builtAt = try c.decode(WireTime.self, forKey: .builtAt)
    sha256 = try c.decode(String.self, forKey: .sha256)
    body = try c.decode(JSONValue.self, forKey: .body)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(LiveFrameType.doc, forKey: .type)
    try c.encode(watch, forKey: .watch)
    try c.encode(rev, forKey: .rev)
    try c.encode(status, forKey: .status)
    try c.encode(builtAt, forKey: .builtAt)
    try c.encode(sha256, forKey: .sha256)
    try c.encode(body, forKey: .body)
  }
}

/// The time of one watch's last completed build.
public struct LiveFreshV1: Codable, Hashable, Sendable {
  public let watch: String
  public let builtAt: WireTime

  enum CodingKeys: String, CodingKey {
    case watch
    case builtAt = "built_at"
  }
}

/// The bot's sign of life, sent when nothing else went out for a beat.
public struct LiveBeatV1: Codable, Hashable, Sendable {
  public let serverNow: WireTime
  public let fresh: [LiveFreshV1]

  enum CodingKeys: String, CodingKey {
    case fresh, type
    case serverNow = "server_now"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    _ = try c.decodeFrameType(forKey: .type, expected: LiveFrameType.beat)
    serverNow = try c.decode(WireTime.self, forKey: .serverNow)
    fresh = try c.decode([LiveFreshV1].self, forKey: .fresh)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(LiveFrameType.beat, forKey: .type)
    try c.encode(serverNow, forKey: .serverNow)
    try c.encode(fresh, forKey: .fresh)
  }
}

/// The HTTP method of a request frame.
public enum LiveMethod: String, Codable, Hashable, Sendable {
  case get = "GET"
  case post = "POST"
  case put = "PUT"
}

/// One read or one command from the app, answered by a reply with the same `id`.
public struct LiveRequestV1: Codable, Hashable, Sendable {
  public let id: String
  public let method: LiveMethod
  /// The route with its query, as in the URL.
  public let path: String
  /// The route's `Idempotency-Key`, for a command that has one.
  public let key: String?
  public let body: JSONValue?

  public init(id: String, method: LiveMethod, path: String, key: String?, body: JSONValue?) {
    self.id = id
    self.method = method
    self.path = path
    self.key = key
    self.body = body
  }

  enum CodingKeys: String, CodingKey {
    case id, method, path, key, body, type
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    _ = try c.decodeFrameType(forKey: .type, expected: LiveFrameType.request)
    id = try c.decode(String.self, forKey: .id)
    method = try c.decode(LiveMethod.self, forKey: .method)
    path = try c.decode(String.self, forKey: .path)
    key = try c.decodeNullable(String.self, forKey: .key)
    body = try c.decodeNullable(JSONValue.self, forKey: .body)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(LiveFrameType.request, forKey: .type)
    try c.encode(id, forKey: .id)
    try c.encode(method, forKey: .method)
    try c.encode(path, forKey: .path)
    try c.encodeNullable(key, forKey: .key)
    try c.encodeNullable(body, forKey: .body)
  }
}

/// A document the app already holds, so a reconnect does not send it again.
public struct LiveHaveV1: Codable, Hashable, Sendable {
  public let epoch: String
  public let sha256: String

  public init(epoch: String, sha256: String) {
    self.epoch = epoch
    self.sha256 = sha256
  }
}

/// One watched GET route under the app's name for it.
public struct LiveWatchItemV1: Codable, Hashable, Sendable {
  public let watch: String
  public let path: String
  public let have: LiveHaveV1?

  public init(watch: String, path: String, have: LiveHaveV1?) {
    self.watch = watch
    self.path = path
    self.have = have
  }

  enum CodingKeys: String, CodingKey {
    case watch, path, have
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    watch = try c.decode(String.self, forKey: .watch)
    path = try c.decode(String.self, forKey: .path)
    have = try c.decodeNullable(LiveHaveV1.self, forKey: .have)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(watch, forKey: .watch)
    try c.encode(path, forKey: .path)
    try c.encodeNullable(have, forKey: .have)
  }
}

/// The app's whole set of watched routes, replacing the one before; answered by a reply.
public struct LiveWatchV1: Codable, Hashable, Sendable {
  public let id: String
  public let watches: [LiveWatchItemV1]
  /// Whether the bot may send only what changed (`LivePatchV1`); named only to a bot that offers it.
  public let patches: Bool

  public init(id: String, watches: [LiveWatchItemV1], patches: Bool) {
    self.id = id
    self.watches = watches
    self.patches = patches
  }

  enum CodingKeys: String, CodingKey {
    case id, watches, type, patches
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    _ = try c.decodeFrameType(forKey: .type, expected: LiveFrameType.watch)
    id = try c.decode(String.self, forKey: .id)
    watches = try c.decode([LiveWatchItemV1].self, forKey: .watches)
    patches = try c.decodeIfPresent(Bool.self, forKey: .patches) ?? false
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(LiveFrameType.watch, forKey: .type)
    try c.encode(id, forKey: .id)
    try c.encode(watches, forKey: .watches)
    if patches { try c.encode(patches, forKey: .patches) }
  }
}

/// A frame from the bot, by its `type`. A type this app does not know is kept as `unknown` and
/// ignored, never a failure: a newer bot may add frames.
public enum LiveFrame: Decodable, Hashable, Sendable {
  case hello(LiveHelloV1)
  case reply(LiveReplyV1)
  case doc(LiveDocV1)
  case patch(LivePatchV1)
  case beat(LiveBeatV1)
  case unknown(String)

  enum CodingKeys: String, CodingKey {
    case type
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    let type = try c.decode(String.self, forKey: .type)
    switch type {
    case LiveFrameType.hello: self = .hello(try LiveHelloV1(from: decoder))
    case LiveFrameType.reply: self = .reply(try LiveReplyV1(from: decoder))
    case LiveFrameType.doc: self = .doc(try LiveDocV1(from: decoder))
    case LiveFrameType.patch: self = .patch(try LivePatchV1(from: decoder))
    case LiveFrameType.beat: self = .beat(try LiveBeatV1(from: decoder))
    default: self = .unknown(type)
    }
  }
}

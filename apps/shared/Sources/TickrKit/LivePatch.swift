import Foundation

/// What changed in one watched route's answer, sent instead of a whole `LiveDocV1` to an app that
/// asked for patches (docs/api.md "Live socket", "Patches"): `change` turns the document `base`
/// (its SHA-256) into the current one, `sha256`.
public struct LivePatchV1: Codable, Hashable, Sendable {
  public let watch: String
  /// Grows by one per document or patch of this watch within the epoch.
  public let rev: Int
  public let status: Int
  public let builtAt: WireTime
  public let base: String
  public let sha256: String
  /// `unreadable` when a newer bot wrote it in a form this app does not know.
  public let change: LiveChange

  enum CodingKeys: String, CodingKey {
    case watch, rev, status, base, sha256, change, type
    case builtAt = "built_at"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    _ = try c.decodeFrameType(forKey: .type, expected: LiveFrameType.patch)
    watch = try c.decode(String.self, forKey: .watch)
    rev = try c.decode(Int.self, forKey: .rev)
    status = try c.decode(Int.self, forKey: .status)
    builtAt = try c.decode(WireTime.self, forKey: .builtAt)
    base = try c.decode(String.self, forKey: .base)
    sha256 = try c.decode(String.self, forKey: .sha256)
    change = (try? c.decode(LiveChange.self, forKey: .change)) ?? .unreadable
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(LiveFrameType.patch, forKey: .type)
    try c.encode(watch, forKey: .watch)
    try c.encode(rev, forKey: .rev)
    try c.encode(status, forKey: .status)
    try c.encode(builtAt, forKey: .builtAt)
    try c.encode(base, forKey: .base)
    try c.encode(sha256, forKey: .sha256)
    try c.encode(change, forKey: .change)
  }
}

/// The change of one JSON value; it nests as the value does. It is read strictly: a form with
/// anything this app does not know is refused as a whole, since the result of applying only the
/// known part cannot be checked and would be held as the bot's current document.
public indirect enum LiveChange: Codable, Hashable, Sendable {
  /// The value is replaced.
  case set(JSONValue)
  /// An object: the keys that are new or changed, and those it lost.
  case keys([String: LiveChange], gone: [String])
  /// An array, written anew from its parts in order.
  case items([Part])
  /// A form this app does not know: it fits no document.
  case unreadable

  /// One part of the new array.
  public enum Part: Codable, Hashable, Sendable {
    /// `count` items of the old array from index `from`.
    case held(from: Int, count: Int)
    /// The old item at `from` with a change.
    case changed(from: Int, LiveChange)
    /// New items.
    case added([JSONValue])

    enum CodingKeys: String, CodingKey {
      case add
    }

    /// Elements of a part that takes old items: the index, then the count or the change.
    private static let oldItemElements = 2

    public init(from decoder: Decoder) throws {
      if let c = try? decoder.container(keyedBy: CodingKeys.self) {
        try decoder.expectKeys([[CodingKeys.add.rawValue]])
        self = .added(try c.decode([JSONValue].self, forKey: .add))
        return
      }
      var c = try decoder.unkeyedContainer()
      guard c.count == Self.oldItemElements else { throw Misfit() }
      let from = try c.decode(Int.self)
      if let count = try? c.decode(Int.self) {
        self = .held(from: from, count: count)
      } else {
        self = .changed(from: from, try c.decode(LiveChange.self))
      }
    }

    public func encode(to encoder: Encoder) throws {
      switch self {
      case .held(let from, let count):
        var c = encoder.unkeyedContainer()
        try c.encode(from)
        try c.encode(count)
      case .changed(let from, let change):
        var c = encoder.unkeyedContainer()
        try c.encode(from)
        try c.encode(change)
      case .added(let items):
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(items, forKey: .add)
      }
    }
  }

  /// The change does not fit the document it was applied to.
  struct Misfit: Error {}

  enum CodingKeys: String, CodingKey {
    case set, keys, gone, items
  }

  /// The key sets of the known forms.
  private static let forms: [Set<String>] = [
    [CodingKeys.set.rawValue], [CodingKeys.keys.rawValue],
    [CodingKeys.keys.rawValue, CodingKeys.gone.rawValue], [CodingKeys.items.rawValue],
  ]

  public init(from decoder: Decoder) throws {
    try decoder.expectKeys(Self.forms)
    let c = try decoder.container(keyedBy: CodingKeys.self)
    if c.contains(.keys) {
      self = .keys(try c.decode([String: LiveChange].self, forKey: .keys),
        gone: try c.decodeIfPresent([String].self, forKey: .gone) ?? [])
    } else if c.contains(.items) {
      self = .items(try c.decode([Part].self, forKey: .items))
    } else {
      self = .set(try c.decodeNullable(JSONValue.self, forKey: .set) ?? .null)
    }
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    switch self {
    case .set(let value):
      try c.encode(value, forKey: .set)
    case .keys(let changes, let gone):
      try c.encode(changes, forKey: .keys)
      if !gone.isEmpty { try c.encode(gone, forKey: .gone) }
    case .items(let parts):
      try c.encode(parts, forKey: .items)
    case .unreadable:
      break
    }
  }

  /// `old` with this change; throws `Misfit` when it is not a change of `old`.
  func applied(to old: JSONValue) throws -> JSONValue {
    switch self {
    case .set(let value):
      return value
    case .keys(let changes, let gone):
      guard case .object(var object) = old else { throw Misfit() }
      for key in gone { object[key] = nil }
      for (key, change) in changes { object[key] = try change.applied(to: object[key] ?? .null) }
      return .object(object)
    case .items(let parts):
      guard case .array(let items) = old else { throw Misfit() }
      return .array(try parts.flatMap { try $0.items(of: items) })
    case .unreadable:
      throw Misfit()
    }
  }
}

extension Decoder {
  /// Throws unless the object's keys, known to its type or not, are exactly one of `forms`.
  fileprivate func expectKeys(_ forms: [Set<String>]) throws {
    let keys = Set(try container(keyedBy: AnyKey.self).allKeys.map(\.stringValue))
    guard forms.contains(keys) else { throw LiveChange.Misfit() }
  }
}

/// Any key of a JSON object.
private struct AnyKey: CodingKey {
  let stringValue: String
  var intValue: Int? { nil }

  init(stringValue: String) { self.stringValue = stringValue }
  init?(intValue: Int) { nil }
}

extension LiveChange.Part {
  /// The items this part puts into the new array, from the old one's `items`.
  fileprivate func items(of items: [JSONValue]) throws -> [JSONValue] {
    switch self {
    case .held(let from, let count):
      guard from >= .zero, count >= .zero, from <= items.count, count <= items.count - from else {
        throw LiveChange.Misfit()
      }
      return Array(items[from..<from + count])
    case .changed(let from, let change):
      guard items.indices.contains(from) else { throw LiveChange.Misfit() }
      return [try change.applied(to: items[from])]
    case .added(let items):
      return items
    }
  }
}

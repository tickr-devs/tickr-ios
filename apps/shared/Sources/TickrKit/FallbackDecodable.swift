import Foundation

/// A state or outcome the bot sends that a newer bot may extend. A raw value this app does not know
/// decodes as `fallback`, the safe reading (unknown, failed, not protected, never running), so one
/// new value never fails the whole document that carries it.
public protocol FallbackDecodable: RawRepresentable<String>, Codable, Sendable {
  /// What a value newer than the app reads as.
  static var fallback: Self { get }
}

extension FallbackDecodable {
  public init(from decoder: Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    self = Self(rawValue: raw) ?? Self.fallback
  }
}

/// A value the bot sends as one of several (a list's item, an optional mark) that has no safe
/// reading of its own: a raw value this app does not know throws a `DecodingError` over a `NewerValue`, and the reader
/// (`decodeKnown(_:forKey:)`, `decodeEachKnown(_:forKey:)`) leaves out just what carries it.
public protocol KnownDecodable: RawRepresentable<String>, Codable, Sendable {}

/// A raw value from a bot newer than the app: the cause under the `DecodingError` that names its
/// field, so a reader that does not leave it out still says which field it is (`Wire.detail`).
struct NewerValue: Error {
  /// Whether `error` is about such a value.
  static func caused(_ error: any Error) -> Bool {
    guard case .dataCorrupted(let context)? = error as? DecodingError else { return false }
    return context.underlyingError is NewerValue
  }
}

extension KnownDecodable {
  public init(from decoder: Decoder) throws {
    let raw = try decoder.singleValueContainer().decode(String.self)
    guard let known = Self(rawValue: raw) else {
      throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: raw,
        underlyingError: NewerValue()))
    }
    self = known
  }
}

/// A value read whole, or nil when it holds a `NewerValue`. Any other error still fails the
/// document: a malformed answer is never taken for a newer one.
private struct Known<Value: Decodable>: Decodable {
  let value: Value?

  init(from decoder: Decoder) throws {
    do { value = try Value(from: decoder) } catch where NewerValue.caused(error) { value = nil }
  }
}

extension KeyedDecodingContainer {
  /// A nullable key that must be present; nil for null and for a value newer than the app.
  func decodeKnown<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T? {
    try decodeNullable(Known<T>.self, forKey: key)?.value
  }

  /// `decodeKnown` for a key added after version 1 shipped: nil when it is absent too.
  func decodeKnownIfPresent<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T? {
    try decodeIfPresent(Known<T>.self, forKey: key)?.value
  }

  /// A list without the items that hold a value newer than the app.
  func decodeEachKnown<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> [T] {
    try decode([Known<T>].self, forKey: key).compactMap(\.value)
  }

  /// `decodeEachKnown` for a key added after version 1 shipped: empty when it is absent.
  func decodeEachKnownIfPresent<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> [T] {
    try decodeIfPresent([Known<T>].self, forKey: key)?.compactMap(\.value) ?? []
  }
}

extension Verdict {
  /// A decision newer than the app (`other`), in the person's language: "unknown".
  public static var otherTitle: LocalizedStringResource { L10n.stateUnknown }
}

extension WhatIfExit {
  /// A replay's ending newer than the app: "Other reason (update the app to see it)".
  public static var otherTitle: LocalizedStringResource { L10n.reasonOther }
}

extension BotState {
  /// A bot state newer than the app (`other`), in the person's language: "unknown".
  public static var otherTitle: LocalizedStringResource { L10n.stateUnknown }
  /// Why it reads so: "Other reason (update the app to see it)".
  public static var otherNote: LocalizedStringResource { L10n.reasonOther }
}

// The system documents' states, read on their safe side.
extension LinkState: FallbackDecodable { public static let fallback = Self.unknown }
extension SleepState: FallbackDecodable { public static let fallback = Self.unknown }
extension TrainingState: FallbackDecodable { public static let fallback = Self.failed }
extension RestartOutcome: FallbackDecodable { public static let fallback = Self.failed }
extension PreflightOutcome: FallbackDecodable { public static let fallback = Self.failed }

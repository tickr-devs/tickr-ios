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

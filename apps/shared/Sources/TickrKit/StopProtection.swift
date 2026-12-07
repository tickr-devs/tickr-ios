import Foundation

extension StopState {
  /// True for a stop the broker confirmed working, or one the bot watches itself while the broker
  /// takes no stop that acts (the bot says which). A pending stop is sent and not confirmed: it
  /// does not protect the position yet. The one test of protection both apps use (TickrDesign
  /// maps it to a symbol and a tone, `Meanings.swift`).
  public var isProtected: Bool { self == .verified || self == .watched }

  /// True when every stop protects its position (also for none).
  public static func allProtected(_ states: [StopState]) -> Bool {
    states.allSatisfy(\.isProtected)
  }
}

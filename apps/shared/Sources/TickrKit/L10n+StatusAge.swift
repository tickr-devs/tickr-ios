import Foundation

/// The words of a status that no longer stands (`StatusAge`).
extension L10n {
  /// When an old status was written; argument: the New York time ("15:03:09").
  static func statusWrittenAt(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.status.writtenAt", defaultValue: "at \(time) ET", bundle: bundle)
  }
  /// The same on an earlier day; arguments: the day ("Thu Dec 24") and the New York time.
  static func statusWrittenOn(_ day: String, _ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.status.writtenOn", defaultValue: "\(day) at \(time) ET", bundle: bundle)
  }
}

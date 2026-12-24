import Foundation

extension String {
  /// Words written to follow others ("not sent: …", "en marcha") as a line of their own ("Not sent: …",
  /// "En marcha"): the first letter large, the rest as it is.
  public var sentence: String { prefix(1).localizedUppercase + dropFirst() }
}

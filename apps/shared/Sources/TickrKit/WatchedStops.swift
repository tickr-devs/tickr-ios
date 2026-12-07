import Foundation

extension StatusResponseV1 {
  /// The response as the apps show it. A stop the bot watches itself protects its position only
  /// while the bot runs: on a stale status (the bot is not writing it) each `watched` stop reads
  /// as `missing`, so no screen shows it as protected. A fresh status, or one without a watched
  /// stop, is returned as read.
  public var shown: StatusResponseV1 {
    guard stale, let positions = status?.positions, positions.contains(where: { $0.stop.state == .watched }),
      let data = try? Wire.encoder().encode(self),
      var object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return self }
    object[CodingKeys.status.stringValue] = object[CodingKeys.status.stringValue].map(Self.unwatched)
    guard let edited = try? JSONSerialization.data(withJSONObject: object),
      let response = try? Wire.decoder().decode(StatusResponseV1.self, from: edited)
    else { return self }
    return response
  }

  /// The key of a stop and of its state in the status document.
  static let stopKey = "stop"
  static let stateKey = "state"

  /// `value` with every stop's `watched` state written as `missing`.
  static func unwatched(_ value: Any) -> Any {
    if let list = value as? [Any] { return list.map(unwatched) }
    guard var object = value as? [String: Any] else { return value }
    for (key, child) in object {
      if key == stopKey, var stop = child as? [String: Any],
        stop[stateKey] as? String == StopState.watched.rawValue {
        stop[stateKey] = StopState.missing.rawValue
        object[key] = stop
      } else {
        object[key] = unwatched(child)
      }
    }
    return object
  }
}

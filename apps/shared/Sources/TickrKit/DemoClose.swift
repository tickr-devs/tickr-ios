import Foundation

/// The launch argument that shows the demo day's first position with a close at one step, for
/// screenshots of every step (`-tickr-demo-close selling`): debug builds on a Simulator only. The
/// demo's recording holds no close; this adds one to its status answers and, while the close
/// works, takes the position's stop away as the bot's close does.
enum DemoClose {
  /// The launch argument's name; the step's raw value follows it.
  static let argument = "-tickr-demo-close"

  /// The step the launch asked for; nil on a device, in a release build and without the argument.
  static let asked: CloseStep? = {
    #if DEBUG && targetEnvironment(simulator)
    let arguments = ProcessInfo.processInfo.arguments
    guard let index = arguments.firstIndex(of: argument), arguments.indices.contains(index + 1) else { return nil }
    return CloseStep(rawValue: arguments[index + 1])
    #else
    return nil
    #endif
  }()

  enum Key {
    /// Wire keys and values (docs/api.md), protocol constants.
    static let closes = "closes"
    static let symbol = "symbol"
    static let step = "step"
    static let soldQuantity = "sold_quantity"
    static let since = "since"
    static let price = "price"
    static let clientOrderID = "client_order_id"
    static let missing = "missing"
    static let noneSold = "0"
  }

  /// `body`, a status answer, with the close of its first position at `step`.
  static func inject(_ step: CloseStep, into body: Data) -> Data {
    guard var document = (try? JSONSerialization.jsonObject(with: body)) as? [String: Any],
      var status = document[DemoSource.Key.status] as? [String: Any],
      var positions = status[DemoSource.Key.positions] as? [[String: Any]], let first = positions.first,
      let symbol = first[Key.symbol] as? String else { return body }
    let since: Any = step.stuck ? (document[DemoSource.Key.servedAt] ?? NSNull()) : NSNull()
    status[Key.closes] = [[Key.symbol: symbol, Key.step: step.rawValue, Key.soldQuantity: Key.noneSold,
      Key.since: since]]
    if !step.stuck {
      positions[0][DemoSource.Key.stop] = [DemoSource.Key.state: Key.missing, Key.price: NSNull(),
        Key.clientOrderID: NSNull()]
      status[DemoSource.Key.positions] = positions
      status[DemoSource.Key.position] = positions[0]
    }
    document[DemoSource.Key.status] = status
    return (try? JSONSerialization.data(withJSONObject: document)) ?? body
  }
}

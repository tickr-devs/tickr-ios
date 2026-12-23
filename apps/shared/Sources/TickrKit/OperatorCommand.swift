import Foundation

/// An operator command as the API accepts it. The bot decides and acts; the API only queues.
public enum OperatorCommand: Hashable, Sendable {
  case entryStop(on: Bool)
  case cancelOwnOrders
  /// Cancel only the bot's working entry order in one symbol (nothing filled yet). The bot
  /// refuses it when that symbol has no working entry.
  case cancelEntry(String)
  /// Close every position the bot holds.
  case flatten
  /// Close only the bot's position in one symbol.
  case flattenSymbol(String)
  /// Graceful stop that sticks until the owner starts the bot again; refused while a trade is open.
  case stopBot
  /// The same stop with what to do with the open positions (backlog V4): close them first, or
  /// leave them open under their broker stops.
  case stopBotMode(StopMode)
  /// Cancel own working entry orders and flatten everything; entries go on (docs/api.md).
  case emergency
  /// The position in one symbol was sold by hand in the broker's app: the bot closes its trade
  /// from the broker's fills. Refused when the fills do not prove the sale.
  case soldByHand(String)
  /// Trade on the broker account with this handle (broker-accounts-v1). The bot refuses it while
  /// it has an open trade or live order, is stopping, has not read the list, or needs the owner's
  /// authorization; otherwise it records the choice and restarts on that account.
  case chooseAccount(String)

  /// API paths of the commands (docs/api.md).
  static let entryStopPath = "/commands/entry-stop"
  static let cancelOwnOrdersPath = "/commands/cancel-own-orders"
  static let flattenPath = "/commands/flatten"
  static let stopBotPath = "/commands/stop-bot"
  static let emergencyPath = "/commands/emergency"
  static let soldByHandPath = "/commands/sold-by-hand"
  static let chooseAccountPath = "/commands/choose-account"
  /// The choose-account body's key for the account's handle.
  static let accountKey = "account"
  /// The flatten, cancel-own-orders and sold-by-hand bodies' key for one symbol.
  static let symbolKey = "symbol"
  /// The stop-bot body's key for its mode.
  static let modeKey = "mode"
  /// The entry-stop body's key and its two values.
  static let stateKey = "state"
  static let on = "on"
  static let off = "off"

  public var path: String {
    switch self {
    case .entryStop: return Self.entryStopPath
    case .cancelOwnOrders, .cancelEntry: return Self.cancelOwnOrdersPath
    case .flatten, .flattenSymbol: return Self.flattenPath
    case .stopBot, .stopBotMode: return Self.stopBotPath
    case .emergency: return Self.emergencyPath
    case .soldByHand: return Self.soldByHandPath
    case .chooseAccount: return Self.chooseAccountPath
    }
  }

  /// Exact JSON body the API requires.
  public var body: [String: String] {
    switch self {
    case .entryStop(let on): return [Self.stateKey: on ? Self.on : Self.off]
    case .flattenSymbol(let symbol), .cancelEntry(let symbol), .soldByHand(let symbol):
      return [Self.symbolKey: symbol]
    case .chooseAccount(let handle): return [Self.accountKey: handle]
    case .stopBotMode(let mode): return [Self.modeKey: mode.rawValue]
    case .cancelOwnOrders, .flatten, .stopBot, .emergency: return [:]
    }
  }

  public var kind: CommandKind {
    switch self {
    case .entryStop(let on): return on ? .entryStopOn : .entryStopOff
    case .cancelOwnOrders, .cancelEntry: return .cancelOwnOrders
    case .flatten, .flattenSymbol: return .flatten
    case .stopBot, .stopBotMode: return .stopBot
    case .emergency: return .emergency
    case .soldByHand: return .soldByHand
    case .chooseAccount: return .chooseAccount
    }
  }
}

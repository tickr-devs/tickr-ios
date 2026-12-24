import Foundation

/// What the trading mode card asks in a sheet.
public enum LiveQuestion: String, Identifiable, Sendable {
  case on, off
  /// This device needs a new sign-in, Face ID or Touch ID, before it can confirm anything.
  case device
  public var id: String { rawValue }
}

/// What Settings' trading mode card shows of live trading, the same on every app: the bot's state
/// (GET /broker) with what this device can do about it.
public struct LiveCard: Hashable, Sendable {
  public enum State: Hashable, Sendable {
    /// Something still stands before it: the card shows the checks.
    case locked
    /// Off, and it can be turned on.
    case ready
    case starting
    case on
    case limitsChanged
    case turningOff
    /// A state from a newer bot.
    case other
  }

  /// The real-money environment, as the requests name it.
  public let environment: String
  public let state: State
  /// The account its key trades, as the bot names it ("Margin ···3307"); nil without a key.
  public let account: String?
  /// Whether changed money limits wait for the owner's confirmation.
  public let limitsToConfirm: Bool

  /// Nil without a real-money environment, and from a bot that cannot be asked to switch.
  public init?(_ document: BrokerV1) {
    guard let live = document.environments.first(where: { $0.realMoney }), let told = live.liveState else {
      return nil
    }
    environment = live.environment
    account = live.active?.accountLabel
    limitsToConfirm = live.limitsToConfirm
    state = switch told {
    case .off: live.liveReady == true ? .ready : .locked
    case .starting: .starting
    case .on: .on
    case .limitsChanged: .limitsChanged
    case .turningOff: .turningOff
    case .other: .other
    }
  }

  /// Whether there is something for the owner to confirm with Face ID or Touch ID, so the card
  /// reads it from the bot (`LiveSwitch.look`).
  public var asksToConfirm: Bool { state == .ready || limitsToConfirm }

  /// Whether `question` still has something to ask: another device may have answered it.
  public func asks(_ question: LiveQuestion) -> Bool {
    switch question {
    case .on: state == .ready
    case .off: canTurnOff
    case .device: asksToConfirm
    }
  }

  /// Whether a turn-off means anything now. A state this app does not know keeps it: turning off
  /// is always safe to ask.
  public var canTurnOff: Bool {
    switch state {
    case .starting, .on, .limitsChanged, .other: true
    case .locked, .ready, .turningOff: false
    }
  }
}

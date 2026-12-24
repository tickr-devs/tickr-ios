import Foundation

/// What Settings' broker account card shows (board PBrokerAccount, variant A), the same on every
/// app: the listed accounts, the line under them and, while a choice is refused, why.
public struct BrokerAccountCard: Hashable, Sendable {
  /// The line under the accounts.
  public enum Note: Hashable, Sendable {
    /// The bot trades the one account it can: nothing to choose.
    case trading
    /// No account chosen yet: the bot trades the one in use (its `name`) until one is.
    case notChosen(String)
    /// The chosen account (its `name`) differs from the one in use: the bot is restarting on it.
    case switching(String)
    /// The chosen account is not listed: entries are stopped until another one is chosen.
    case missing
  }

  public let accounts: [BrokerAccountV1]
  public let note: Note
  /// Why a choice is refused now; nil when one can be made.
  public let blocked: AccountSwitchBlock?
  /// When the list was read; nil until a read succeeded.
  public let readAt: Date?

  /// The read time beside the title: none while the list is not read, whose notice says it.
  public var headerReadAt: Date? { blocked == .listNotRead ? nil : readAt }

  public init(_ document: BrokerAccountsV1) {
    accounts = document.accounts
    blocked = document.switchBlocked
    readAt = document.readAt?.date
    let inUse = document.accounts.first(where: \.inUse)
    let chosen = document.accounts.first(where: \.chosen)
    if document.chosenMissing {
      note = .missing
    } else if let chosen, !chosen.inUse {
      note = .switching(Self.name(chosen))
    } else if chosen == nil, let inUse, document.accounts.contains(where: { Self.choosable($0) }) {
      note = .notChosen(Self.name(inUse))
    } else {
      note = .trading
    }
  }

  /// Whether the operator can pick `account`: one the bot can trade and does not trade now.
  public static func choosable(_ account: BrokerAccountV1) -> Bool {
    account.tradable && !account.inUse && !account.chosen
  }

  /// The account picked first: the only choosable one when the chosen account is missing, so the
  /// hold card is there at once; otherwise none until the operator taps one.
  public var preselected: BrokerAccountV1? {
    guard note == .missing else { return nil }
    let choosable = accounts.filter(Self.choosable)
    return choosable.count == 1 ? choosable.first : nil
  }

  /// The badge of a row: in use, or chosen while the bot restarts on it; nil for the others.
  public static func badge(_ account: BrokerAccountV1) -> LocalizedStringResource? {
    if account.inUse { return BrokerAccountText.inUse }
    return account.chosen ? BrokerAccountText.chosen : nil
  }

  /// An account as a sentence names it: "···4821", or its label when the broker lists no number,
  /// so a sentence never names an empty account.
  public static func name(_ account: BrokerAccountV1) -> String {
    account.numberLast4 == nil ? account.label : masked(account.numberLast4)
  }

  /// Whether a failed read of the list says the bot has no such route (an older bot, the demo
  /// day): no card then, rather than a failure.
  public static func notServed(_ error: Error) -> Bool {
    if case .notServed = error as? APIError { return true }
    return false
  }

  /// "···4821": an account's last four as the card writes them; the label alone without a number.
  public static func masked(_ last4: String?) -> String {
    last4.map { BrokerAccountText.mask + $0 } ?? ""
  }

  /// The line under the accounts; none while a choice is refused, whose notice says what matters.
  public var noteText: LocalizedStringResource? {
    guard blocked == nil else { return nil }
    switch note {
    case .trading: return accounts.first(where: \.inUse).map { BrokerAccountText.tradingNote(Self.name($0)) }
    case .notChosen(let name): return BrokerAccountText.notChosenNote(name)
    case .switching: return nil
    case .missing: return nil
    }
  }

  /// Why a choice is refused: a title and a line under it.
  public var blockedText: (title: LocalizedStringResource, line: LocalizedStringResource)? {
    switch blocked {
    case nil: return nil
    case .tradesOpen: return (BrokerAccountText.tradesOpen, BrokerAccountText.tradesOpenLine)
    case .stopping: return (BrokerAccountText.stopping, BrokerAccountText.stoppingLine)
    case .listNotRead:
      return (BrokerAccountText.notRead, readAt.map { BrokerAccountText.lastRead(ClockText.minutes($0)) }
        ?? BrokerAccountText.neverRead)
    case .authorizedEnvironment: return (BrokerAccountText.authorized, BrokerAccountText.authorizedLine)
    case .other: return (BrokerAccountText.blockedOther, L10n.reasonOther)
    }
  }
}

import SwiftUI
import TickrDesign
import TickrKit

/// Settings' broker account card (board PBrokerAccount, variant A): the accounts the bot's broker
/// key lists, with the one in use badged and the ones it cannot trade greyed. A tap on another
/// margin account picks it and a held card (the bot restarts on it) chooses it; while the bot
/// refuses a choice the card is greyed and one line under it says why. No menu or picker: the
/// rows are the choice.
struct BrokerAccountSection: View {
  /// Symbol of an account's row.
  static let accountSymbol = "building.columns.fill"
  /// Symbol on the hold card.
  static let chooseSymbol = "arrow.triangle.swap"
  /// Symbol of the picked row's mark.
  static let pickedSymbol = "checkmark"
  /// Accessibility id of the hold card, for the UI tests.
  static let holdID = "settings-broker-account-hold"

  let accounts: BrokerAccountsV1
  @Environment(AppModel.self) private var model
  @Environment(\.dynamicTypeSize) private var typeSize
  /// The handle of the account the operator tapped; nil until one is.
  @State private var picked: String?

  var body: some View {
    let card = BrokerAccountCard(accounts)
    SettingsCard(BrokerAccountText.title, note: card.noteText) {
      if let readAt = card.headerReadAt {
        Text(BrokerAccountText.read(ClockText.minutes(readAt)))
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textQuaternary)
      }
    } content: {
      if card.note == .missing {
        TitledNotice(BrokerAccountText.missing, line: BrokerAccountText.missingLine, systemImage: Symbols.failure,
          tone: .loss)
      }
      ForEach(card.accounts) { account in
        row(account, picked: target(card)?.handle == account.handle, open: card.blocked == nil)
      }
      if case .switching(let name) = card.note {
        TitledNotice(BrokerAccountText.switching(name), line: BrokerAccountText.switchingLine,
          systemImage: Self.chooseSymbol, tone: .accent)
      }
      if let account = target(card) {
        holdCard(account, blocked: card.blocked != nil)
      }
      if let blocked = card.blockedText {
        TitledNotice(blocked.title, line: blocked.line, systemImage: Symbols.gateClosed, tone: .warning)
        if card.blocked == .listNotRead {
          Button { Task { await model.refreshBrokerAccounts() } } label: { Text(BrokerAccountText.tryAgain) }
        }
      }
    }
    // A list without the picked account (read again meanwhile) forgets the pick.
    .onChange(of: accounts) { _, new in
      if let picked, !new.accounts.contains(where: { $0.handle == picked && BrokerAccountCard.choosable($0) }) {
        self.picked = nil
      }
    }
  }

  /// The account the hold card chooses: the one tapped, or the only one to choose when the chosen
  /// account is gone.
  private func target(_ card: BrokerAccountCard) -> BrokerAccountV1? {
    if let picked, let account = card.accounts.first(where: { $0.handle == picked }),
      BrokerAccountCard.choosable(account) {
      return account
    }
    return card.preselected
  }

  /// One account: its name and last four, its badge, and why the bot cannot trade it. `open`: a
  /// choice can be made now, so a choosable row is a button; while one is refused no row is.
  @ViewBuilder
  private func row(_ account: BrokerAccountV1, picked: Bool, open: Bool) -> some View {
    // A row of its own, not SettingsRow: the line under the name wraps there at any length (a
    // translation). The icon stands as SettingsRow's does: beside the name, and at accessibility
    // text sizes over it with the mark under it, so the name keeps the row's width and no word
    // is split.
    let icon = SettingsIcon(Self.accountSymbol, tone: account.tradable ? .accent : .neutral)
    let words = VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(verbatim: account.label + " " + BrokerAccountCard.masked(account.numberLast4))
      if !account.tradable {
        Text(BrokerAccountText.marginOnly)
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textQuaternary)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
    let face = Group {
      if typeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
          icon
          words
          mark(account, picked: picked)
        }
      } else {
        HStack(spacing: Tokens.Space.s) {
          Label { words } icon: { icon }
          mark(account, picked: picked)
        }
      }
    }
    .contentShape(Rectangle())
    if open, BrokerAccountCard.choosable(account) {
      Button { self.picked = account.handle } label: { face }
        .foregroundStyle(Palette.textPrimary)
        .accessibilityAddTraits(picked ? .isSelected : [])
    } else {
      face.foregroundStyle(account.tradable ? Palette.textPrimary : Palette.textQuaternary)
    }
  }

  /// The row's mark: its badge (in use, chosen), or a check on the picked row.
  @ViewBuilder
  private func mark(_ account: BrokerAccountV1, picked: Bool) -> some View {
    if let badge = BrokerAccountCard.badge(account) {
      Badge(badge, tone: .accent)
    } else if picked {
      Image(systemName: Self.pickedSymbol).foregroundStyle(Palette.accent)
    }
  }

  /// Hold to trade on the picked account; greyed while the bot refuses a choice.
  private func holdCard(_ account: BrokerAccountV1, blocked: Bool) -> some View {
    let command = OperatorCommand.chooseAccount(account.handle)
    let name = BrokerAccountCard.name(account)
    let sent = CommandPress.command(command)
    return FollowedCard(sent) {
      ActionCard(Text(BrokerAccountText.holdTitle(name)), done: Text(BrokerAccountText.switching(name)),
        consequence: Text(BrokerAccountText.holdLine), symbol: Self.chooseSymbol, tone: .accent,
        press: .hold(seconds: Tokens.Hold.closeSeconds), phase: model.phase(command), busy: Text(sent.busyTitle),
        busyLine: Text(model.desk.line(sent))) {
        Task { await model.send(command) }
      }
      // Dimmed only while it could be held: a sent choice shows its progress whatever blocks the next.
      .disabled(model.phase(command) == .ready && (blocked || !model.canCommand))
      .accessibilityIdentifier(Self.holdID)
    }
    // The card ends its group: no separator under it.
    .listRowSeparator(.hidden, edges: .bottom)
  }
}

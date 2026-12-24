import SwiftUI
import TickrDesign
import TickrKit

/// Settings › General's broker account card (board PBrokerAccount, variant A), under Connection:
/// the accounts the bot's broker key lists, with the one in use badged and the ones it cannot
/// trade greyed. A click on another margin account picks it and a held card (the bot restarts on
/// it) chooses it; while the bot refuses a choice the card is greyed and one line under it says
/// why. No menu or picker: the rows are the choice.
struct BrokerAccountSection: View {
  /// Symbol of an account's row.
  static let accountSymbol = "building.columns.fill"
  /// Symbol on the hold card and the switch notice.
  static let chooseSymbol = "arrow.triangle.swap"
  /// Symbol of the picked row's mark.
  static let pickedSymbol = "checkmark"

  @Environment(AppModel.self) private var model
  /// The handle of the account the operator clicked; nil until one is.
  @State private var picked: String?

  var body: some View {
    // A stack, not a Group: a Group with no content yet has no view to run the task on, so the
    // first read would never start.
    VStack(spacing: 0) {
      if let accounts = model.brokerAccounts {
        card(BrokerAccountCard(accounts))
          // A list without the picked account (read again meanwhile) forgets the pick.
          .onChange(of: accounts) { _, new in
            if let picked, !new.accounts.contains(where: { $0.handle == picked && BrokerAccountCard.choosable($0) }) {
              self.picked = nil
            }
          }
      } else if let error = model.brokerAccountsError {
        SettingsCard(BrokerAccountText.title) {
          ReadFailureNote(BrokerAccountText.readFailed, detail: error, standsAlone: true)
        }
      }
    }
    // Keyed by the bot's address: a new connection follows its own list.
    .task(id: model.endpoint) { await model.followBrokerAccounts() }
  }

  private func card(_ card: BrokerAccountCard) -> some View {
    SettingsCard(BrokerAccountText.title, footnote: card.noteText.map { Text($0) }) {
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        if card.note == .missing {
          TitledNotice(BrokerAccountText.missing, line: BrokerAccountText.missingLine, systemImage: Symbols.failure,
            tone: .loss)
        }
        ForEach(card.accounts) { account in
          row(account, picked: target(card)?.handle == account.handle, open: card.blocked == nil)
        }
        if case .switching(let name) = card.note {
          TitledNotice(BrokerAccountText.switching(name),
            line: BrokerAccountText.switchingLine, systemImage: Self.chooseSymbol, tone: .accent)
        }
        if let account = target(card) {
          holdCard(account, blocked: card.blocked != nil)
        }
        if let blocked = card.blockedText {
          TitledNotice(blocked.title, line: blocked.line, systemImage: Symbols.gateClosed, tone: .warning)
          if card.blocked == .listNotRead {
            Button { Task { await model.refreshBrokerAccounts() } } label: { Text(BrokerAccountText.tryAgain) }
              .buttonStyle(.command(.secondary(.accent)))
              .fixedSize()
          }
        }
      }
    } trailing: {
      if let readAt = card.headerReadAt {
        Text(BrokerAccountText.read(ClockText.minutes(readAt)))
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textQuaternary)
      }
    }
  }

  /// The account the hold card chooses: the one clicked, or the only one to choose when the
  /// chosen account is gone.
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
    let face = HStack(spacing: Tokens.Space.s) {
      Image(systemName: Self.accountSymbol)
        .foregroundStyle(account.tradable ? Palette.accentText : Palette.textQuaternary)
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        HStack(spacing: Tokens.Space.xs) {
          Text(verbatim: account.label)
          Text(verbatim: BrokerAccountCard.masked(account.numberLast4))
            .font(Tokens.Typography.calloutMono)
        }
        .foregroundStyle(account.tradable ? Palette.textPrimary : Palette.textQuaternary)
        if !account.tradable {
          Text(BrokerAccountText.marginOnly)
            .font(Tokens.Typography.annotation)
            .foregroundStyle(Palette.textQuaternary)
        }
      }
      // The name and its line take the row's width, so a long line (a translation) wraps at its end.
      .frame(maxWidth: .infinity, alignment: .leading)
      if let badge = BrokerAccountCard.badge(account) {
        Badge(badge, tone: .accent)
      } else if picked {
        Image(systemName: Self.pickedSymbol).foregroundStyle(Palette.accentText)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .contentShape(Rectangle())
    if open, BrokerAccountCard.choosable(account) {
      Button { self.picked = account.handle } label: { face }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
    } else {
      face
    }
  }

  /// Hold to trade on the picked account; greyed while the bot refuses a choice.
  private func holdCard(_ account: BrokerAccountV1, blocked: Bool) -> some View {
    let command = OperatorCommand.chooseAccount(account.handle)
    let name = BrokerAccountCard.name(account)
    let phase = model.phase(of: command)
    let sent = CommandPress.command(command)
    return FollowedCard(sent) {
      ActionCard(Text(BrokerAccountText.holdTitle(name)), done: Text(BrokerAccountText.switching(name)),
        consequence: Text(BrokerAccountText.holdLine), symbol: Self.chooseSymbol, tone: .accent,
        press: .hold(seconds: Tokens.Hold.closeSeconds), phase: phase, busy: Text(sent.busyTitle),
        busyLine: Text(model.desk.line(sent))) {
        Task { await model.send(command, title: Board.commandTitle(.chooseAccount)) }
      }
      // Dimmed only while it could be held: a sent choice shows its progress whatever blocks the next.
      .disabled(phase == .ready && (blocked || !model.commandsEnabled))
    }
  }
}

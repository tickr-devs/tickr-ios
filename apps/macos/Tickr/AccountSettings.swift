import SwiftUI
import TickrDesign
import TickrKit
#if os(iOS)
import UIKit
#endif

extension AppModel {
  /// Whether an account is signed in: at the bot's own address, and on the iPad's demo day, whose
  /// address stands in the bot's place while the sign-in is kept. Nobody is at another address.
  func accountSignedIn(_ signIn: SignInState) -> Bool {
    address == BotAddress.url ? signedIn : DemoDay.isDemo(address) && signIn.signedIn
  }

  /// The signed-in email; nil when nobody is signed in or it is not known.
  func signedInAccount(_ signIn: SignInState) -> String? {
    accountSignedIn(signIn) ? signIn.email : nil
  }

  /// Whether the broker's page has something to show: the accounts, the keys, or why they could not
  /// be read.
  var showsBroker: Bool {
    brokerAccounts != nil || brokerAccountsError != nil || broker.document != nil || broker.error != nil
  }
}

/// Settings' account page: who is signed in, the ways to the broker's and the devices' pages, and
/// Sign Out. The bot's address and controls are under "Status and control", not
/// here.
struct AccountSettings: View {
  @Environment(AppModel.self) private var model
  @State private var signIn = Container.shared.signInState()
  @State private var signingOut = false
  @State private var signedInDevices = Container.shared.signedInDevices()
  @Environment(\.guestSignIn) private var guestSignIn
  /// Opens the broker's page and the devices' page.
  let openBroker: () -> Void
  let openDevices: () -> Void

  /// Side of the avatar, in points.
  static let avatar: CGFloat = 52
  /// Font of the email: 15-point semibold on the Mac.
  static let emailFont = Font.system(.title3, weight: .semibold)
  /// SF Symbol of Sign Out.
  static let signOutSymbol = "rectangle.portrait.and.arrow.right"
  /// Accessibility ids of the broker row and Sign Out, for the UI tests.
  static let brokerID = "settings-broker"
  /// Accessibility id of the devices row, for the UI tests.
  static let devicesID = "settings-devices"
  static let signOutID = "settings-sign-out"

  /// Which device Sign Out signs out.
  #if os(macOS)
  private static var outHint: LocalizedStringResource { L10n.SignIn.outHintMac }
  #else
  private static var outHint: LocalizedStringResource {
    UIDevice.current.userInterfaceIdiom == .pad ? L10n.SignIn.outHintIPad : L10n.SignIn.outHintIPhone
  }
  #endif

  private var signedIn: Bool { model.accountSignedIn(signIn) }

  var body: some View {
    if let guestSignIn {
      GuestAccountCard(signIn: guestSignIn)
    } else {
      account
    }
  }

  @ViewBuilder private var account: some View {
    identity.task(id: model.endpoint) { await signedInDevices.follow(model.devicesClient) }
    // A bot without the list and the keys (an older one) has no row; a failed read says so on its page.
    if model.showsBroker { BrokerRow(action: openBroker) }
    if signedIn {
      if signedInDevices.exists { devices }
      signOut
    }
  }

  private var identity: some View {
    HStack(spacing: Tokens.Space.m) {
      AccountAvatar(email: model.signedInAccount(signIn), side: Self.avatar)
      if signedIn {
        Text(verbatim: signIn.email ?? String(localized: L10n.SignIn.signedInNoEmail))
          .font(Self.emailFont)
          .foregroundStyle(Palette.textPrimary)
          .textSelection(.enabled)
      } else {
        // A development address asks for no sign-in: the address is all there is to say.
        Text(verbatim: model.address.host() ?? model.address.absoluteString)
          .font(Tokens.Typography.bodyMono)
          .foregroundStyle(Palette.textSecondary)
          .textSelection(.enabled)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .padding(Tokens.Space.l)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tickrCard(radius: Tokens.Notifications.cardRadius)
  }

  private var devices: some View {
    Button(action: openDevices) {
      HStack(spacing: Tokens.Space.m) {
        SettingsTile(systemImage: SettingsTab.devicesSymbol)
        Text(DeviceText.title)
          .font(Tokens.Typography.body.weight(.semibold))
          .foregroundStyle(Palette.textPrimary)
          .frame(maxWidth: .infinity, alignment: .leading)
        if let count = signedInDevices.count {
          Text(verbatim: String(count))
            .font(Tokens.Typography.callout)
            .foregroundStyle(Palette.textTertiary)
        }
        Chevron().foregroundStyle(Palette.textQuaternary)
      }
      .padding(Tokens.Space.m)
      .contentShape(Rectangle())
      .tickrCard(radius: Tokens.Notifications.cardRadius)
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier(Self.devicesID)
  }

  /// Held, not asked about twice: the hold is the confirmation, and the line beside it says what
  /// it does.
  private var signOut: some View {
    LineBeside(Text(Self.outHint)) {
      ActionCard(Text(L10n.SignIn.signOut), done: Text(L10n.SignIn.signOut), consequence: Text(Self.outHint),
        symbol: Self.signOutSymbol, tone: .loss, press: .hold(seconds: Tokens.Hold.closeSeconds),
        phase: signingOut ? .loading : .ready, busy: Text(L10n.Account.signingOut)) {
        signingOut = true
        Task {
          await DeviceSignOut.run()
          signingOut = false
        }
      }
      .accessibilityIdentifier(Self.signOutID)
    }
    .padding(Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tickrCard(radius: Tokens.Notifications.cardRadius)
  }
}

/// A command with its line beside it, or under it where the page leaves the line too little room (a
/// long translation on the unfolded iPhone).
struct LineBeside<Card: View>: View {
  let line: Text
  let tone: Color
  let card: Card

  init(_ line: Text, tone: Color = Palette.textTertiary, @ViewBuilder card: () -> Card) {
    self.line = line
    self.tone = tone
    self.card = card()
  }

  var body: some View {
    LineBesidePlace {
      card.commandLineBeside()
      line
        .font(Tokens.Typography.callout)
        .foregroundStyle(tone)
        .fixedSize(horizontal: false, vertical: true)
        // The button's value already says it.
        .accessibilityHidden(true)
    }
  }
}

/// Places a command and its line (`LineBeside`): side by side, centred on each other, while the line
/// gets `Tokens.Buttons.lineBesideLeast`; else the line under the command from the same edge. A
/// layout rather than two views to choose from, so a hold goes on when the place changes. The
/// command is as wide as its words, never wider than the page.
struct LineBesidePlace: Layout {
  /// The share of a row's spare height above the lower of its two views: centred.
  static let middle: CGFloat = 0.5

  /// The command and its line in one width, from the leading top corner.
  private struct Frames {
    let command: CGRect
    let line: CGRect

    var size: CGSize { command.union(line).size }
  }

  /// Whether the line stands beside a command `command` points wide on a page of `width`.
  static func beside(command: CGFloat, width: CGFloat) -> Bool {
    width - command - Tokens.Space.m >= Tokens.Buttons.lineBesideLeast
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    frames(proposal.width, subviews)?.size ?? .zero
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    // The proposal as it was sized by: no width there means none here, or a short line would be sized
    // beside the command and placed under it.
    guard let frames = frames(proposal.width, subviews) else { return }
    for (view, frame) in zip(subviews, [frames.command, frames.line]) {
      view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
        proposal: ProposedViewSize(frame.size))
    }
  }

  /// nil without its two views. `width` nil: as wide as both ask for.
  private func frames(_ width: CGFloat?, _ subviews: Subviews) -> Frames? {
    guard let command = subviews.first, let line = subviews.dropFirst().first else { return nil }
    let width = width ?? .infinity
    let commandWidth = min(command.sizeThatFits(.unspecified).width, width)
    let commandSize = CGSize(width: commandWidth,
      height: command.sizeThatFits(ProposedViewSize(width: commandWidth, height: nil)).height)
    guard Self.beside(command: commandWidth, width: width) else {
      let lineSize = line.sizeThatFits(ProposedViewSize(width: width, height: nil))
      return Frames(command: CGRect(origin: .zero, size: commandSize),
        line: CGRect(origin: CGPoint(x: 0, y: commandSize.height + Tokens.Buttons.lineGap), size: lineSize))
    }
    let left = commandWidth + Tokens.Space.m
    let lineSize = line.sizeThatFits(ProposedViewSize(width: width - left, height: nil))
    let height = max(commandSize.height, lineSize.height)
    return Frames(command: CGRect(origin: CGPoint(x: 0, y: (height - commandSize.height) * Self.middle), size: commandSize),
      line: CGRect(origin: CGPoint(x: left, y: (height - lineSize.height) * Self.middle), size: lineSize))
  }
}

/// The symbol at the head of a row that opens something, on a tile of its colour.
struct SettingsTile: View {
  let systemImage: String

  /// Side of the tile at the default text size, in points; it grows with the text.
  static let side: CGFloat = 32

  var body: some View {
    SymbolTile(systemImage, font: Tokens.Typography.body, ink: Palette.infoText,
      fill: Palette.info.opacity(Tokens.Opacity.glow), side: Self.side, style: .body)
  }
}

/// The account page's way to the broker's: the account the bot trades, or in amber that one has to
/// be chosen.
private struct BrokerRow: View {
  @Environment(AppModel.self) private var model
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: Tokens.Space.m) {
        SettingsTile(systemImage: SettingsTab.brokerSymbol)
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          Text(L10n.Account.broker)
            .font(Tokens.Typography.body.weight(.semibold))
            .foregroundStyle(Palette.textPrimary)
          if model.headline.choosesAccount {
            Text(L10n.Account.chooseBroker).foregroundStyle(Palette.warningText)
          } else if let account = model.brokerAccounts?.accounts.first(where: \.inUse) {
            HStack(spacing: Tokens.Space.xs) {
              Text(verbatim: account.label)
              Text(verbatim: BrokerAccountCard.masked(account.numberLast4)).font(Tokens.Typography.calloutMono)
            }
            .foregroundStyle(Palette.textTertiary)
          }
        }
        .font(Tokens.Typography.callout)
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        Chevron().foregroundStyle(Palette.textQuaternary)
      }
      .padding(Tokens.Space.m)
      .contentShape(Rectangle())
      .tickrCard(radius: Tokens.Notifications.cardRadius)
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier(AccountSettings.brokerID)
  }
}

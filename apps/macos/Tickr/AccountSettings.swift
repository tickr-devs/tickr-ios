import SwiftUI
import TickrDesign
import TickrKit
#if os(iOS)
import UIKit
#endif

/// The account's first letter in a round tinted tile: at the sidebar's foot, in the Settings list
/// and on the account's page. An amber dot on it says the account needs a decision.
struct AccountAvatar: View {
  /// SF Symbol shown when the account's email is not known.
  private static let personSymbol = "person.fill"
  /// Side of the amber dot and the width of the ring that parts it from the tile, in points.
  private static let dot: CGFloat = 9
  private static let dotRing: CGFloat = 2

  /// The signed-in email; nil when it is not known or nobody is signed in.
  let email: String?
  let side: CGFloat
  var needsYou = false

  var body: some View {
    Group {
      if let letter = email?.first {
        Text(verbatim: String(letter).uppercased())
      } else {
        Image(systemName: Self.personSymbol)
      }
    }
    .font(Tokens.Typography.avatar(side: side))
    .foregroundStyle(Palette.accentText)
    .frame(width: side, height: side)
    .background(Palette.accent.opacity(Tokens.Opacity.glow), in: Circle())
    .overlay(Circle().strokeBorder(Palette.accent.opacity(Tokens.Opacity.faint), lineWidth: Tokens.Stroke.thin))
    .overlay(alignment: .topTrailing) {
      if needsYou {
        Circle().fill(Palette.warning)
          .frame(width: Self.dot, height: Self.dot)
          .padding(Self.dotRing)
          .background(Palette.surface, in: Circle())
          .offset(x: Self.dotRing, y: -Self.dotRing)
      }
    }
    .accessibilityHidden(true)
  }
}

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
}

/// Settings' account page: who is signed in, the way to the broker's page, and Sign Out. The bot's
/// address and controls are under "Status and control", not here.
struct AccountSettings: View {
  @Environment(AppModel.self) private var model
  @State private var signIn = Container.shared.signInState()
  @State private var signingOut = false
  /// Opens the broker's page.
  let openBroker: () -> Void

  /// Side of the avatar, in points.
  static let avatar: CGFloat = 52
  /// Font of the email: 15-point semibold on the Mac.
  static let emailFont = Font.system(.title3, weight: .semibold)
  /// SF Symbol of Sign Out.
  static let signOutSymbol = "rectangle.portrait.and.arrow.right"
  /// Accessibility ids of the broker row and Sign Out, for the UI tests.
  static let brokerID = "settings-broker"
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
    identity
    BrokerRow(action: openBroker)
    if signedIn { signOut }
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

  /// Held, not asked about twice: the hold is the confirmation, and the line beside it says what
  /// it does.
  private var signOut: some View {
    HStack(spacing: Tokens.Space.m) {
      ActionCard(Text(L10n.SignIn.signOut), done: Text(L10n.SignIn.signOut), consequence: Text(Self.outHint),
        symbol: Self.signOutSymbol, tone: .loss, press: .hold(seconds: Tokens.Hold.closeSeconds),
        phase: signingOut ? .loading : .ready, busy: Text(L10n.Account.signingOut)) {
        signingOut = true
        Task {
          await DeviceSignOut.run()
          signingOut = false
        }
      }
      .commandLineBeside()
      .fixedSize()
      .accessibilityIdentifier(Self.signOutID)
      Text(Self.outHint)
        .font(Tokens.Typography.callout)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityHidden(true)
    }
    .padding(Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tickrCard(radius: Tokens.Notifications.cardRadius)
  }
}

/// The account page's way to the broker's: the account the bot trades, or in amber that one has to
/// be chosen.
private struct BrokerRow: View {
  @Environment(AppModel.self) private var model
  let action: () -> Void

  /// Side of the symbol's tile, in points.
  static let tile: CGFloat = 32

  var body: some View {
    Button(action: action) {
      HStack(spacing: Tokens.Space.m) {
        Image(systemName: SettingsTab.brokerSymbol)
          .foregroundStyle(Palette.infoText)
          .frame(width: Self.tile, height: Self.tile)
          .background(Palette.info.opacity(Tokens.Opacity.glow),
            in: RoundedRectangle(cornerRadius: Tokens.Radius.small, style: .continuous))
          .accessibilityHidden(true)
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
    // The account's name is read here too, so the row says it before the page is opened.
    .task(id: model.endpoint) { await model.followBrokerAccounts() }
  }
}

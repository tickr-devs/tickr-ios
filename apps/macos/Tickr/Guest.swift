import SwiftUI
import TickrDesign
import TickrKit

/// The way from any screen back to the sign-in, while nobody is signed in at the bot's own address
/// (mockup row ideas-signedout). Nil in the environment when somebody is, and at a development
/// address, which asks for no sign-in: every signed-out look asks this one value. A struct, not a
/// bare closure, so the environment entry does not invalidate its readers on every update.
public struct GuestSignIn {
  let run: @MainActor () -> Void

  /// - Parameter run: turns the demo day off and shows the sign-in screen.
  public init(run: @escaping @MainActor () -> Void) {
    self.run = run
  }

  @MainActor public func callAsFunction() { run() }
}

/// What the sign-in screen offers without an account (`GuestCard`).
public struct WithoutAccount {
  let demoDay: @MainActor () -> Void
  let appSettings: @MainActor () -> Void

  /// - Parameters:
  ///   - demoDay: turns the demo day on, which takes the sign-in's place.
  ///   - appSettings: opens Settings at what belongs to the app.
  public init(demoDay: @escaping @MainActor () -> Void, appSettings: @escaping @MainActor () -> Void) {
    self.demoDay = demoDay
    self.appSettings = appSettings
  }
}

extension EnvironmentValues {
  /// Nil unless nobody is signed in (`GuestSignIn`).
  @Entry public var guestSignIn: GuestSignIn?
  /// What the sign-in screen offers without an account; nil offers nothing.
  @Entry public var withoutAccount: WithoutAccount?
}

/// Sizes and symbols of the signed-out looks.
enum GuestLayout {
  /// SF Symbol of a person: the banner's tile.
  static let personSymbol = "person"
  /// SF Symbol of the demo day.
  static let demoSymbol = "theatermasks.fill"
  /// SF Symbol of the app's settings.
  static let settingsSymbol = "gearshape.fill"
  /// Side of the avatar on Settings' account page, in points.
  static let pageAvatar: CGFloat = 64
  /// Side of the avatar in the menu-bar panel, in points.
  static let panelAvatar: CGFloat = 44
  /// Widest "Sign in" on Settings' account page, in points.
  static let pageButton: CGFloat = 260
  /// Accessibility ids, for the UI tests.
  static let bannerSignInID = "guest-banner-sign-in"
  static let accountSignInID = "guest-account-sign-in"
  static let panelSignInID = "guest-panel-sign-in"
  static let demoDayID = "guest-demo-day"
  static let appSettingsID = "guest-app-settings"
}

/// Over the demo day's cards while nobody is signed in: what these screens are, and "Sign in".
/// Nothing with an account.
public struct GuestBanner: View {
  @Environment(\.guestSignIn) private var signIn
  @Environment(\.dynamicTypeSize) private var typeSize

  public init() {}

  public var body: some View {
    if let signIn {
      let row = typeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.s))
        : AnyLayout(HStackLayout(alignment: .center, spacing: Tokens.Space.m))
      row {
        SymbolTile(GuestLayout.personSymbol, ink: Palette.accentText, fill: Palette.accent.opacity(Tokens.Opacity.glow))
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          Text(GuestWords.title)
            .font(Tokens.Typography.callout.weight(.semibold))
            .foregroundStyle(Palette.textPrimary)
          Text(GuestWords.demoLine)
            .font(Tokens.Typography.caption)
            .foregroundStyle(Palette.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        Button { signIn() } label: { Text(GuestWords.signIn).fixedSize() }
          .buttonStyle(.action(.primary, size: .compact))
          .accessibilityIdentifier(GuestLayout.bannerSignInID)
      }
      .padding(Tokens.Space.m)
      .bannerGround(.accent)
    }
  }
}

/// Under the sign-in's card: the demo day and the app's own settings, which need no account.
struct GuestCard: View {
  let offers: WithoutAccount

  var body: some View {
    Card(GuestWords.card, tone: .accent) {
      VStack(spacing: .zero) {
        row(GuestWords.demoDay, GuestLayout.demoSymbol, .warning, id: GuestLayout.demoDayID, action: offers.demoDay)
        row(GuestWords.appSettings, GuestLayout.settingsSymbol, .highlight, id: GuestLayout.appSettingsID,
          action: offers.appSettings)
      }
      // The last row ends where the card's padding does.
      .padding(.bottom, -Tokens.Space.s)
    }
  }

  private func row(
    _ title: LocalizedStringResource, _ symbol: String, _ tone: Tone, id: String, action: @escaping @MainActor () -> Void
  ) -> some View {
    Button { action() } label: {
      HStack(spacing: Tokens.Space.m) {
        SymbolTile(symbol, ink: Palette.sheen, fill: tone.fill)
        Text(title)
          .font(Tokens.Typography.body.weight(.medium))
          .foregroundStyle(Palette.textPrimary)
          .multilineTextAlignment(.leading)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
        Chevron().foregroundStyle(Palette.textQuaternary)
      }
      .padding(.vertical, Tokens.Space.xs)
      .frame(minHeight: SignInLayout.control)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    // The hairline reaches the card's edges, as a footer link's.
    .overlay(alignment: .top) {
      Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.thin).padding(.horizontal, -Tokens.Space.l)
    }
    .accessibilityIdentifier(id)
  }
}

/// Settings' account page while nobody is signed in: what the sign-in opens, and "Sign in".
struct GuestAccountCard: View {
  let signIn: GuestSignIn

  var body: some View {
    VStack(spacing: Tokens.Space.l) {
      AccountAvatar(email: nil, side: GuestLayout.pageAvatar)
      VStack(spacing: Tokens.Space.xs) {
        Text(GuestWords.title)
          .font(Tokens.Typography.title)
          .foregroundStyle(Palette.textPrimary)
        Text(GuestWords.accountLine)
          .font(Tokens.Typography.callout)
          .foregroundStyle(Palette.textTertiary)
      }
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
      GuestSignInButton(signIn: signIn)
        .frame(maxWidth: GuestLayout.pageButton)
        .accessibilityIdentifier(GuestLayout.accountSignInID)
    }
    .padding(Tokens.Space.xl)
    .frame(maxWidth: .infinity)
    .tickrCard(radius: Tokens.Notifications.cardRadius)
  }
}

/// "Sign in" across its place, in the look of the sign-in card's own commands.
struct GuestSignInButton: View {
  let signIn: GuestSignIn

  var body: some View {
    Button { signIn() } label: {
      Label { Text(GuestWords.signIn) } icon: { Image(systemName: SignInCard.signInSymbol) }
        .frame(maxWidth: .infinity, minHeight: SignInLayout.control)
    }
    .buttonStyle(.command(.primary))
  }
}

#if os(macOS)
extension AppModel {
  /// Whether nobody is signed in at the bot's own address, whatever the demo day shows.
  var guest: Bool { !signedIn && address == BotAddress.url }

  /// The Mac's "Demo day" switch: kept for the next launch, and shown now.
  func switchDemoDay(_ on: Bool, _ defaults: UserDefaults = .standard) {
    defaults.set(on, forKey: Defaults.demoDay)
    setDemoDay(on)
  }
}

/// Gives a window or the menu-bar panel its way to the sign-in (`GuestSignIn`): the demo day goes
/// off and the main window, which then shows the sign-in, comes forward.
struct GuestOnMac: ViewModifier {
  @Environment(\.openWindow) private var openWindow
  let model: AppModel
  /// Closes where "Sign in" was pressed; the main window stays.
  var leave: @MainActor () -> Void = {}

  func body(content: Content) -> some View {
    content.environment(\.guestSignIn, model.guest ? GuestSignIn { signIn() } : nil)
  }

  private func signIn() {
    leave()
    model.switchDemoDay(false)
    openWindow(id: WindowID.main)
    NSApplication.shared.activate()
  }
}

/// The menu-bar panel while nobody is signed in and the demo day is off: "Sign in", the demo day,
/// and the panel's Settings and Quit.
struct GuestPanel: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openWindow) private var openWindow
  let signIn: GuestSignIn

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      HStack(spacing: Tokens.Space.m) {
        AccountAvatar(email: nil, side: GuestLayout.panelAvatar)
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          Text(GuestWords.title)
            .font(Tokens.Typography.heading)
            .foregroundStyle(Palette.textPrimary)
          Text(GuestWords.panelLine)
            .font(Tokens.Typography.callout)
            .foregroundStyle(Palette.textTertiary)
        }
        .fixedSize(horizontal: false, vertical: true)
      }
      GuestSignInButton(signIn: signIn)
        .accessibilityIdentifier(GuestLayout.panelSignInID)
      Rectangle()
        .fill(Palette.separator)
        .frame(height: Tokens.Stroke.thin)
      HStack(spacing: Tokens.Space.s) {
        HeaderLink(GuestWords.demoDay) {
          MenuBarPanel.close()
          model.switchDemoDay(true)
          openWindow(id: WindowID.main)
          NSApplication.shared.activate()
        }
        .accessibilityIdentifier(GuestLayout.demoDayID)
        Spacer(minLength: Tokens.Space.s)
        MenuIcons()
      }
    }
  }
}
#endif

#Preview {
  GuestBanner().environment(\.guestSignIn, GuestSignIn {})
}

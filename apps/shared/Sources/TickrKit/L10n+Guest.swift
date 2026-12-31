import Foundation

/// What the apps say while nobody is signed in (mockup row ideas-signedout), the same on the
/// iPhone, the iPad and the Mac: in English with their Spanish translation in
/// Resources/Localizable.xcstrings.
public enum GuestWords {
  /// The title over every way back to the sign-in.
  public static var title: LocalizedStringResource {
    LocalizedStringResource("kit.guest.title", defaultValue: "You're not signed in", bundle: L10n.bundle)
  }
  /// Under it in the demo day: what these screens are.
  public static var demoLine: LocalizedStringResource {
    LocalizedStringResource("kit.guest.demoLine",
      defaultValue: "This is the demo day. Nothing here is sent anywhere.", bundle: L10n.bundle)
  }
  /// Under it on Settings' account page: what the sign-in opens.
  public static var accountLine: LocalizedStringResource {
    LocalizedStringResource("kit.guest.accountLine",
      defaultValue: "Sign in to see your bot, its rules, your broker and devices.", bundle: L10n.bundle)
  }
  /// Under it in the Mac's menu-bar panel.
  public static var panelLine: LocalizedStringResource {
    LocalizedStringResource("kit.guest.panelLine",
      defaultValue: "Sign in to see the day and your positions.", bundle: L10n.bundle)
  }
  /// The button to the sign-in screen, and the way back to it.
  public static var signIn: LocalizedStringResource {
    LocalizedStringResource("kit.guest.signIn", defaultValue: "Sign in", bundle: L10n.bundle)
  }
  /// In place of the account's email in Settings.
  public static var notSignedIn: LocalizedStringResource {
    LocalizedStringResource("kit.guest.notSignedIn", defaultValue: "Not signed in", bundle: L10n.bundle)
  }
  /// The card under the sign-in's.
  public static var card: LocalizedStringResource {
    LocalizedStringResource("kit.guest.card", defaultValue: "Without an account", bundle: L10n.bundle)
  }
  public static var demoDay: LocalizedStringResource {
    LocalizedStringResource("kit.guest.demoDay", defaultValue: "Demo day", bundle: L10n.bundle)
  }
  public static var appSettings: LocalizedStringResource {
    LocalizedStringResource("kit.guest.appSettings", defaultValue: "App settings", bundle: L10n.bundle)
  }
}

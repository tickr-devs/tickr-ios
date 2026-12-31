import Foundation

/// The sign-in screens and the Connection card (mockup v174, boards MacSignIn, IOSSignIn,
/// IPadSignIn, MacSystem and IOSSystem): every text in English, Spanish in Localizable.xcstrings.
extension L10n {
  enum SignIn {
    /// The sign-in screen's title.
    static var title: LocalizedStringResource {
      LocalizedStringResource("signIn.title", defaultValue: "Sign in to tickr.bot", bundle: L10n.bundle)
    }
    /// Under the title: there is no sign-up.
    static var line: LocalizedStringResource {
      LocalizedStringResource("signIn.line",
        defaultValue: "One passkey for tickr.bot, your bot and the apps.",
        bundle: L10n.bundle)
    }
    /// The card's header.
    static var card: LocalizedStringResource {
      LocalizedStringResource("signIn.card", defaultValue: "Sign in", bundle: L10n.bundle)
    }
    /// The primary way in.
    static var passkey: LocalizedStringResource {
      LocalizedStringResource("signIn.passkey", defaultValue: "Sign in with passkey", bundle: L10n.bundle)
    }
    /// The divider between the passkey and email and password.
    static var or: LocalizedStringResource {
      LocalizedStringResource("signIn.or", defaultValue: "or", bundle: L10n.bundle)
    }
    /// The email field.
    static var email: LocalizedStringResource {
      LocalizedStringResource("signIn.email", defaultValue: "Email", bundle: L10n.bundle)
    }
    /// The password field.
    static var password: LocalizedStringResource {
      LocalizedStringResource("signIn.password", defaultValue: "Password", bundle: L10n.bundle)
    }
    /// The eye button, password hidden.
    static var showPassword: LocalizedStringResource {
      LocalizedStringResource("signIn.showPassword", defaultValue: "Show password", bundle: L10n.bundle)
    }
    /// The eye button, password shown.
    static var hidePassword: LocalizedStringResource {
      LocalizedStringResource("signIn.hidePassword", defaultValue: "Hide password", bundle: L10n.bundle)
    }
    /// Sends email and password.
    static var signIn: LocalizedStringResource {
      LocalizedStringResource("signIn.signIn", defaultValue: "Sign in", bundle: L10n.bundle)
    }
    /// VoiceOver, while a step is sent.
    static var signing: LocalizedStringResource {
      LocalizedStringResource("signIn.signing", defaultValue: "Signing in…", bundle: L10n.bundle)
    }
    /// Footer row: the reset by email.
    static var forgot: LocalizedStringResource {
      LocalizedStringResource("signIn.forgot", defaultValue: "Forgot password?", bundle: L10n.bundle)
    }
    /// The code cells, for VoiceOver.
    static var codeField: LocalizedStringResource {
      LocalizedStringResource("signIn.codeField", defaultValue: "Code", bundle: L10n.bundle)
    }
    /// The second step's title.
    static var twoTitle: LocalizedStringResource {
      LocalizedStringResource("signIn.twoTitle", defaultValue: "Authenticator code", bundle: L10n.bundle)
    }
    /// The second step's line.
    static func twoPrompt(_ email: String) -> LocalizedStringResource {
      LocalizedStringResource("signIn.twoPrompt",
        defaultValue: "Enter the 6-digit code from your authenticator app for \(email).",
        bundle: L10n.bundle)
    }
    /// The second step's card.
    static var twoCard: LocalizedStringResource {
      LocalizedStringResource("signIn.twoCard", defaultValue: "Authenticator app", bundle: L10n.bundle)
    }
    /// Sends the second step's code.
    static var verify: LocalizedStringResource {
      LocalizedStringResource("signIn.verify", defaultValue: "Verify", bundle: L10n.bundle)
    }
    /// Footer row: the passkey as the second step.
    static var usePasskey: LocalizedStringResource {
      LocalizedStringResource("signIn.usePasskey", defaultValue: "Use passkey instead", bundle: L10n.bundle)
    }
    /// The back capsule's title on a step under the sign-in.
    static var backSignIn: LocalizedStringResource {
      LocalizedStringResource("signIn.backSignIn", defaultValue: "Sign in", bundle: L10n.bundle)
    }
    /// The status pill: this device has a network path.
    static var online: LocalizedStringResource {
      LocalizedStringResource("signIn.online", defaultValue: "ONLINE", bundle: L10n.bundle)
    }
    /// The status pill: this device has no network path.
    static var offline: LocalizedStringResource {
      LocalizedStringResource("signIn.offline", defaultValue: "OFFLINE", bundle: L10n.bundle)
    }
    /// The status pill: the bot's host and the state.
    static func status(_ host: String, _ state: String) -> LocalizedStringResource {
      LocalizedStringResource("signIn.status", defaultValue: "\(host) · \(state)", bundle: L10n.bundle)
    }
    /// "Can't sign in?": the ways back the service lists, on tickr.bot.
    static var cantSignIn: LocalizedStringResource {
      LocalizedStringResource("signIn.cantSignIn", defaultValue: "Can't sign in?", bundle: L10n.bundle)
    }
    /// The code step: recover the account on tickr.bot.
    static var noAuthenticator: LocalizedStringResource {
      LocalizedStringResource("signIn.noAuthenticator",
        defaultValue: "No access to the authenticator?",
        bundle: L10n.bundle)
    }
    /// The setup step's card.
    static var backupCard: LocalizedStringResource {
      LocalizedStringResource("signIn.backupCard", defaultValue: "Backup sign-in", bundle: L10n.bundle)
    }
    /// The setup step's title: the passkey works, the backup sign-in is missing.
    static var finishTitle: LocalizedStringResource {
      LocalizedStringResource("signIn.finishTitle", defaultValue: "Finish setting up", bundle: L10n.bundle)
    }
    /// The setup step's line.
    static var finishLine: LocalizedStringResource {
      LocalizedStringResource("signIn.finishLine",
        defaultValue: "Your passkey works. Add a backup password and an authenticator app on tickr.bot, then come back.",
        bundle: L10n.bundle)
    }
    /// The setup step's notice.
    static var finishSteps: LocalizedStringResource {
      LocalizedStringResource("signIn.finishSteps",
        defaultValue: "Two steps left: password and authenticator app",
        bundle: L10n.bundle)
    }
    /// Under the setup step's notice.
    static var finishWhy: LocalizedStringResource {
      LocalizedStringResource("signIn.finishWhy",
        defaultValue: "Without them, losing your passkey would lock you out.",
        bundle: L10n.bundle)
    }
    /// The setup step's command: the site's setup in a sheet.
    static var openSite: LocalizedStringResource {
      LocalizedStringResource("signIn.openSite", defaultValue: "Open tickr.bot", bundle: L10n.bundle)
    }
    /// The setup step: back to the sign-in.
    static var otherAccount: LocalizedStringResource {
      LocalizedStringResource("signIn.otherAccount", defaultValue: "Use another account", bundle: L10n.bundle)
    }
    /// Closes a tickr.bot page's sheet.
    static var done: LocalizedStringResource {
      LocalizedStringResource("signIn.done", defaultValue: "Done", bundle: L10n.bundle)
    }
    /// The card when the service lists no way in this build knows.
    static var noWays: LocalizedStringResource {
      LocalizedStringResource("signIn.noWays",
        defaultValue: "This version of the app has no way to sign in that tickr.bot offers now. Update the app.",
        bundle: L10n.bundle)
    }
  }
}

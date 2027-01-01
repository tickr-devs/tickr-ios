import Foundation

/// The sheet of a recovery of the account started by email (boards PSUiPhoneRecoveryCancel,
/// PSUMacRecoveryCancel): every text in English, Spanish in Localizable.xcstrings.
extension L10n {
  enum Recovery {
    /// The sheet's title.
    static var title: LocalizedStringResource {
      LocalizedStringResource("recovery.title", defaultValue: "Account recovery", bundle: L10n.bundle)
    }
    /// Closes the sheet.
    static var close: LocalizedStringResource {
      LocalizedStringResource("recovery.close", defaultValue: "Close", bundle: L10n.bundle)
    }
    /// The heading while a recovery is pending.
    static var started: LocalizedStringResource {
      LocalizedStringResource("recovery.started", defaultValue: "Recovery started", bundle: L10n.bundle)
    }
    /// What a recovery does if nobody cancels it.
    static var whatItDoes: LocalizedStringResource {
      LocalizedStringResource("recovery.whatItDoes",
        defaultValue: "If it goes through, a new passkey, password and authenticator replace yours. Every device is signed out.",
        bundle: L10n.bundle)
    }
    /// Row: when the recovery opens.
    static var opens: LocalizedStringResource {
      LocalizedStringResource("recovery.opens", defaultValue: "Opens", bundle: L10n.bundle)
    }
    /// Row: where it was started from.
    static var startedFrom: LocalizedStringResource {
      LocalizedStringResource("recovery.startedFrom", defaultValue: "Started from", bundle: L10n.bundle)
    }
    /// The browser and the system it was started from: "Safari on macOS".
    static func browserOn(_ browser: String, _ system: String) -> LocalizedStringResource {
      LocalizedStringResource("recovery.browserOn", defaultValue: "\(browser) on \(system)", bundle: L10n.bundle)
    }
    /// Neither the browser nor the system is known.
    static var unknownOrigin: LocalizedStringResource {
      LocalizedStringResource("recovery.unknownOrigin", defaultValue: "Unknown browser", bundle: L10n.bundle)
    }
    /// The command.
    static var cancel: LocalizedStringResource {
      LocalizedStringResource("recovery.cancel", defaultValue: "Cancel recovery", bundle: L10n.bundle)
    }
    /// VoiceOver, while the cancel is sent.
    static var cancelling: LocalizedStringResource {
      LocalizedStringResource("recovery.cancelling", defaultValue: "Cancelling", bundle: L10n.bundle)
    }
    /// Under the command: the check that confirms it ("Face ID").
    static func confirmedBy(_ check: String) -> LocalizedStringResource {
      LocalizedStringResource("recovery.confirmedBy", defaultValue: "\(check) confirms it.", bundle: L10n.bundle)
    }
    /// Under the command, after the check.
    static var notYou: LocalizedStringResource {
      LocalizedStringResource("recovery.notYou",
        defaultValue: "Not you who started it? Change your email password too.",
        bundle: L10n.bundle)
    }
    /// After the cancel.
    static var cancelledTitle: LocalizedStringResource {
      LocalizedStringResource("recovery.cancelledTitle", defaultValue: "Recovery cancelled", bundle: L10n.bundle)
    }
    static var cancelledDetail: LocalizedStringResource {
      LocalizedStringResource("recovery.cancelledDetail",
        defaultValue: "Your passkey, password and authenticator stay as they are.",
        bundle: L10n.bundle)
    }
    /// No recovery is pending any more.
    static var overTitle: LocalizedStringResource {
      LocalizedStringResource("recovery.overTitle", defaultValue: "No recovery is pending", bundle: L10n.bundle)
    }
    static var overDetail: LocalizedStringResource {
      LocalizedStringResource("recovery.overDetail",
        defaultValue: "It was cancelled or replaced, or it has opened.",
        bundle: L10n.bundle)
    }
    /// The service refused, yet the bot still says pending.
    static var tryAgain: LocalizedStringResource {
      LocalizedStringResource("recovery.tryAgain", defaultValue: "That didn't go through. Try again.", bundle: L10n.bundle)
    }
    /// The bot no longer takes this device's key.
    static var signInAgain: LocalizedStringResource {
      LocalizedStringResource("recovery.signInAgain",
        defaultValue: "Sign in again on this device to cancel from it, or cancel from another device.",
        bundle: L10n.bundle)
    }
    /// The device has no Face ID or Touch ID.
    static var noCheck: LocalizedStringResource {
      LocalizedStringResource("recovery.noCheck",
        defaultValue: "Set up Face ID or Touch ID on this device to cancel from it, or cancel from another device.",
        bundle: L10n.bundle)
    }
    /// A failed cancel's title; the cause is the detail.
    static var failedTitle: LocalizedStringResource {
      LocalizedStringResource("recovery.failedTitle", defaultValue: "The recovery is not cancelled", bundle: L10n.bundle)
    }
    /// Why Face ID or Touch ID is asked.
    static var reason: LocalizedStringResource {
      LocalizedStringResource("recovery.reason", defaultValue: "Cancel the recovery of your account", bundle: L10n.bundle)
    }
  }
}

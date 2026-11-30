import Foundation

/// App updates (mockup v233, boards MacUpdates, IOSUpdates, IPadUpdates): every text in English,
/// Spanish in Localizable.xcstrings.
extension L10n {
  enum Updates {
    /// The Overview card's title and the Mac sheet's; argument: the version ("1.3").
    static func available(_ version: String) -> LocalizedStringResource {
      LocalizedStringResource("updates.available", defaultValue: "Version \(version) is available", bundle: L10n.bundle)
    }
    /// The card's footer and the hard block's main button.
    static var update: LocalizedStringResource {
      LocalizedStringResource("updates.update", defaultValue: "Update", bundle: L10n.bundle)
    }
    /// VoiceOver's name of the card's close button.
    static var dismiss: LocalizedStringResource {
      LocalizedStringResource("updates.dismiss", defaultValue: "Hide until the next version", bundle: L10n.bundle)
    }
    /// Settings' version row when a newer version is available.
    static var updateAvailable: LocalizedStringResource {
      LocalizedStringResource("updates.updateAvailable", defaultValue: "Update available", bundle: L10n.bundle)
    }
    /// The Mac Settings' row of this build's version.
    static var version: LocalizedStringResource {
      LocalizedStringResource("updates.version", defaultValue: "Version", bundle: L10n.bundle)
    }
    /// The Mac's app menu item.
    static var checkForUpdates: LocalizedStringResource {
      LocalizedStringResource("updates.checkForUpdates", defaultValue: "Check for Updates…", bundle: L10n.bundle)
    }
    /// The sheet while it checks.
    static var checking: LocalizedStringResource {
      LocalizedStringResource("updates.checking", defaultValue: "Checking for updates…", bundle: L10n.bundle)
    }
    /// The sheet when this is the newest version.
    static var upToDate: LocalizedStringResource {
      LocalizedStringResource("updates.upToDate", defaultValue: "You’re up to date", bundle: L10n.bundle)
    }
    /// The sheet for a TestFlight build.
    static var testFlight: LocalizedStringResource {
      LocalizedStringResource("updates.testFlight",
        defaultValue: "Updates for this version come through TestFlight", bundle: L10n.bundle)
    }
    /// The sheet for a build installed directly, not from the App Store or TestFlight.
    static var direct: LocalizedStringResource {
      LocalizedStringResource("updates.direct", defaultValue: "This build was installed directly", bundle: L10n.bundle)
    }
    static var directLine: LocalizedStringResource {
      LocalizedStringResource("updates.directLine", defaultValue: "Updates come with the next install.", bundle: L10n.bundle)
    }
    /// The sheet when nothing could be read.
    static var failed: LocalizedStringResource {
      LocalizedStringResource("updates.failed", defaultValue: "Couldn’t check for updates", bundle: L10n.bundle)
    }
    /// The sheet's buttons.
    static var openAppStore: LocalizedStringResource {
      LocalizedStringResource("updates.openAppStore", defaultValue: "Open App Store", bundle: L10n.bundle)
    }
    static var openTestFlight: LocalizedStringResource {
      LocalizedStringResource("updates.openTestFlight", defaultValue: "Open TestFlight", bundle: L10n.bundle)
    }
    static var later: LocalizedStringResource {
      LocalizedStringResource("updates.later", defaultValue: "Later", bundle: L10n.bundle)
    }
    static var done: LocalizedStringResource {
      LocalizedStringResource("updates.done", defaultValue: "OK", bundle: L10n.bundle)
    }
    static var tryAgain: LocalizedStringResource {
      LocalizedStringResource("updates.tryAgain", defaultValue: "Try again", bundle: L10n.bundle)
    }
    /// The hard block (the bot no longer serves this build).
    static var required: LocalizedStringResource {
      LocalizedStringResource("updates.required", defaultValue: "Update required", bundle: L10n.bundle)
    }
    static var requiredLine: LocalizedStringResource {
      LocalizedStringResource("updates.requiredLine",
        defaultValue: "This version no longer works with the bot. Update to keep trading.", bundle: L10n.bundle)
    }
    static var checkAgain: LocalizedStringResource {
      LocalizedStringResource("updates.checkAgain", defaultValue: "Check again", bundle: L10n.bundle)
    }
  }
}

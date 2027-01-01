import Foundation

/// The words of the devices signed in to the account (boards PDevices, IOSDevices), in English with
/// their Spanish translation in Resources/Localizable.xcstrings. Every app shows the same words.
public enum DeviceText {
  public static var title: LocalizedStringResource {
    LocalizedStringResource("kit.devices.title", defaultValue: "Devices", bundle: L10n.bundle)
  }
  public static var thisDevice: LocalizedStringResource {
    LocalizedStringResource("kit.devices.thisDevice", defaultValue: "This device", bundle: L10n.bundle)
  }
  public static var others: LocalizedStringResource {
    LocalizedStringResource("kit.devices.others", defaultValue: "Other devices", bundle: L10n.bundle)
  }
  public static var iPhone: LocalizedStringResource {
    LocalizedStringResource("kit.devices.iPhone", defaultValue: "iPhone", bundle: L10n.bundle)
  }
  public static var iPad: LocalizedStringResource {
    LocalizedStringResource("kit.devices.iPad", defaultValue: "iPad", bundle: L10n.bundle)
  }
  public static var mac: LocalizedStringResource {
    LocalizedStringResource("kit.devices.mac", defaultValue: "Mac", bundle: L10n.bundle)
  }
  /// A web sign-in whose browser is not known.
  public static var browser: LocalizedStringResource {
    LocalizedStringResource("kit.devices.browser", defaultValue: "Browser", bundle: L10n.bundle)
  }
  /// A sign-in that did not say what it is.
  public static var device: LocalizedStringResource {
    LocalizedStringResource("kit.devices.device", defaultValue: "Device", bundle: L10n.bundle)
  }
  public static var app: LocalizedStringResource {
    LocalizedStringResource("kit.devices.app", defaultValue: "App", bundle: L10n.bundle)
  }
  public static var system: LocalizedStringResource {
    LocalizedStringResource("kit.devices.system", defaultValue: "System", bundle: L10n.bundle)
  }
  public static var signedIn: LocalizedStringResource {
    LocalizedStringResource("kit.devices.signedIn", defaultValue: "Signed in", bundle: L10n.bundle)
  }
  public static var lastActive: LocalizedStringResource {
    LocalizedStringResource("kit.devices.lastActive", defaultValue: "Last active", bundle: L10n.bundle)
  }
  /// Under a sign-in that did not say its app or its system.
  public static var noDetails: LocalizedStringResource {
    LocalizedStringResource("kit.devices.noDetails", defaultValue: "No details", bundle: L10n.bundle)
  }
  /// Signs out the device whose row is open.
  public static var signOut: LocalizedStringResource {
    LocalizedStringResource("kit.devices.signOut", defaultValue: "Sign out", bundle: L10n.bundle)
  }
  public static var signedOut: LocalizedStringResource {
    LocalizedStringResource("kit.devices.signedOut", defaultValue: "Signed out", bundle: L10n.bundle)
  }
  public static var signOutLine: LocalizedStringResource {
    LocalizedStringResource("kit.devices.signOutLine",
      defaultValue: "It must sign in again. Alerts to it stop at once.", bundle: L10n.bundle)
  }
  public static var signOutOthers: LocalizedStringResource {
    LocalizedStringResource("kit.devices.signOutOthers",
      defaultValue: "Sign out all other devices", bundle: L10n.bundle)
  }
  public static var signOutOthersLine: LocalizedStringResource {
    LocalizedStringResource("kit.devices.signOutOthersLine",
      defaultValue: "They must sign in again. This device stays.", bundle: L10n.bundle)
  }
  public static var signingOut: LocalizedStringResource {
    LocalizedStringResource("kit.devices.signingOut", defaultValue: "Signing out…", bundle: L10n.bundle)
  }
  /// The bot refused the sign-out or did not answer it.
  public static var signOutFailed: LocalizedStringResource {
    LocalizedStringResource("kit.devices.signOutFailed",
      defaultValue: "The sign-out wasn't confirmed. Look at the list, then try again.", bundle: L10n.bundle)
  }
  public static var readFailed: LocalizedStringResource {
    LocalizedStringResource("kit.devices.readFailed",
      defaultValue: "Couldn't read your devices", bundle: L10n.bundle)
  }
  /// The bot has no such list: an older one, or one with the list off.
  public static var notServed: LocalizedStringResource {
    LocalizedStringResource("kit.devices.notServed", defaultValue: "The bot has no device list.", bundle: L10n.bundle)
  }
  /// When a device was last active; argument: how long ago ("4 min ago") or its day and time.
  public static func active(_ when: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.devices.active", defaultValue: "Active \(when)", bundle: L10n.bundle)
  }
  /// Shows where each device signed in from, after Face ID or Touch ID.
  public static var showPlaces: LocalizedStringResource {
    LocalizedStringResource("kit.devices.showPlaces", defaultValue: "Show city and IP", bundle: L10n.bundle)
  }
  public static var placesLine: LocalizedStringResource {
    LocalizedStringResource("kit.devices.placesLine",
      defaultValue: "Shown on this page only, never saved.", bundle: L10n.bundle)
  }
  /// What the check is asked for, as the system's question ends: "Tickr.bot" is trying to …
  public static var placesReason: LocalizedStringResource {
    LocalizedStringResource("kit.devices.placesReason",
      defaultValue: "show the city and IP of your devices", bundle: L10n.bundle)
  }
  /// This device's key for the check no longer holds.
  public static var placesSignIn: LocalizedStringResource {
    LocalizedStringResource("kit.devices.placesSignIn",
      defaultValue: "Sign in again on this device to see them.", bundle: L10n.bundle)
  }
  public static var signedInFrom: LocalizedStringResource {
    LocalizedStringResource("kit.devices.signedInFrom", defaultValue: "Signed in from", bundle: L10n.bundle)
  }
  public static var lastFrom: LocalizedStringResource {
    LocalizedStringResource("kit.devices.lastFrom", defaultValue: "Last used from", bundle: L10n.bundle)
  }
  /// In a device's line, after its activity.
  public static var placeUnknown: LocalizedStringResource {
    LocalizedStringResource("kit.devices.placeUnknown", defaultValue: "location unknown", bundle: L10n.bundle)
  }
  /// Beside "Signed in from" where the bot keeps no address.
  public static var placeNotKnown: LocalizedStringResource {
    LocalizedStringResource("kit.devices.placeNotKnown", defaultValue: "Not known", bundle: L10n.bundle)
  }
  /// Under the lists, before the credit of the place file.
  public static var placesNote: LocalizedStringResource {
    LocalizedStringResource("kit.devices.placesNote",
      defaultValue: "Approximate network location. A VPN can place it far away.", bundle: L10n.bundle)
  }
}

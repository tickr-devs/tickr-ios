import Foundation

/// The live-trading readiness card's words (boards MacGateAlerts and IOSGateAlerts), in English
/// with their Spanish translation in Resources/Localizable.xcstrings. Both apps show the same words.
public enum ReadinessText {
  static var bundle: LocalizedStringResource.BundleDescription { L10n.bundle }

  public static var title: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.title", defaultValue: "Ready for live trading", bundle: bundle)
  }
  /// The card's figure: how many checks passed of all the bot lists ("1 of 6").
  public static func count(_ passed: Int, _ total: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.readiness.count", defaultValue: "\(passed) of \(total)", bundle: bundle)
  }
  /// Opens every check; argument: how many there are.
  public static func showAll(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.readiness.showAll", defaultValue: "Show all \(count)", bundle: bundle)
  }
  /// Before the title of the first check that has not passed.
  public static var next: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.next", defaultValue: "Next", bundle: bundle)
  }
  public static var readFailed: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.readFailed", defaultValue: "Couldn't read the live trading checks",
      bundle: bundle)
  }
  public static var tradingMode: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.tradingMode", defaultValue: "Trading mode", bundle: bundle)
  }

  // MARK: checks

  public static var cleanDays: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.cleanDays", defaultValue: "Clean paper days", bundle: bundle)
  }
  public static var preflight: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.preflight", defaultValue: "Morning check", bundle: bundle)
  }
  public static var watchdog: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.watchdog", defaultValue: "Safety watchdog", bundle: bundle)
  }
  public static var keys: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.keys", defaultValue: "Live trading keys", bundle: bundle)
  }
  public static var dataProbe: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.dataProbe", defaultValue: "Live prices checked", bundle: bundle)
  }
  public static var tradingEnabled: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.tradingEnabled", defaultValue: "Trading switched on in config",
      bundle: bundle)
  }
  public static var authorization: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.authorization", defaultValue: "Approval matches config", bundle: bundle)
  }
  /// A check newer than the app.
  public static var otherCheck: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.otherCheck", defaultValue: "Another check (update the app to see it)",
      bundle: bundle)
  }

  // MARK: values

  public static var passed: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.passed", defaultValue: "passed", bundle: bundle)
  }
  public static var failed: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.failed", defaultValue: "failed", bundle: bundle)
  }
  public static var on: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.on", defaultValue: "on", bundle: bundle)
  }
  public static var off: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.off", defaultValue: "off", bundle: bundle)
  }
  public static var keysSet: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.keysSet", defaultValue: "set", bundle: bundle)
  }
  public static var missing: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.missing", defaultValue: "missing", bundle: bundle)
  }
  public static var yes: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.yes", defaultValue: "yes", bundle: bundle)
  }
  public static var no: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.no", defaultValue: "no", bundle: bundle)
  }
  public static var signed: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.signed", defaultValue: "signed", bundle: bundle)
  }
  public static var notSigned: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.notSigned", defaultValue: "not signed", bundle: bundle)
  }
  public static var notValid: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.notValid", defaultValue: "not valid", bundle: bundle)
  }
  public static var notYet: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.notYet", defaultValue: "not yet", bundle: bundle)
  }
  /// The bot could prove the check neither way.
  public static var notKnown: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.notKnown", defaultValue: "not known", bundle: bundle)
  }
  /// Last seen on an earlier day, so it says nothing about today; argument: the day ("Nov 13").
  public static func last(_ day: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.readiness.last", defaultValue: "last \(day)", bundle: bundle)
  }

  // MARK: approval

  public static var approval: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.approval", defaultValue: "Your approval", bundle: bundle)
  }
  public static var approvalInfo: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.approvalInfo",
      defaultValue: "Live trading needs your approval of this exact configuration. The code names it.", bundle: bundle)
  }
  public static var approvalSigned: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.approvalSigned", defaultValue: "Signed", bundle: bundle)
  }
  public static var approvalNotSigned: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.approvalNotSigned", defaultValue: "Not signed", bundle: bundle)
  }
  public static var approvalNotValid: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.approvalNotValid", defaultValue: "Not valid", bundle: bundle)
  }
  public static var copyCode: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.copyCode", defaultValue: "Copy code to sign", bundle: bundle)
  }
  public static var codeCopied: LocalizedStringResource {
    LocalizedStringResource("kit.readiness.codeCopied", defaultValue: "Code copied", bundle: bundle)
  }
}

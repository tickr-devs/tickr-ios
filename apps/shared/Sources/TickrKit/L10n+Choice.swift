import Foundation

/// Texts of the apps' choice sheet (`ChoiceSheet`): the search over a long list and the line when
/// nothing matches.
public enum ChoiceWords {
  static var bundle: LocalizedStringResource.BundleDescription { L10n.bundle }

  /// The search field's prompt over a long list of choices.
  public static var search: LocalizedStringResource {
    LocalizedStringResource("kit.choice.search", defaultValue: "Search", bundle: bundle)
  }
  /// The list when the search matches no choice.
  public static var noMatch: LocalizedStringResource {
    LocalizedStringResource("kit.choice.noMatch", defaultValue: "Nothing matches", bundle: bundle)
  }
}

/// Texts of the Lab's version choices (`LabChoices`): the groups by role and each role's label.
public enum LabChoiceWords {
  static var bundle: LocalizedStringResource.BundleDescription { L10n.bundle }

  /// The group of the version the bot trades with.
  public static var tradingNow: LocalizedStringResource {
    LocalizedStringResource("kit.labChoice.tradingNow", defaultValue: "Trading now", bundle: bundle)
  }
  /// The group of the versions that run beside it and never send an order.
  public static var observers: LocalizedStringResource {
    LocalizedStringResource("kit.labChoice.observers", defaultValue: "Observers · watch, never trade", bundle: bundle)
  }
  /// The group of the versions that only run in a replay.
  public static var candidates: LocalizedStringResource {
    LocalizedStringResource("kit.labChoice.candidates", defaultValue: "Candidates · replay only", bundle: bundle)
  }
  /// The role labels on a version's row.
  public static var active: LocalizedStringResource {
    LocalizedStringResource("kit.labChoice.active", defaultValue: "Active", bundle: bundle)
  }
  public static var observer: LocalizedStringResource {
    LocalizedStringResource("kit.labChoice.observer", defaultValue: "Observer", bundle: bundle)
  }
  public static var candidate: LocalizedStringResource {
    LocalizedStringResource("kit.labChoice.candidate", defaultValue: "Candidate", bundle: bundle)
  }
  /// A version under its strategy's name: "v3.2" (`StrategyName.version`).
  public static func version(_ version: String) -> String {
    String(localized: LocalizedStringResource("kit.labChoice.version", defaultValue: "v\(version)", bundle: bundle))
  }
}

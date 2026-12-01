import SwiftUI
import TickrKit

/// The Lab's strategy versions as `ChoiceSheet` groups (p-nomenus): Trading now, Observers,
/// Candidates, in the bot's order inside each; a row is the strategy's name over its version, with
/// its result today where known and its role's label (active green, observer blue, candidate
/// violet). Both apps' version choices use it.
public enum LabChoices {
  /// `versions` grouped by role; `none` (the comparison's "No comparison") first, without a group
  /// title; `result` gives a version's result today where it is known.
  public static func groups(
    _ versions: [LabVersionV1], none: ChoiceOption<String?>? = nil, result: (LabVersionV1) -> Decimal? = { _ in nil }
  ) -> [ChoiceGroup<String?>] {
    var groups: [ChoiceGroup<String?>] = []
    if let none { groups.append(ChoiceGroup(nil, options: [none])) }
    for role in LabVersionRole.allCases {
      let options = versions.filter { $0.role == role }.map { version in
        ChoiceOption<String?>(id: version.folder, name: version.strategy ?? version.folder,
          detail: version.version, result: result(version), role: (title: title(role), tone: tone(role)))
      }
      if !options.isEmpty { groups.append(ChoiceGroup(heading(role), options: options)) }
    }
    return groups
  }

  static func heading(_ role: LabVersionRole) -> LocalizedStringResource {
    switch role {
    case .active: LabChoiceWords.tradingNow
    case .observer: LabChoiceWords.observers
    case .candidate: LabChoiceWords.candidates
    }
  }

  static func title(_ role: LabVersionRole) -> LocalizedStringResource {
    switch role {
    case .active: LabChoiceWords.active
    case .observer: LabChoiceWords.observer
    case .candidate: LabChoiceWords.candidate
    }
  }

  static func tone(_ role: LabVersionRole) -> Tone {
    switch role {
    case .active: .profit
    case .observer: .info
    case .candidate: .highlight
    }
  }
}

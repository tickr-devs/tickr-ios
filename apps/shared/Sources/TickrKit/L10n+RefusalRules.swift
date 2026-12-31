import Foundation

// The words of a refused entry's rule: whose it is, its value and its count (`RefusalRule`,
// `RefusalCount`), shared by both apps, with their Spanish in Resources/Localizable.xcstrings.

extension L10n {
  static var refusedRuleYours: LocalizedStringResource {
    LocalizedStringResource("kit.refusedRule.yours", defaultValue: "Your limit", bundle: bundle)
  }
  static var refusedRuleBot: LocalizedStringResource {
    LocalizedStringResource("kit.refusedRule.bot", defaultValue: "Bot rule", bundle: bundle)
  }
  static func refusedRulePercent(_ value: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.refusedRule.percent", defaultValue: "\(value)%", bundle: bundle)
  }
  static func refusedRuleSeconds(_ value: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.refusedRule.seconds", defaultValue: "\(value)\u{00A0}s", bundle: bundle)
  }

  static func refusedRuleRepeats(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.refusedRule.repeats", defaultValue: "×\(count)", bundle: bundle)
  }

  /// "Limit 2%, up to 3.1% today"; a cap says "Cap", and a recorded day leaves "today" out.
  static func refusedRuleSpan(_ span: RuleSpan, limit: String, worst: String, today: Bool) -> LocalizedStringResource {
    switch (span.limit == .cap, today) {
    case (true, true):
      LocalizedStringResource("kit.refusedRule.capToday", defaultValue: "Cap \(limit), up to \(worst) today", bundle: bundle)
    case (true, false):
      LocalizedStringResource("kit.refusedRule.cap", defaultValue: "Cap \(limit), up to \(worst)", bundle: bundle)
    case (false, true):
      LocalizedStringResource("kit.refusedRule.limitToday", defaultValue: "Limit \(limit), up to \(worst) today", bundle: bundle)
    case (false, false):
      LocalizedStringResource("kit.refusedRule.limit", defaultValue: "Limit \(limit), up to \(worst)", bundle: bundle)
    }
  }

  /// A pause after a loss: when the losing trade closed and when entries may resume.
  static func refusedCooldown(_ loss: String, _ until: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.refusedRule.cooldown", defaultValue: "loss at \(loss) · no entry before \(until)",
      bundle: bundle)
  }

  /// "22 blocked by 5 rules": the refused entries of a day and how many rules refused them.
  static func refusedTally(_ blocked: Int, rules: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.refusedRule.tally", defaultValue: "\(blocked) blocked by \(rules) rules", bundle: bundle)
  }
}

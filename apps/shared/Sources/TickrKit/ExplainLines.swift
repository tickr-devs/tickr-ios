import Foundation

extension DecisionV1 {
  /// The lines an explanation lists, what decided the verdict first: the failed checks, then the
  /// admission (`checks.count`), then the passed checks, each group in the strategy's order. A card
  /// that fits only a few rows then shows why, never only a passed check.
  public var explainLines: [Int] {
    let failed = checks.indices.filter { !checks[$0].passed }
    let passed = checks.indices.filter { checks[$0].passed }
    return failed + [checks.count] + passed
  }

  /// The checks alone in that order, the failed ones first: in a list longer than its card a failed
  /// check otherwise waits under the ones that passed.
  public var checksWhyFirst: [CheckV1] {
    explainLines.filter(checks.indices.contains).map { checks[$0] }
  }
}

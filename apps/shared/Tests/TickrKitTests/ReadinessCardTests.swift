import Foundation
import Testing
@testable import TickrKit

@Suite("Readiness card") struct ReadinessCardTests {
  /// The example document, changed by `edit`.
  static func card(_ edit: (inout [String: Any]) -> Void = { _ in }) throws -> ReadinessCard {
    var object = try #require(try JSONSerialization.jsonObject(with: fixture("readiness-v1.json")) as? [String: Any])
    edit(&object)
    return ReadinessCard(try Wire.decoder().decode(ReadinessV1.self, from: JSONSerialization.data(withJSONObject: object)))
  }

  /// Changes the checks the document lists.
  static func checks(_ object: inout [String: Any], _ edit: (inout [String: Any]) -> Void) {
    object["checklist"] = (object["checklist"] as? [[String: Any]])?.map { check in
      var check = check
      edit(&check)
      return check
    }
  }

  /// Changes the approval record of the environment that needs one.
  static func approval(_ object: inout [String: Any], _ edit: (inout [String: Any]) -> Void) {
    object["environments"] = (object["environments"] as? [[String: Any]])?.map { environment in
      var environment = environment
      if var record = environment["authorization"] as? [String: Any] {
        edit(&record)
        environment["authorization"] = record
      }
      return environment
    }
  }

  @Test("Only passed checks count; the next one is the first that did not pass")
  func counts() throws {
    let card = try Self.card()
    #expect(card.rows.count == 6)
    #expect(card.passed == 1)
    #expect(card.next?.check.code == .cleanDays)
    #expect(card.next?.progress == 0.6)
    #expect(!card.ready)
    #expect(card.rows.map(\.id) == Array(0..<6))
  }

  @Test("Ready only when every check passed, and never without a check")
  func ready() throws {
    let all = try Self.card { Self.checks(&$0) { $0["state"] = "pass" } }
    #expect(all.ready && all.next == nil && all.fraction == 1)
    let none = try Self.card { $0["checklist"] = [Any]() }
    #expect(!none.ready && none.fraction == 0)
  }

  @Test("A state or a check newer than the app never counts as passed or disappears")
  func newer() throws {
    let card = try Self.card { Self.checks(&$0) { $0["state"] = "waived"; $0["code"] = "two_owners" } }
    #expect(card.rows.count == 6 && card.passed == 0)
    #expect(card.next?.title.key == ReadinessText.otherCheck.key)
  }

  @Test("Each check says what the bot found")
  func values() throws {
    let locale = Locale(identifier: "en_US")
    let values = try Self.card().rows.map { $0.value(locale: locale) }
    let day = try WireDate("2026-11-13").dayText(locale: locale)
    #expect(values == ["3 / 5", "passed", "last \(day)", "not known", "no", "not valid"])
  }

  @Test("A count the app cannot read has no bar")
  func progress() throws {
    let card = try Self.card { Self.checks(&$0) { $0["value"] = "3 / 0" } }
    #expect(card.rows.allSatisfy { $0.progress == nil })
  }

  @Test("The approval is signed only when the bot's gate takes it")
  func approvals() throws {
    guard case .notValid(let cause) = try Self.card().approval else {
      Issue.record("a record of another configuration must not read as signed")
      return
    }
    #expect(!cause.isEmpty)
    let valid = try Self.card { Self.approval(&$0) { $0["valid"] = true } }
    #expect(valid.approval == .signed(try WireDate("2026-11-20")))
    let missing = try Self.card { Self.approval(&$0) { $0["present"] = false } }
    #expect(missing.approval == .notSigned)
    #expect(missing.rows.last?.value() == "not signed")
  }
}

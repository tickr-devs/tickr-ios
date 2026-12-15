import Foundation
import Testing
@testable import TickrKit

@Suite("The answer \"I did not sell it\" lasts while the disagreement does")
struct HandSaleAnswersTests {
  private func status(_ name: String) throws -> StatusV1 {
    try #require(try Wire.decoder().decode(StatusResponseV1.self, from: fixture(name)).status)
  }

  @Test func anAnswerStaysWhileTheBrokerHoldsNone() throws {
    var answers = HandSaleAnswers()
    answers.set("ABCD", kept: true)
    answers.follow(try status("status-response-v1.sold-by-hand.json"))
    #expect(answers.isKept("ABCD"))
  }

  @Test func anotherAddressForgetsEveryAnswer() {
    var answers = HandSaleAnswers()
    answers.set("ABCD", kept: true)
    answers.follow(nil)
    #expect(!answers.isKept("ABCD"))
  }

  @Test func anAnswerIsForgottenOnceTheDisagreementGoes() throws {
    var answers = HandSaleAnswers()
    answers.set("ABCD", kept: true)
    answers.follow(try status("status-response-v1.json"))
    #expect(!answers.isKept("ABCD"))
  }

  @Test func askAgainTakesTheAnswerBack() {
    var answers = HandSaleAnswers()
    answers.set("ABCD", kept: true)
    answers.set("ABCD", kept: false)
    #expect(!answers.isKept("ABCD"))
  }
}

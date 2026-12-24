import Testing
@testable import TickrKit

@Suite struct SentenceCaseTests {
  @Test("Only the first letter becomes large: two words, one word, none",
    arguments: zip(["en marcha", "running", ""], ["En marcha", "Running", ""]))
  func sentence(words: String, line: String) {
    #expect(words.sentence == line)
  }
}

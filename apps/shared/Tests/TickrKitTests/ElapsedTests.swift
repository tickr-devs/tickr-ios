import Foundation
import Testing
@testable import TickrKit

@Suite("Elapsed time in words")
struct ElapsedTests {
  @Test("Seconds, minutes, hours and days, each a small whole number")
  func units() {
    #expect(Elapsed.text(seconds: 47) == String(localized: L10n.elapsedSeconds(47)))
    #expect(Elapsed.text(seconds: Elapsed.secondsShownUpTo - 1)
      == String(localized: L10n.elapsedSeconds(Elapsed.secondsShownUpTo - 1)))
    #expect(Elapsed.text(seconds: Elapsed.secondsShownUpTo) == String(localized: L10n.elapsedMinutes(2)))
    #expect(Elapsed.text(seconds: 3 * 3_600) == String(localized: L10n.elapsedHours(3)))
    // A status 179,318 s old reads "2 d", never seconds.
    #expect(Elapsed.text(seconds: 179_318) == String(localized: L10n.elapsedDays(2)))
  }

  @Test("The number and its unit never wrap apart: they are joined by a no-break space")
  func noBreak() {
    for seconds in [35, Elapsed.secondsShownUpTo, 3 * 3_600, 179_318] {
      #expect(!Elapsed.text(seconds: seconds).contains(" "))
    }
  }

  @Test("Countdowns keep each number with its unit: \"2 min 14 s\" never wraps inside a pair")
  func countdownsNoBreak() {
    let joined = "\u{00A0}"
    let texts = [
      ConnectionCountdown.text(seconds: 45), ConnectionCountdown.text(seconds: 134),
      ConnectionCountdown.text(seconds: 3_900), String(localized: L10n.countdownHoursMinutes(4, 5)),
      String(localized: L10n.countdownMinutes(42)),
    ]
    for text in texts {
      let pairs = text.split(separator: " ")
      #expect(pairs.allSatisfy { $0.contains(joined) }, "\(text)")
    }
  }

  @Test("Ages, limits and waits keep each number with its unit")
  func agesNoBreak() {
    let texts = [
      SystemText.secondsAgo(35), SystemText.minutesAgo(4), SystemText.hoursAgo(2),
      L10n.botStartsIn(25), L10n.connectionTryTimeout(10),
    ].map { String(localized: $0) }
    for text in texts {
      #expect(text.contains("\u{00A0}"), "\(text)")
      #expect(!text.split(separator: " ").contains { ["s", "min", "h"].contains(String($0)) }, "\(text)")
    }
  }

  @Test("A clock behind the status reads 0 s, never a negative age")
  func negative() {
    #expect(Elapsed.text(seconds: -5) == String(localized: L10n.elapsedSeconds(0)))
  }
}

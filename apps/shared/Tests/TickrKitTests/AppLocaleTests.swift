import Foundation
import Testing

@testable import TickrKit

@Suite("Dates in the language the app is shown in")
struct AppLocaleTests {
  @Test("An app shown in Spanish on an English device writes Spanish dates, in the device's region")
  func spanishOnAnEnglishDevice() throws {
    let locale = Locale.inLanguage("es", on: Locale(identifier: "en_US"))
    #expect(locale.language.languageCode == .spanish)
    #expect(locale.region == .unitedStates)
    let day = try WireDate("2026-12-23").dayText(locale: locale).lowercased()
    #expect(day.hasPrefix("mié"), "\(day)")
    #expect(day.hasSuffix("23 dic"), "\(day)")
  }

  @Test("An app shown in English on a Spanish device writes English dates")
  func englishOnASpanishDevice() throws {
    let locale = Locale.inLanguage("en", on: Locale(identifier: "es_MX"))
    #expect(locale.region == .mexico)
    #expect(try WireDate("2026-12-23").dayText(locale: locale) == "Wed Dec 23")
  }

  @Test("The device's own locale stays as it is when it speaks the app's language, or none is named",
    arguments: ["es", "es-US", nil] as [String?])
  func sameLanguage(_ shown: String?) {
    let device = Locale(identifier: "es_MX")
    #expect(Locale.inLanguage(shown, on: device) == device)
  }

  @Test("The device's other settings stay: a 24-hour clock is kept in the other language")
  func keepsTheOtherSettings() {
    var parts = Locale.Components(identifier: "en_US")
    parts.hourCycle = .zeroToTwentyThree
    #expect(Locale.inLanguage("es", on: Locale(components: parts)).hourCycle == .zeroToTwentyThree)
  }
}

import Foundation

extension Locale {
  /// The language the app is shown in, with the device's region and its other settings: every date,
  /// list and length of time a person reads is written in it, so it always matches the words beside
  /// it. The device's own locale does not: on a Mac an app shown in Spanish keeps the system's
  /// English there.
  public static var app: Locale { inLanguage(shownLanguage, on: .autoupdatingCurrent) }

  /// The one of the app's translations its words are taken from. A change of language restarts the app.
  private static let shownLanguage = Bundle.main.preferredLocalizations.first

  /// `device`, in `shown` when that is another language.
  static func inLanguage(_ shown: String?, on device: Locale) -> Locale {
    guard let shown, let code = Locale.Language(identifier: shown).languageCode,
      code != device.language.languageCode
    else { return device }
    var parts = Locale.Components(locale: device)
    parts.languageComponents.languageCode = code
    parts.languageComponents.script = nil
    return Locale(components: parts)
  }
}

extension Calendar {
  /// The person's calendar with its names of days and months in the app's language (`Locale.app`).
  public static var app: Calendar {
    var calendar = Calendar.current
    calendar.locale = .app
    return calendar
  }
}

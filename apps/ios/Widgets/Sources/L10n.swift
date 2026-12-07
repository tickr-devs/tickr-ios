import Foundation

/// Every text of the widget extension (the Live Activity) that a person reads, in English, with
/// its Spanish translation in Localizable.xcstrings beside this file (docs/design-system.md,
/// rule 2). Causes and other shared texts come from TickrKit. Keys are `live.<name>`.
enum L10n {
  /// The extension's bundle, where Xcode compiles its String Catalog.
  static var bundle: LocalizedStringResource.BundleDescription { .main }

  /// The state line while every stop is confirmed: "2 positions protected".
  static func protected(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("live.protected", defaultValue: "\(count) positions protected", bundle: bundle)
  }
  /// The state line with no position open while the bot works: its result stays in the header.
  static var flatWorking: LocalizedStringResource {
    LocalizedStringResource("live.flatWorking", defaultValue: "No positions · bot working", bundle: bundle)
  }
  /// The state line while entries are paused; the reason, when the bot sent one, is its own line.
  static var paused: LocalizedStringResource {
    LocalizedStringResource("live.paused", defaultValue: "Entries paused", bundle: bundle)
  }
  /// The alarm: a stop the broker has not confirmed. Its row below carries the "!" and the
  /// symbol; the compact island, which has no rows, names the symbol itself.
  static var alarm: LocalizedStringResource {
    LocalizedStringResource("live.alarm", defaultValue: "Stop not confirmed", bundle: bundle)
  }
  /// A row without a target, in place of the bar: "stop $11.90".
  static func stopAt(_ price: String) -> LocalizedStringResource {
    LocalizedStringResource("live.stopAt", defaultValue: "stop \(price)", bundle: bundle)
  }
  /// The alarm of a silent bot: "Bot silent since 10:42". `time` is where the time of its last
  /// fresh status goes (`TextSlot`).
  static func silentSince(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("live.silentSince", defaultValue: "Bot silent since \(time)", bundle: bundle)
  }
  /// The alarm of a silent bot without the time of its last status.
  static var silent: LocalizedStringResource {
    LocalizedStringResource("live.silent", defaultValue: "Bot silent", bundle: bundle)
  }
  /// The compact island's trailing side while the bot is silent, beside the red "!".
  static var botShort: LocalizedStringResource {
    LocalizedStringResource("live.botShort", defaultValue: "Bot", bundle: bundle)
  }
  /// A stale activity (no push before its stale date, which a late push causes as well as a
  /// silent server): calm, never the alarm. "No update since 14:02"; `time` is where the time of
  /// the last pushed status goes (`TextSlot`).
  static func waitingSince(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("live.waitingSince", defaultValue: "No update since \(time)", bundle: bundle)
  }
  /// The same from a bot that sends no status time.
  static var waiting: LocalizedStringResource {
    LocalizedStringResource("live.waiting", defaultValue: "No recent update", bundle: bundle)
  }
  /// The first update after a silence.
  static var answering: LocalizedStringResource {
    LocalizedStringResource("live.answering", defaultValue: "Bot answering again", bundle: bundle)
  }
  /// The footnote while the bot is silent and every stop was working at the broker in the regular
  /// session; the time of the last status is in the state line only.
  static var silentFootnote: LocalizedStringResource {
    LocalizedStringResource("live.silentStops", defaultValue: "Positions stay under broker stops", bundle: bundle)
  }
  /// The footnote while the bot is silent outside the regular session, when the broker holds no
  /// stops and the bot watches them itself.
  static var silentOutside: LocalizedStringResource {
    LocalizedStringResource("live.silentOutside", defaultValue: "No broker stops outside 9:30–16:00 ET", bundle: bundle)
  }
  /// How long ago the bot wrote the status shown, counting on its own: "Updated 0:12". `age` is
  /// where the counting time goes (`TextSlot`).
  static func updated(_ age: String) -> LocalizedStringResource {
    LocalizedStringResource("live.updated", defaultValue: "Updated \(age)", bundle: bundle)
  }
  /// The button that opens the Positions tab.
  static var positions: LocalizedStringResource {
    LocalizedStringResource("live.positions", defaultValue: "Positions", bundle: bundle)
  }
  /// The button that opens the Chart tab.
  static var chart: LocalizedStringResource {
    LocalizedStringResource("live.chart", defaultValue: "Chart", bundle: bundle)
  }
  /// The button that opens the Activity tab.
  static var activity: LocalizedStringResource {
    LocalizedStringResource("live.activity", defaultValue: "Activity", bundle: bundle)
  }
  /// The positions that did not fit on one line of chips: "+17".
  static func more(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("live.more", defaultValue: "+\(count)", bundle: bundle)
  }
  /// The summary's best position: "Best ABCD +$4.10".
  static func best(_ symbol: String, _ result: String) -> LocalizedStringResource {
    LocalizedStringResource("live.best", defaultValue: "Best \(symbol) \(result)", bundle: bundle)
  }
  /// The summary's worst position: "Worst KLMN −$1.20".
  static func worst(_ symbol: String, _ result: String) -> LocalizedStringResource {
    LocalizedStringResource("live.worst", defaultValue: "Worst \(symbol) \(result)", bundle: bundle)
  }
  /// The short word before the compact island's counting age: "Refresh 0:37" ("Hace 0:37"): short in
  /// every language, so the island stays narrow.
  static var ageWord: LocalizedStringResource {
    LocalizedStringResource("live.ageWord", defaultValue: "Refresh", bundle: bundle)
  }
}

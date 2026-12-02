import Foundation

/// Every text of the widget extension (the Live Activity) that a person reads, in English, with
/// its Spanish translation in Localizable.xcstrings beside this file (docs/design-system.md,
/// rule 2). Causes and other shared texts come from TickrKit. Keys are `live.<name>`.
enum L10n {
  /// The extension's bundle, where Xcode compiles its String Catalog.
  static var bundle: LocalizedStringResource.BundleDescription { .main }

  /// The product name beside the mark in the expanded island.
  static var brand: LocalizedStringResource {
    LocalizedStringResource("live.brand", defaultValue: "Tickr", bundle: bundle)
  }
  /// The compact island's leading side once every position is closed.
  static var flat: LocalizedStringResource {
    LocalizedStringResource("live.flat", defaultValue: "Flat", bundle: bundle)
  }
  /// The last state of the day, before the activity ends; the day's result stays in the header.
  static var flatClosed: LocalizedStringResource {
    LocalizedStringResource("live.flatClosed", defaultValue: "Flat · all positions closed", bundle: bundle)
  }
  /// The Lock Screen's headline while every stop is confirmed: "Tickr · 2 positions protected".
  static func protected(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("live.protected", defaultValue: "Tickr · \(count) positions protected", bundle: bundle)
  }
  /// Entries are paused for a reason the bot did not send.
  static var paused: LocalizedStringResource {
    LocalizedStringResource("live.paused", defaultValue: "Entries paused", bundle: bundle)
  }
  /// Entries are paused, and why: "Entries paused · Quote stream quiet".
  static func pausedBecause(_ reason: String) -> LocalizedStringResource {
    LocalizedStringResource("live.pausedBecause", defaultValue: "Entries paused · \(reason)", bundle: bundle)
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
  /// The stops line's subject in the island: every stop.
  static var stops: LocalizedStringResource {
    LocalizedStringResource("live.stops", defaultValue: "Stops", bundle: bundle)
  }
  /// The stops line's subject on the Lock Screen when a row's bar hides its stop price:
  /// "Stops $11.90 · $8.78" (only the hidden prices).
  static func stopsAt(_ prices: String) -> LocalizedStringResource {
    LocalizedStringResource("live.stopsAt", defaultValue: "Stops \(prices)", bundle: bundle)
  }
  /// During the alarm, the subject in the island is each other position: "KLMN stop".
  static func symbolStop(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("live.symbolStop", defaultValue: "\(symbol) stop", bundle: bundle)
  }
  /// During the alarm, on the Lock Screen, for a row whose bar hides its stop price: "KLMN stop
  /// $8.78".
  static func symbolStopAt(_ symbol: String, _ price: String) -> LocalizedStringResource {
    LocalizedStringResource("live.symbolStopAt", defaultValue: "\(symbol) stop \(price)", bundle: bundle)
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
  /// The stale activity's footnote: "Figures as of 14:02 · waiting for the next update".
  static func waitingFootnote(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("live.waitingFootnote", defaultValue: "Figures as of \(time) · waiting for the next update",
      bundle: bundle)
  }
  /// The same without a status time.
  static var waitingNext: LocalizedStringResource {
    LocalizedStringResource("live.waitingNext", defaultValue: "Waiting for the next update", bundle: bundle)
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
  /// The last line when more positions are open than the rows show: how many more and their
  /// result, "+17 more · −$3.20 open".
  static func moreOpen(_ count: Int, _ result: String) -> LocalizedStringResource {
    LocalizedStringResource("live.moreOpen", defaultValue: "+\(count) more · \(result) open", bundle: bundle)
  }
  /// The same while a hidden position has no result yet: "+17 more".
  static func more(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("live.more", defaultValue: "+\(count) more", bundle: bundle)
  }
  /// When the broker last confirmed the stops: "Stops confirmed at broker 2 s ago". `age` is
  /// where the counting time goes (`TextSlot`).
  static func confirmed(_ subject: String, _ age: String) -> LocalizedStringResource {
    LocalizedStringResource("live.confirmed", defaultValue: "\(subject) confirmed at broker \(age) ago", bundle: bundle)
  }
}

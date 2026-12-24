import Foundation

/// Texts of a day's replay on the chart.
public enum ReplayWords {
  static var bundle: LocalizedStringResource.BundleDescription { L10n.bundle }

  /// The tool's name in the chart tools.
  public static var title: LocalizedStringResource {
    LocalizedStringResource("kit.replay.title", defaultValue: "Replay", bundle: bundle)
  }
  /// The chart's header while a day is replayed: "Replay · Mon Dec 21".
  public static func titled(_ day: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.replay.titled", defaultValue: "Replay · \(day)", bundle: bundle)
  }
  /// Title of the choice of the day.
  public static var chooseDay: LocalizedStringResource {
    LocalizedStringResource("kit.replay.chooseDay", defaultValue: "Day to replay", bundle: bundle)
  }
  public static var play: LocalizedStringResource {
    LocalizedStringResource("kit.replay.play", defaultValue: "Play", bundle: bundle)
  }
  public static var pause: LocalizedStringResource {
    LocalizedStringResource("kit.replay.pause", defaultValue: "Pause", bundle: bundle)
  }
  public static var minuteBack: LocalizedStringResource {
    LocalizedStringResource("kit.replay.minuteBack", defaultValue: "One minute back", bundle: bundle)
  }
  public static var minuteForward: LocalizedStringResource {
    LocalizedStringResource("kit.replay.minuteForward", defaultValue: "One minute forward", bundle: bundle)
  }
  public static var nextTrade: LocalizedStringResource {
    LocalizedStringResource("kit.replay.nextTrade", defaultValue: "To the next trade", bundle: bundle)
  }
  /// The day's bar (VoiceOver).
  public static var time: LocalizedStringResource {
    LocalizedStringResource("kit.replay.time", defaultValue: "Time of the day", bundle: bundle)
  }
  /// "2×": minutes of the day per second.
  public static func speed(_ speed: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.replay.speed", defaultValue: "\(speed)×", bundle: bundle)
  }
  /// The speed (VoiceOver).
  public static var speedName: LocalizedStringResource {
    LocalizedStringResource("kit.replay.speedName", defaultValue: "Speed", bundle: bundle)
  }
  public static func speedValue(_ speed: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.replay.speedValue", defaultValue: "Day minutes per second: \(speed)", bundle: bundle)
  }
  /// Why the bot has nothing of the day to play.
  public static var failed: LocalizedStringResource {
    LocalizedStringResource("kit.replay.failed", defaultValue: "This day can't be replayed", bundle: bundle)
  }
  public static var tryAnother: LocalizedStringResource {
    LocalizedStringResource("kit.replay.tryAnother", defaultValue: "Choose another day, or try again later.", bundle: bundle)
  }
  /// The symbol has no candles on the day.
  public static var noBars: LocalizedStringResource {
    LocalizedStringResource("kit.replay.noBars", defaultValue: "Choose another symbol or another day.", bundle: bundle)
  }

  /// No purchase up to the minute shown; the rest of the day is not told.
  public static var noTradesYet: LocalizedStringResource {
    LocalizedStringResource("kit.replay.noTradesYet", defaultValue: "No trades yet", bundle: bundle)
  }

  /// Titles of the whole-screen chart's side column: what the bot held and had done by "10:31".
  public static func positionAt(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.replay.positionAt", defaultValue: "Position at \(time)", bundle: bundle)
  }
  public static func botBy(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.replay.botBy", defaultValue: "Bot by \(time)", bundle: bundle)
  }
  public static var noPosition: LocalizedStringResource {
    LocalizedStringResource("kit.replay.noPosition", defaultValue: "None", bundle: bundle)
  }
  public static var result: LocalizedStringResource {
    LocalizedStringResource("kit.replay.result", defaultValue: "Result", bundle: bundle)
  }
  public static var closedTrades: LocalizedStringResource {
    LocalizedStringResource("kit.replay.closedTrades", defaultValue: "Closed trades", bundle: bundle)
  }
  /// Where the stop stood: "stop 11.90".
  public static func stopAt(_ price: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.replay.stopAt", defaultValue: "stop \(price)", bundle: bundle)
  }

  public static var done: LocalizedStringResource {
    LocalizedStringResource("kit.replay.done", defaultValue: "Done", bundle: bundle)
  }
}

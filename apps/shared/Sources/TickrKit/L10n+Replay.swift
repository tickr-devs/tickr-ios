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
  public static var done: LocalizedStringResource {
    LocalizedStringResource("kit.replay.done", defaultValue: "Done", bundle: bundle)
  }
}

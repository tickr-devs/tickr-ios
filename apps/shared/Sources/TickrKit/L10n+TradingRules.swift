import Foundation

/// The words of the "Trading rules" screens, one set for the iPhone, the iPad and the Mac: the
/// rules' names, what a change means and when it starts, and the history.
public enum TradingRulesText {
  /// The screen's name and its row in Settings.
  public static var title: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.title", defaultValue: "Trading rules", bundle: L10n.bundle)
  }
  /// Under the Settings row's name.
  public static var rowLine: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.rowLine", defaultValue: "limits and hours", bundle: L10n.bundle)
  }
  /// After that line while changes wait for the next trading day; argument: how many rules.
  public static func waiting(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.waiting", defaultValue: "\(count) waiting", bundle: L10n.bundle)
  }
  /// The card of the limits.
  public static var risk: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.risk", defaultValue: "Risk", bundle: L10n.bundle)
  }
  /// The card of the trading hours.
  public static var hours: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.hours", defaultValue: "When it trades", bundle: L10n.bundle)
  }
  /// The card of what no setting can turn off.
  public static var alwaysOn: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.alwaysOn", defaultValue: "Always on", bundle: L10n.bundle)
  }
  public static var stopAlways: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.stopAlways",
      defaultValue: "A stop for every position", bundle: L10n.bundle)
  }
  public static var sentOnce: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.sentOnce", defaultValue: "Each order is sent once", bundle: L10n.bundle)
  }
  public static var noOvernight: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.noOvernight",
      defaultValue: "Nothing is held overnight", bundle: L10n.bundle)
  }
  /// The badge of a rule nothing can change.
  public static var fixed: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.fixed", defaultValue: "Fixed", bundle: L10n.bundle)
  }
  /// The regular session's badge: the bot always trades it.
  public static var always: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.always", defaultValue: "Always", bundle: L10n.bundle)
  }
  /// A rule that is on, where it has no amount.
  public static var on: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.on", defaultValue: "On", bundle: L10n.bundle)
  }
  /// A rule that is off.
  public static var off: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.off", defaultValue: "Off", bundle: L10n.bundle)
  }
  /// A pause's length; argument: the minutes.
  public static func minutes(_ count: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.minutes", defaultValue: "\(count)\u{00A0}min", bundle: L10n.bundle)
  }
  public static var dailyLoss: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.dailyLoss", defaultValue: "Daily loss limit", bundle: L10n.bundle)
  }
  public static var dailyLossNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.dailyLossNote",
      defaultValue: "No new entries for the day once losses and the risk of open trades reach this.",
      bundle: L10n.bundle)
  }
  public static var weeklyLoss: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.weeklyLoss", defaultValue: "Weekly loss limit", bundle: L10n.bundle)
  }
  public static var weeklyLossNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.weeklyLossNote",
      defaultValue: "The same for the week, Monday to Friday.", bundle: L10n.bundle)
  }
  public static var tradeLoss: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.tradeLoss", defaultValue: "Loss per trade", bundle: L10n.bundle)
  }
  public static var tradeLossNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.tradeLossNote",
      defaultValue: "How much one trade may lose at its stop. The bot sizes the trade from it.", bundle: L10n.bundle)
  }
  public static var positionSize: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.positionSize", defaultValue: "Position size", bundle: L10n.bundle)
  }
  public static var positionSizeNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.positionSizeNote",
      defaultValue: "The most one position may cost.", bundle: L10n.bundle)
  }
  public static var openPositions: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.openPositions", defaultValue: "Open positions", bundle: L10n.bundle)
  }
  public static var openPositionsNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.openPositionsNote",
      defaultValue: "At most this many at once.", bundle: L10n.bundle)
  }
  /// The same with the bot's own maximum; argument: that number.
  public static func openPositionsMost(_ count: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.openPositionsMost",
      defaultValue: "At most this many at once. \(count) is the most the bot can close in time before the day ends.",
      bundle: L10n.bundle)
  }
  public static var lossStreak: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.lossStreak",
      defaultValue: "Stop after losses in a row", bundle: L10n.bundle)
  }
  public static var lossStreakNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.lossStreakNote",
      defaultValue: "After this many stop-outs in a row, no new entries until tomorrow.", bundle: L10n.bundle)
  }
  public static var lossPause: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.lossPause", defaultValue: "Pause after a loss", bundle: L10n.bundle)
  }
  public static var lossPauseNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.lossPauseNote",
      defaultValue: "No new entry in the same stock for this long after it lost.", bundle: L10n.bundle)
  }
  public static var premarket: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.premarket", defaultValue: "Pre-market", bundle: L10n.bundle)
  }
  public static var regular: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.regular", defaultValue: "Regular session", bundle: L10n.bundle)
  }
  public static var afterHours: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.afterHours", defaultValue: "After-hours", bundle: L10n.bundle)
  }
  public static var hoursNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.hoursNote",
      defaultValue: "The bot opens and closes trades in these hours.", bundle: L10n.bundle)
  }
  /// A session's hours, New York time; arguments: its start and end ("04:00", "09:30").
  public static func span(_ from: String, _ to: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.span", defaultValue: "\(from)–\(to) ET", bundle: L10n.bundle)
  }
  /// The switch of a limit that can be off.
  public static var useLimit: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.useLimit", defaultValue: "Use this limit", bundle: L10n.bundle)
  }
  /// The switch of the pause.
  public static var usePause: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.usePause", defaultValue: "Use this pause", bundle: L10n.bundle)
  }
  /// The switch of a session.
  public static var tradeHours: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.tradeHours", defaultValue: "Trade in these hours", bundle: L10n.bundle)
  }
  /// VoiceOver's name of the − button.
  public static var less: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.less", defaultValue: "Less", bundle: L10n.bundle)
  }
  /// VoiceOver's name of the + button.
  public static var more: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.more", defaultValue: "More", bundle: L10n.bundle)
  }
  /// Under the editor's figure: the present value.
  public static func now(_ value: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.now", defaultValue: "now \(value)", bundle: L10n.bundle)
  }
  /// The same when the rule is off.
  public static var nowOff: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.nowOff", defaultValue: "now off", bundle: L10n.bundle)
  }
  /// The most every open trade together may lose with the edited value; argument: dollars.
  public static func openRisk(_ value: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.openRisk",
      defaultValue: "all open trades risk at most \(value)", bundle: L10n.bundle)
  }
  public static var atOnce: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.atOnce", defaultValue: "Stricter. Works at once", bundle: L10n.bundle)
  }
  public static var atOnceNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.atOnceNote",
      defaultValue: "For new entries. Open trades keep their stops.", bundle: L10n.bundle)
  }
  /// A change that allows more risk; argument: when the next trading day opens ("Tue Nov 17, 04:00 ET").
  public static func looser(_ day: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.looser", defaultValue: "Looser. Starts \(day)", bundle: L10n.bundle)
  }
  /// Argument: this device's check ("Face ID").
  public static func looserNote(_ check: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.looserNote",
      defaultValue: "Today keeps the present limit. \(check) confirms.", bundle: L10n.bundle)
  }
  /// A session turned on; argument: when.
  public static func hoursLooser(_ day: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.hoursLooser",
      defaultValue: "More hours from \(day)", bundle: L10n.bundle)
  }
  /// Argument: this device's check.
  public static func hoursLooserNote(_ check: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.hoursLooserNote",
      defaultValue: "Today’s hours stay as they are. \(check) confirms.", bundle: L10n.bundle)
  }
  /// A session turned off; argument: when.
  public static func starts(_ day: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.starts", defaultValue: "Starts \(day)", bundle: L10n.bundle)
  }
  public static var startsNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.startsNote",
      defaultValue: "Today’s hours stay as they are.", bundle: L10n.bundle)
  }
  /// Under a stricter limit that still waits for the next trading day.
  public static var limitStartsNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.limitStartsNote",
      defaultValue: "Today keeps the present limit.", bundle: L10n.bundle)
  }
  /// Why nothing was sent when this device's check broke before the owner could answer; argument: the check.
  public static func checkFailed(_ check: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.checkFailed",
      defaultValue: "\(check) did not answer. Try again.", bundle: L10n.bundle)
  }
  /// The key over the number pad that ends typing.
  public static var typed: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.typed", defaultValue: "Done", bundle: L10n.bundle)
  }
  public static var noChange: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.noChange", defaultValue: "No change", bundle: L10n.bundle)
  }
  public static var noChangeNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.noChangeNote",
      defaultValue: "This is the present value.", bundle: L10n.bundle)
  }
  /// When a waiting change starts; arguments: the day ("Tue Nov 17") and the time ("04:00").
  public static func moment(_ day: String, _ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.moment", defaultValue: "\(day), \(time) ET", bundle: L10n.bundle)
  }
  /// The same when the bot does not name the day.
  public static var nextDay: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.nextDay", defaultValue: "the next trading day", bundle: L10n.bundle)
  }
  /// The hold card's title; argument: the new value.
  public static func set(_ value: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.set", defaultValue: "Set \(value)", bundle: L10n.bundle)
  }
  public static var turnOn: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.turnOn", defaultValue: "Turn on", bundle: L10n.bundle)
  }
  public static var turnOff: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.turnOff", defaultValue: "Turn off", bundle: L10n.bundle)
  }
  /// The hold card while the value is the present one.
  public static var changeFirst: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.changeFirst",
      defaultValue: "Change the value first", bundle: L10n.bundle)
  }
  /// The hold card once the bot took the change.
  public static var saved: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.saved", defaultValue: "Saved", bundle: L10n.bundle)
  }
  /// Under a rule with a waiting change; arguments: the value and when it starts.
  public static func from(_ value: String, _ day: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.from", defaultValue: "\(value) from \(day)", bundle: L10n.bundle)
  }
  /// In the editor of such a rule; arguments: the value and when it starts.
  public static func waitsFor(_ value: String, _ day: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.waitsFor",
      defaultValue: "\(value) waits for \(day)", bundle: L10n.bundle)
  }
  public static var cancelWaiting: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.cancelWaiting", defaultValue: "Cancel this change", bundle: L10n.bundle)
  }
  /// A change the bot refused or that was not sent; argument: why.
  public static func notChanged(_ cause: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.notChanged", defaultValue: "Not changed. \(cause)", bundle: L10n.bundle)
  }
  public static var noLink: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.noLink", defaultValue: "Can’t reach the bot", bundle: L10n.bundle)
  }
  /// Argument: when the values were read ("10:46").
  public static func noLinkNote(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.noLinkNote",
      defaultValue: "Values as of \(time). They can be changed once it is back.", bundle: L10n.bundle)
  }
  public static var readFailed: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.readFailed",
      defaultValue: "Couldn’t read the trading rules", bundle: L10n.bundle)
  }
  public static var history: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.history", defaultValue: "Change history", bundle: L10n.bundle)
  }
  public static var historyEmpty: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.historyEmpty", defaultValue: "No changes yet", bundle: L10n.bundle)
  }
  public static var historyNote: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.historyNote",
      defaultValue: "Open a change to put the rules back as they were before it.", bundle: L10n.bundle)
  }
  /// A history badge: the change waits for the next trading day.
  public static var waits: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.waits", defaultValue: "Waits", bundle: L10n.bundle)
  }
  /// A history badge: the change put earlier rules back.
  public static var putBackBadge: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.putBackBadge", defaultValue: "Put back", bundle: L10n.bundle)
  }
  /// A history badge: the bot could not write the change.
  public static var notSavedBadge: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.notSavedBadge", defaultValue: "Not saved", bundle: L10n.bundle)
  }
  /// A rule's change; arguments: the value before and after.
  public static func change(_ before: String, _ after: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.change", defaultValue: "\(before) → \(after)", bundle: L10n.bundle)
  }
  public static var putBackTitle: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.putBackTitle", defaultValue: "Put the rules back", bundle: L10n.bundle)
  }
  /// Argument: the change's day and time.
  public static func putBackNote(_ moment: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.putBackNote",
      defaultValue: "As they were before the change of \(moment).", bundle: L10n.bundle)
  }
  public static var putBackNothing: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.putBackNothing",
      defaultValue: "The rules already stand as they were before this change.", bundle: L10n.bundle)
  }
  /// The hold card of the put-back sheet.
  public static var putBackHold: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.putBackHold", defaultValue: "Put back", bundle: L10n.bundle)
  }
  /// Under a rule the put-back moves at once.
  public static var lineAtOnce: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.lineAtOnce", defaultValue: "at once", bundle: L10n.bundle)
  }
  /// Under a rule the put-back moves later; argument: when.
  public static func lineFrom(_ day: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.lineFrom", defaultValue: "from \(day)", bundle: L10n.bundle)
  }
  public static var lineCancels: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.lineCancels",
      defaultValue: "the waiting change is cancelled", bundle: L10n.bundle)
  }
  /// What Face ID or Touch ID says the check is for.
  public static var reason: LocalizedStringResource {
    LocalizedStringResource("kit.tradingRules.reason",
      defaultValue: "Confirm a looser trading rule", bundle: L10n.bundle)
  }
}

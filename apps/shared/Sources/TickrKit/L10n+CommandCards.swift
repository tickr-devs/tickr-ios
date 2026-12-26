import Foundation

// The words on the bot commands' action cards (mockup page "common", board ButtonLib), shared by
// both apps, in English with their Spanish translation in Resources/Localizable.xcstrings.

/// A command card's title, its title once done, and its consequence line.
public enum CommandCardText {
  public static var pauseTitle: LocalizedStringResource {
    LocalizedStringResource("kit.card.pauseTitle", defaultValue: "Pause new entries", bundle: L10n.bundle)
  }
  /// Settings' Bot line while the operator's pause is on ("1 open · new entries paused");
  /// argument: what the line says otherwise.
  public static func pausedLine(_ state: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.pausedLine", defaultValue: "\(state) · new entries paused", bundle: L10n.bundle)
  }
  /// The same line while the bot itself stopped buying ("1 open · new entries blocked").
  public static func blockedLine(_ state: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.blockedLine", defaultValue: "\(state) · new entries blocked", bundle: L10n.bundle)
  }
  /// Settings' Bot line: `state`, and what holds new entries.
  public static func heldLine(_ state: LocalizedStringResource, _ hold: EntriesHold?) -> LocalizedStringResource {
    switch hold {
    case nil: state
    case .paused: pausedLine(String(localized: state))
    case .stopsRefused: blockedLine(String(localized: state))
    }
  }
  public static var pauseDone: LocalizedStringResource {
    LocalizedStringResource("kit.card.pauseDone", defaultValue: "Entries paused", bundle: L10n.bundle)
  }
  /// The line under Pause new entries with `count` positions open; nil while their number is not known.
  public static func pauseLine(open count: Int?) -> LocalizedStringResource {
    if let count, count > 0 {
      return LocalizedStringResource("kit.card.pauseLine", defaultValue: "Open positions keep their stops", bundle: L10n.bundle)
    }
    return LocalizedStringResource("kit.card.pauseLineFlat", defaultValue: "No new buys until you resume", bundle: L10n.bundle)
  }
  public static var resumeTitle: LocalizedStringResource {
    LocalizedStringResource("kit.card.resumeTitle", defaultValue: "Resume entries", bundle: L10n.bundle)
  }
  public static var resumeDone: LocalizedStringResource {
    LocalizedStringResource("kit.card.resumeDone", defaultValue: "Entries resumed", bundle: L10n.bundle)
  }
  public static var resumeLine: LocalizedStringResource {
    LocalizedStringResource("kit.card.resumeLine", defaultValue: "The bot may buy again today", bundle: L10n.bundle)
  }
  public static var startTitle: LocalizedStringResource {
    LocalizedStringResource("kit.card.startTitle", defaultValue: "Start the bot", bundle: L10n.bundle)
  }
  public static var startDone: LocalizedStringResource {
    LocalizedStringResource("kit.card.startDone", defaultValue: "Bot running", bundle: L10n.bundle)
  }
  /// The line under Start the bot: what it does with `count` positions open; nil while their number
  /// is not known, so nothing is said about them.
  public static func startLine(open count: Int?) -> LocalizedStringResource {
    guard let count, count > 0 else {
      return LocalizedStringResource("kit.card.startLine", defaultValue: "Checks first. Then the bot may buy",
        bundle: L10n.bundle)
    }
    return LocalizedStringResource("kit.card.startLineOpen",
      defaultValue: "Checks first. Then the bot looks after the \(count) positions and may buy", bundle: L10n.bundle)
  }
  public static var stopTitle: LocalizedStringResource {
    LocalizedStringResource("kit.card.stopTitle", defaultValue: "Stop the bot", bundle: L10n.bundle)
  }
  public static var stopDone: LocalizedStringResource {
    LocalizedStringResource("kit.card.stopDone", defaultValue: "Bot stopped", bundle: L10n.bundle)
  }
  /// Under Stop the bot while no position is open.
  public static var stopLineFlat: LocalizedStringResource {
    LocalizedStringResource("kit.card.stopLineFlat",
      defaultValue: "No position is open. No new trades until you start it", bundle: L10n.bundle)
  }
  /// Under Stop the bot while positions are open: the hold only asks what happens to them (`StopText`).
  public static func stopAsksLine(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.stopAsksLine", defaultValue: "Next you choose what happens to \(count) positions",
      bundle: L10n.bundle)
  }
  /// The line under Stop the bot: what its hold does with `count` positions open; nil while their
  /// number is not known, so nothing is said about them. `asked`: the stop is on its way or done, so
  /// no hold and no choice about the positions is left to name.
  public static func stopLine(open count: Int?, asked: Bool = false) -> LocalizedStringResource {
    guard let count, !asked else { return stopDoneLine }
    return count > 0 ? stopAsksLine(count) : stopLineFlat
  }
  public static var cancelDone: LocalizedStringResource {
    LocalizedStringResource("kit.card.cancelDone", defaultValue: "Order cancelled", bundle: L10n.bundle)
  }
  public static var cancelLine: LocalizedStringResource {
    LocalizedStringResource("kit.card.cancelLine", defaultValue: "Cancels the working entry; nothing else changes",
      bundle: L10n.bundle)
  }
  /// A consequence line followed by the owner check it asks for: "… · then Face ID".
  public static func thenBiometry(_ line: String, _ biometry: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.thenBiometry", defaultValue: "\(line) · then \(biometry)", bundle: L10n.bundle)
  }
  public static func closeTitle(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.closeTitle", defaultValue: "Close \(symbol)", bundle: L10n.bundle)
  }
  public static func closeDone(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.closeDone", defaultValue: "\(symbol) closed", bundle: L10n.bundle)
  }
  /// The stop is named only where the close cancels one (`StopState.isAtBroker`).
  public static func closeLine(_ quantity: String, stop: StopState?) -> LocalizedStringResource {
    stop?.isAtBroker == true
      ? LocalizedStringResource("kit.card.closeLine",
        defaultValue: "Sells \(quantity) shares at market · stop cancelled first", bundle: L10n.bundle)
      : LocalizedStringResource("kit.card.closeLineNoStop", defaultValue: "Sells \(quantity) shares at market",
        bundle: L10n.bundle)
  }
  /// Under "ABCD closed".
  public static var closeDoneLine: LocalizedStringResource {
    LocalizedStringResource("kit.card.closeDoneLine", defaultValue: "Sold at market", bundle: L10n.bundle)
  }
  public static func closeAllTitle(_ count: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.closeAllTitle", defaultValue: "Close all \(count) positions", bundle: L10n.bundle)
  }
  /// The same on its small button in the positions' header.
  public static var closeAllShort: LocalizedStringResource {
    LocalizedStringResource("kit.card.closeAllShort", defaultValue: "Close all", bundle: L10n.bundle)
  }
  public static var closeAllDone: LocalizedStringResource {
    LocalizedStringResource("kit.card.allClosed", defaultValue: "Positions closed", bundle: L10n.bundle)
  }
  public static func closeAllLine(_ amount: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.closeAllLine", defaultValue: "Sells everything at market · ≈ \(amount)",
      bundle: L10n.bundle)
  }
  public static func cancelTitle(_ symbol: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.cancelTitle", defaultValue: "Cancel the \(symbol) order", bundle: L10n.bundle)
  }
  /// The owner checks a device offers, named in `thenBiometry`.
  public static var faceID: LocalizedStringResource {
    LocalizedStringResource("kit.card.faceID", defaultValue: "Face ID", bundle: L10n.bundle)
  }
  public static var touchID: LocalizedStringResource {
    LocalizedStringResource("kit.card.touchID", defaultValue: "Touch ID", bundle: L10n.bundle)
  }
  public static var opticID: LocalizedStringResource {
    LocalizedStringResource("kit.card.opticID", defaultValue: "Optic ID", bundle: L10n.bundle)
  }
  public static var passcode: LocalizedStringResource {
    LocalizedStringResource("kit.card.passcode", defaultValue: "the passcode", bundle: L10n.bundle)
  }
  public static var password: LocalizedStringResource {
    LocalizedStringResource("kit.card.password", defaultValue: "your password", bundle: L10n.bundle)
  }
  /// Under "Bot running".
  public static var startDoneLine: LocalizedStringResource {
    LocalizedStringResource("kit.card.startDoneLine", defaultValue: "It may trade now", bundle: L10n.bundle)
  }
  /// Under "Bot stopped".
  public static var stopDoneLine: LocalizedStringResource {
    LocalizedStringResource("kit.card.stopDoneLine", defaultValue: "No new trades until you start it", bundle: L10n.bundle)
  }
  /// A close the bot took, while its broker stop is still being cancelled: nothing is sold yet.
  public static var stopFirst: LocalizedStringResource {
    LocalizedStringResource("kit.card.stopFirst", defaultValue: "Taking the stop off first", bundle: L10n.bundle)
  }
  /// A close the bot took, once it sells.
  public static var selling: LocalizedStringResource {
    LocalizedStringResource("kit.card.selling", defaultValue: "Selling at market", bundle: L10n.bundle)
  }
  /// A stop the bot took.
  public static var finishing: LocalizedStringResource {
    LocalizedStringResource("kit.card.finishing", defaultValue: "The bot is finishing its orders", bundle: L10n.bundle)
  }
  /// A start whose checks run on the bot's host.
  public static var checking: LocalizedStringResource {
    LocalizedStringResource("kit.card.checking", defaultValue: "Checks before the start", bundle: L10n.bundle)
  }
  /// A start whose bot is up and not trading yet.
  public static var recovering: LocalizedStringResource {
    LocalizedStringResource("kit.card.recovering", defaultValue: "Reading positions at the broker", bundle: L10n.bundle)
  }
  /// Beside commands that rest because the bot is silent.
  public static var offWhileUntrusted: LocalizedStringResource {
    LocalizedStringResource("kit.card.offWhileUntrusted",
      defaultValue: "Commands are off while the status cannot be trusted.", bundle: L10n.bundle)
  }
  /// Under a card pressed without a network on `device`: the command never left it.
  public static func notSentOffline(_ device: ConnectionDevice) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.notSentOffline",
      defaultValue: "Not sent: this \(device.productName) has no network. Try again.", bundle: L10n.bundle)
  }
  /// Under a card whose send got no answer, while the bot is asked for its receipt.
  public static var checkingSend: LocalizedStringResource {
    LocalizedStringResource("kit.card.checkingSend", defaultValue: "No answer. Checking whether the bot got it.",
      bundle: L10n.bundle)
  }
  /// The same lines where no card says which command they are about: "Pause entries · No answer. …".
  public static func named(_ command: String, _ line: LocalizedStringResource) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.named", defaultValue: "\(command) · \(String(localized: line))", bundle: L10n.bundle)
  }
  /// Causes for the notes below.
  public static var noAnswer: LocalizedStringResource {
    LocalizedStringResource("kit.card.noAnswer", defaultValue: "the bot did not answer", bundle: L10n.bundle)
  }
  public static var noCause: LocalizedStringResource {
    LocalizedStringResource("kit.card.noCause", defaultValue: "no cause given", bundle: L10n.bundle)
  }
  public static var stoppedAgain: LocalizedStringResource {
    LocalizedStringResource("kit.card.stoppedAgain", defaultValue: "the bot stopped again", bundle: L10n.bundle)
  }
  /// Under a card whose command was not carried out; argument: the cause.
  public static func notPaused(_ cause: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.notPaused", defaultValue: "Not paused: \(cause)", bundle: L10n.bundle)
  }
  public static func notResumed(_ cause: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.notResumed", defaultValue: "Not resumed: \(cause)", bundle: L10n.bundle)
  }
  public static func notStopped(_ cause: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.notStopped", defaultValue: "Not stopped: \(cause)", bundle: L10n.bundle)
  }
  public static func notStarted(_ cause: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.notStarted", defaultValue: "Not started: \(cause)", bundle: L10n.bundle)
  }
  public static func notClosed(_ cause: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.notClosed", defaultValue: "Not closed: \(cause)", bundle: L10n.bundle)
  }
  public static func notDone(_ cause: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.card.notDone", defaultValue: "Not done: \(cause)", bundle: L10n.bundle)
  }
}

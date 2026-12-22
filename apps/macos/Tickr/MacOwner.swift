#if os(macOS)
import LocalAuthentication
import TickrDesign
import TickrKit

/// Touch ID or the Mac's password after a card's hold, before a command that lets the bot trade
/// real money again (`AppModel.needsOwner`): resuming entries or starting the bot while it trades
/// live. A failed or cancelled check sends nothing.
enum MacOwner {
  /// The check this Mac asks for, as a card names it ("… · then Touch ID").
  static var name: String {
    let context = LAContext()
    guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil),
      context.biometryType == .touchID
    else { return String(localized: CommandCardText.password) }
    return String(localized: CommandCardText.touchID)
  }

  /// Asks Touch ID or the password with `reason`; false when it is declined, cancelled or cannot
  /// be asked.
  static func confirm(_ reason: String) async -> Bool {
    await check(reason) == .confirmed
  }

  /// The same check, with why when it could not be asked or broke before the owner answered.
  static func check(_ reason: String) async -> OwnerCheck {
    let context = LAContext()
    do {
      return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) ? .confirmed : .declined
    } catch {
      return OwnerCheck(failure: error, check: name)
    }
  }

  /// Sets `model` to ask the owner where `AppModel.needsOwner` says so, by the status it shows;
  /// `ask` is the check itself (tests answer it).
  @MainActor static func protect(
    _ model: AppModel, name: String = name, ask: @escaping @MainActor (String) async -> Bool = { await confirm($0) }
  ) {
    model.ownerName = name
    model.ownerCheck = { [weak model] command, title in
      guard let model else { return false }
      guard AppModel.needsOwner(command, live: model.tradesLive) else { return true }
      return await ask(title)
    }
  }
}
#endif

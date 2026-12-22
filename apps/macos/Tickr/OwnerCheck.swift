import TickrDesign
import TickrKit

extension AppModel {
  /// Sets this model to ask the owner after a card's hold only where `needsOwner` says so, by the
  /// status it shows: Touch ID or the password on the Mac (`MacOwner`), Face ID or the passcode on
  /// the iPad (`RegularScreens`). `name` is the check as a card names it, `ask` the check itself,
  /// with the command's title as its reason. A failed or cancelled check sends nothing.
  func protect(name: String, ask: @escaping @MainActor (String) async -> Bool) {
    ownerName = name
    ownerCheck = { [weak self] command, title in
      guard let self else { return false }
      guard Self.needsOwner(command, live: tradesLive) else { return true }
      // The card says that it waits for the owner, not for the bot.
      desk.asking = command.map(CommandPress.command) ?? .start
      defer { desk.asking = nil }
      return await ask(title)
    }
  }
}

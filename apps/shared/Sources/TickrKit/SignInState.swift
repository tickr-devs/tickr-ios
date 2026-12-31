import Foundation
import Observation

/// The account signed in now, for what a device keeps per account (`Tour`'s mark).
public struct SignedInAccount: Equatable, Sendable {
  /// Nil when the sign-in was kept without one.
  let email: String?
  /// Which sign-in of this run it is: another one after a sign-out may be another account's.
  let signIn: Int
}

/// Whether this device is signed in with the bot, for the screens: the sign-in screen while it is
/// not, with why a kept sign-in ended (`SignInEnd`) and the account's email for "Signed in as".
/// One per app run (`Container.signInState`); the tokens themselves are `BotSession`'s.
@MainActor
@Observable
public final class SignInState {
  /// UserDefaults key of the signed-in account's email (shown in Settings; not a credential).
  static let emailKey = "signedInEmail"

  public private(set) var signedIn: Bool
  public private(set) var email: String?
  /// Why the last sign-in ended on its own; nil after signing out here or signing in.
  public private(set) var ended: SignInEnd?
  /// The account signed in now; nil while signed out.
  public var account: SignedInAccount? { signedIn ? SignedInAccount(email: email, signIn: signIn) : nil }
  /// Whether the app is on the bot's own address, which needs a sign-in. The app's delegate sets it
  /// false at launch on a development address or with the Simulator's token.
  @ObservationIgnored public var accountNeeded = true
  /// Whether nobody is signed in where a sign-in is needed, whatever the screens show (the demo day
  /// needs none): nothing of an account may then stay on or reach this device from outside the app.
  /// False while a kept sign-in cannot be read (`Keychain.hidesToken`).
  public var accountGone: Bool { accountNeeded && !signedIn && !hidden }
  /// A sign-in is kept but could not be read at launch.
  @ObservationIgnored private var hidden: Bool
  /// Counts this run's sign-ins (`SignedInAccount.signIn`).
  @ObservationIgnored private var signIn = 0
  @ObservationIgnored private let defaults: UserDefaults
  /// Clears what the app left outside itself for the account (the Lock Screen's live card,
  /// delivered notifications); set by the app's delegate at launch, nil in tests and previews.
  @ObservationIgnored private var clearTraces: (@MainActor () -> Void)?

  public init(signedIn: Bool, hidden: Bool = false, defaults: UserDefaults = .standard) {
    self.signedIn = signedIn
    self.hidden = hidden
    self.defaults = defaults
    email = signedIn ? defaults.string(forKey: Self.emailKey) : nil
  }

  /// `clear` runs whenever a sign-in ends, by the person or by the bot.
  public func clearsTraces(_ clear: @escaping @MainActor () -> Void) { clearTraces = clear }

  /// The bot gave this device its tokens (kept by `BotSession`) for the account `email`. The bot
  /// holds no push token of a new sign-in, so `PushRegistrar` sends them all again, and the live
  /// socket opens with the new tokens (also after one the bot had held).
  public func signedIn(email: String) {
    Container.shared.pushRegistrar().signedIn()
    let socket = Container.shared.liveSocket()
    Task { await socket.start() }
    signIn += 1
    self.email = email
    defaults.set(email, forKey: Self.emailKey)
    ended = nil
    hidden = false
    signedIn = true
  }

  /// Signed out here, on purpose.
  public func signedOut() {
    closeSocket()
    forgetEmail()
    ended = nil
    hidden = false
    signedIn = false
    clearTraces?()
  }

  /// The sign-in ended without the owner asking (`BotSession`).
  public func end(_ why: SignInEnd) {
    guard signedIn else { return }
    closeSocket()
    forgetEmail()
    ended = why
    signedIn = false
    clearTraces?()
  }

  /// The live socket of a sign-in that is gone closes and forgets what the bot pushed.
  private func closeSocket() {
    let socket = Container.shared.liveSocket()
    Task { await socket.reset() }
  }

  private func forgetEmail() {
    email = nil
    defaults.removeObject(forKey: Self.emailKey)
  }
}

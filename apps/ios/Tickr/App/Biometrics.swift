import LocalAuthentication
import TickrKit

/// Face ID (or the device passcode) before a command that lets the bot trade real money again.
enum Biometrics {
  /// The check this device asks for, as an action card names it ("… · then Face ID").
  static var name: String {
    let context = LAContext()
    guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else {
      return String(localized: CommandCardText.passcode)
    }
    switch context.biometryType {
    case .faceID: return String(localized: CommandCardText.faceID)
    case .touchID: return String(localized: CommandCardText.touchID)
    case .opticID: return String(localized: CommandCardText.opticID)
    default: return String(localized: CommandCardText.passcode)
    }
  }

  /// That check's symbol, on the tile of a card that asks for it.
  static var symbol: String {
    let context = LAContext()
    guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return passcodeSymbol }
    switch context.biometryType {
    case .faceID: return faceIDSymbol
    case .touchID: return touchIDSymbol
    case .opticID: return opticIDSymbol
    default: return passcodeSymbol
    }
  }

  /// The checks' symbols: Face ID.
  private static let faceIDSymbol = "faceid"
  /// Touch ID.
  private static let touchIDSymbol = "touchid"
  /// Optic ID.
  private static let opticIDSymbol = "opticid"
  /// The passcode.
  private static let passcodeSymbol = "lock.fill"

  enum Outcome: Equatable {
    case confirmed
    case declined
    /// The phone has no passcode, so the owner cannot be proven; the command is refused.
    case unavailable(String)
  }

  static func confirm(_ reason: String) async -> Outcome {
    let context = LAContext()
    var error: NSError?
    guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
      return .unavailable(error?.localizedDescription ?? String(localized: L10n.Connect.faceIDUnavailable))
    }
    do {
      return try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        ? .confirmed : .declined
    } catch {
      return .declined
    }
  }
}

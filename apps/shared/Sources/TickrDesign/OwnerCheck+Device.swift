import LocalAuthentication
import TickrKit

public extension OwnerCheck {
  /// What a check of the owner that threw `failure` means: their own no (they cancelled, or it was
  /// not them) says nothing more; anything else is the device's failure and says so, so the screen
  /// never goes back in silence. `check`: the check's name, "Face ID".
  init(failure: any Error, check: String) {
    switch (failure as? LAError)?.code {
    case .userCancel, .userFallback, .appCancel, .authenticationFailed: self = .declined
    default: self = .unavailable("\(check) code \((failure as NSError).code) \(failure.localizedDescription)")
    }
  }
}

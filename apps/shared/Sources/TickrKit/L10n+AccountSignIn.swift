import Foundation

/// Texts of the account sign-in's refusals that the sign-in service sends as codes only
/// (AccountSignIn).
extension L10n {
  /// Why a sign-in step failed: the sign-in service is at its limit of requests at once.
  static var accountBusy: LocalizedStringResource {
    LocalizedStringResource("kit.signIn.busy",
      defaultValue: "Sign-in is busy right now; try again in a moment", bundle: bundle)
  }
  /// Why a sign-in step failed: the app asked for a way in the sign-in service does not offer.
  static var accountNotOffered: LocalizedStringResource {
    LocalizedStringResource("kit.signIn.notOffered",
      defaultValue: "This way of signing in is not available; use your passkey or your password", bundle: bundle)
  }
}

import Foundation
import Observation

/// A recovery of the account someone started by email, as this signed-in device sees it, and its
/// cancel (boards PSU*RecoveryPush, PSU*RecoveryCancel): the bot's state (GET /signin/recovery),
/// Face ID or Touch ID over the bot's challenge, then the one-use token the bot releases goes to
/// the sign-in service, which cancels. The bot holds no credential for that service; the token
/// lives in memory for the one request.
@MainActor
@Observable
public final class AccountRecoveryCancel {
  public enum Outcome: Equatable, Sendable {
    /// The sign-in service cancelled the recovery.
    case cancelled
    /// No recovery is pending any more: cancelled elsewhere, replaced, or opened.
    case over
    /// The service refused the token, yet the bot still says pending: its copy lags a notice.
    case tryAgain
    /// Only a new sign-in on this device gives it a key the bot takes.
    case signInAgain
    /// The device has no Face ID or Touch ID set up, so it keeps no key.
    case noCheck
    /// The bot's refusal or the link's failure, in the person's language.
    case failed(String)
  }

  /// The pending recovery the sheet shows; nil when none was read.
  public private(set) var recovery: SigninRecoveryV1?
  /// The sheet shows while this is true; closing it sets it false.
  public var shows = false
  /// A cancel is under way: the sheet takes no other press.
  public private(set) var busy = false
  /// What the last cancel came to; nil before one.
  public private(set) var outcome: Outcome?
  /// The check this device asks for, as last seen.
  public private(set) var check: StepUpCheck?

  @ObservationIgnored @Injected(\.stepUpKeys) private var keys
  @ObservationIgnored @Injected(\.botSession) private var session
  /// The sign-in service the token goes to.
  @ObservationIgnored private let accounts: @MainActor () -> AccountSignIn

  public init(accounts: @escaping @MainActor () -> AccountSignIn) {
    self.accounts = accounts
  }

  /// Reads the account's recovery state, and shows the sheet when one is pending. A bot without
  /// the route, an unreachable one or an open sheet changes nothing: nothing is shown in vain.
  public func look(_ client: APIClient) async {
    guard !busy, !shows else { return }
    check = keys.check()
    guard let read = try? await client.accountRecovery(), read.pending else { return }
    recovery = read
    outcome = nil
    shows = true
  }

  /// Cancels the recovery the sheet shows: the bot's challenge, signed after Face ID or Touch ID
  /// with `reason`, gives the token; the sign-in service cancels with it. Sent once, never again by
  /// itself; a refused token reads the state again.
  public func cancel(_ client: APIClient, reason: String) async {
    guard !busy, recovery != nil else { return }
    busy = true
    defer { busy = false }
    outcome = nil
    do {
      guard let key = await session.stepUpKey() else {
        outcome = keys.check() == nil ? .noCheck : .signInAgain
        return
      }
      let challenge = try await client.recoveryChallenge().challenge
      let text = Data(APIClient.recoveryCancelText(challenge).utf8)
      let signature = try await keys.signature(of: text, by: key.stored, reason: reason)
      let token = try await client.recoveryCancel(challenge: challenge, signature: signature)
      try await accounts().cancelRecovery(token: token.cancel)
      outcome = .cancelled
    } catch StepUpError.declined {
      return
    } catch let error as AccountError where error.refusal == .recoveryRefused {
      await reread(client)
    } catch {
      outcome = Self.outcome(of: error, check: keys.check())
    }
  }

  /// After a refused token: the service refuses one also for a recovery that was replaced, so only
  /// a read that says nothing is pending ends it; a still-pending one is shown as it now stands,
  /// and a failed read is a failure, the command staying on the sheet.
  private func reread(_ client: APIClient) async {
    do {
      let read = try await client.accountRecovery()
      guard read.pending else { outcome = .over; return }
      recovery = read
      outcome = .tryAgain
    } catch {
      outcome = Self.outcome(of: error, check: keys.check())
    }
  }

  /// The sign-in ended (a recovery that opened signs every device out): the sheet closes and the
  /// next account starts from nothing.
  public func signedOut() {
    shows = false
    recovery = nil
    outcome = nil
  }

  /// A failed cancel's outcome: a bot with nothing pending, a key the bot or the chip no longer
  /// takes, or the cause in the person's language.
  static func outcome(of error: any Error, check: StepUpCheck?) -> Outcome {
    switch error {
    case APIError.refused(APIClient.conflictStatus, APIClient.conflictCode, _): return .over
    case APIError.refused(_, APIClient.stepUpNeeded, _), StepUpError.unusable:
      return check == nil ? .noCheck : .signInAgain
    case StepUpError.unavailable: return .failed(String(localized: LiveText.checkUnavailable))
    case let account as AccountError: return .failed(account.text)
    default: return .failed(ErrorText.cause(error))
    }
  }
}

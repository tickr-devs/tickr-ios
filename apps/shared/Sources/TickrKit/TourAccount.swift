import Foundation

/// The first-run tour's mark on the tickr.bot account (`OnboardingV1`): seen on one device, it does
/// not start on the account's others. The device's own mark (`Tour.seen`) stays and is enough
/// alone, so without an answer (a bot from before the mark, no account sign-in, no connection) the
/// tour shows once per device.
@MainActor
public enum TourAccount {
  /// Seconds the first start waits for the account's mark; the tour starts without it after them.
  public static let waitSeconds = 3.0

  /// The screens show for the first time after sign-in to the bot at `endpoint` (nil: none).
  /// Starts the tour, once the account's mark was read, unless this device or the account has seen
  /// it. True when it started or waits to start: what follows the tour waits for `Tour.endings`.
  public static func screensShown(
    _ endpoint: APIClient.Endpoint?, tour: Tour, waitSeconds: Double = TourAccount.waitSeconds
  ) -> Bool {
    guard !tour.seen, let client = client(endpoint) else {
      Task { await share(endpoint, tour: tour) }
      return tour.screensShown()
    }
    tour.hold(.account, true)
    guard tour.screensShown() else {
      tour.hold(.account, false)
      return false
    }
    let deadline = Task {
      try? await Task.sleep(for: .seconds(waitSeconds))
      if !Task.isCancelled { tour.hold(.account, false) }
    }
    let account = tour.account()
    Task {
      let marks = try? await client.onboarding()
      deadline.cancel()
      // Another account may have signed in since: the answer is not about it.
      if marks?.tourSeenAt != nil, tour.account() == account { tour.seenOnAccount() }
      tour.hold(.account, false)
    }
    return true
  }

  /// Gives the account its own mark from this device when it has none: after the tour ends, and at
  /// the next launch when that did not reach the bot. A tour seen here under another account, or
  /// under none, is not this account's.
  public static func share(_ endpoint: APIClient.Endpoint?, tour: Tour) async {
    guard tour.seenByAccount, let client = client(endpoint), let marks = try? await client.onboarding(),
      marks.tourSeenAt == nil, tour.seenByAccount else { return }
    _ = try? await client.markTourSeen()
  }

  /// The bot at `endpoint` when an account is signed in there: only an account has the mark.
  private static func client(_ endpoint: APIClient.Endpoint?) -> APIClient? {
    guard let endpoint, endpoint.signedIn, !DemoDay.isDemo(endpoint.baseURL) else { return nil }
    return Container.shared.apiClient(endpoint)
  }
}

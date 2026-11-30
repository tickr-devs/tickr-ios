import Foundation

/// The bot's own /status, still read while the first-run tour shows the demo day: an alarm there
/// (a position without a verified stop, the bot down) ends the tour at once, as it does when the
/// screens show the bot (`TourHold.botAlarm`). Its headline is the screens' own: a bot off by its
/// schedule (`BotRun`), whose status is stale all weekend, is calm, never an alarm. It only reads;
/// it sends nothing.
public enum TourWatch {
  /// Seconds before the next read until the bot gives its own poll_seconds, and the least wait.
  static let initialSeconds = 3.0
  static let leastSeconds = 1.0

  /// Reads the bot at `endpoint` until the task is cancelled (the tour ended), holding the tour
  /// while its headline is an alarm. Nothing to watch without a bot: no endpoint, or the demo day
  /// itself (the "Demo day" switch is on). A failed read changes nothing: an unreachable bot shows
  /// only once the tour ends and the screens read it again; push alerts still arrive meanwhile.
  @MainActor
  public static func watch(_ endpoint: APIClient.Endpoint?, tour: Tour) async {
    defer { tour.hold(.botAlarm, false) }
    guard let endpoint, !DemoDay.isDemo(endpoint.baseURL) else { return }
    let client = Container.shared.apiClient(endpoint)
    var wait = initialSeconds
    while !Task.isCancelled {
      if let response = try? await client.status(), !Task.isCancelled {
        let alarm = alarms(response)
        tour.hold(.botAlarm, alarm)
        wait = max(NSDecimalNumber(decimal: response.pollSeconds.value).doubleValue, leastSeconds)
      }
      try? await Task.sleep(for: .seconds(wait))
    }
  }

  /// Whether `response` is an alarm on the screens' headline, at the moment the bot served it. The
  /// run's start is unknown here, as on the screens, so the stale limit plays no part.
  static func alarms(_ response: StatusResponseV1) -> Bool {
    let now = response.servedAt.date
    let run = BotRun.make(response: response, staleSeconds: nil, runStartedAt: nil, now: now)
    return Headline.make(response: response, readFailed: false, run: run, now: now).severity == .alarm
  }
}

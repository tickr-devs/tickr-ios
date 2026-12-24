import Foundation

// The routes the apps watch on the live socket (`LiveSocket`). Each watch's path is built by the
// same request code as its read, so a read of a watched route always finds the watch's document.
extension APIClient {
  /// Watch names, one per kind of document (a screen shows one day at a time); a symbol's bars
  /// add the symbol (`barsPrefix`).
  static let statusWatch = "status"
  static let quotesWatch = "quotes"
  static let accountWatch = "account"
  static let pendingWatch = "pending"
  static let daysWatch = "days"
  static let dayWatch = "day"
  static let skippedWatch = "skipped"
  static let performanceWatch = "performance"
  static let flowWatch = "flow"
  static let watchingWatch = "watching"
  static let symbolsWatch = "symbols"
  static let moversWatch = "movers"
  static let eventsWatch = "events"
  static let jobsWatch = "jobs"
  static let systemWatch = "system"
  static let brokerWatch = "broker"
  static let brokerAccountsWatch = "broker-accounts"
  static let configWatch = "config"
  static let labReplayWatch = "lab-replay"
  static let barsPrefix = "bars:"
  static let chartLivePrefix = "chart-live:"

  /// A watch named `name` of the GET this client sends for `path` and `query`.
  func watch(_ name: String, _ path: String, query: [(String, String)] = []) -> LiveSocket.Watch {
    let url = request(path: path, query: query, body: nil).url ?? baseURL
    return LiveSocket.Watch(name: name, path: LiveSocket.route(of: url))
  }

  /// GET /status.
  public var statusWatch: LiveSocket.Watch { watch(Self.statusWatch, Self.statusPath) }
  /// GET /quotes.
  public var quotesWatch: LiveSocket.Watch { watch(Self.quotesWatch, Self.quotesPath) }
  /// GET /account.
  public var accountWatch: LiveSocket.Watch { watch(Self.accountWatch, Self.accountPath) }
  /// GET /commands/pending.
  public var pendingWatch: LiveSocket.Watch { watch(Self.pendingWatch, Self.pendingPath) }
  /// GET /jobs.
  public var jobsWatch: LiveSocket.Watch { watch(Self.jobsWatch, Self.jobsPath) }
  /// GET /system.
  public var systemWatch: LiveSocket.Watch { watch(Self.systemWatch, Self.systemPath) }
  /// GET /broker.
  public var brokerWatch: LiveSocket.Watch { watch(Self.brokerWatch, Self.brokerPath) }
  /// GET /broker-accounts.
  public var brokerAccountsWatch: LiveSocket.Watch { watch(Self.brokerAccountsWatch, Self.brokerAccountsPath) }
  /// GET /config.
  public var configWatch: LiveSocket.Watch { watch(Self.configWatch, Self.configPath) }
  /// GET /lab/replay.
  public var labReplayWatch: LiveSocket.Watch { watch(Self.labReplayWatch, Self.labReplayPath) }

  /// GET /days and GET /days/<day>: the recorded days and one day's trades.
  public func historyWatches(day: WireDate) -> [LiveSocket.Watch] {
    [watch(Self.daysWatch, Self.daysPath), watch(Self.dayWatch, "\(Self.daysPath)/\(day.text)")]
  }

  /// GET /skipped of `day`.
  public func skippedWatch(day: WireDate) -> LiveSocket.Watch { dayWatch(Self.skippedWatch, Self.skippedPath, day) }

  /// GET /performance from `from` to `to`.
  public func performanceWatch(from: WireDate, to: WireDate) -> LiveSocket.Watch {
    watch(Self.performanceWatch, Self.performancePath, query: [(Self.fromQuery, from.text), (Self.toQuery, to.text)])
  }

  /// The reads of a day's cards on the Mac: its flow, the symbols watched closely, every symbol,
  /// the fast movers and its events.
  public func flowWatches(day: WireDate) -> [LiveSocket.Watch] {
    [flowWatch(day: day), watchingWatch(day: day), symbolsWatch(day: day), moversWatch(day: day), eventsWatch(day: day)]
  }

  /// GET /flow of `day`.
  public func flowWatch(day: WireDate) -> LiveSocket.Watch { dayWatch(Self.flowWatch, Self.flowPath, day) }
  /// GET /watching of `day`.
  public func watchingWatch(day: WireDate) -> LiveSocket.Watch { dayWatch(Self.watchingWatch, Self.watchingPath, day) }
  /// GET /symbols of `day`.
  public func symbolsWatch(day: WireDate) -> LiveSocket.Watch { dayWatch(Self.symbolsWatch, Self.symbolsPath, day) }
  /// GET /movers of `day`.
  public func moversWatch(day: WireDate) -> LiveSocket.Watch { dayWatch(Self.moversWatch, Self.moversPath, day) }
  /// GET /events of `day`.
  public func eventsWatch(day: WireDate) -> LiveSocket.Watch { dayWatch(Self.eventsWatch, Self.eventsPath, day) }

  private func dayWatch(_ name: String, _ path: String, _ day: WireDate) -> LiveSocket.Watch {
    watch(name, path, query: [(Self.dateQuery, day.text)])
  }

  /// GET /bars of `symbol` on `day`.
  public func barsWatch(symbol: String, day: WireDate) -> LiveSocket.Watch {
    watch(Self.barsPrefix + symbol, Self.barsPath, query: [(Self.symbolQuery, symbol), (Self.dateQuery, day.text)])
  }

  /// GET /chart/live of `symbol`.
  public func chartLiveWatch(symbol: String) -> LiveSocket.Watch {
    watch(Self.chartLivePrefix + symbol, Self.chartLivePath, query: [(Self.symbolQuery, symbol)])
  }

  /// The live socket this client sends over, when it does (a signed-in client).
  public var liveSocket: LiveSocket? { transport as? LiveSocket }
}

extension LiveSocket {
  /// Run `read` now and again each time one of `watches()` changes on the socket, until the
  /// calling task is cancelled; `owner` names this follower's watches (a screen or a card group).
  /// `watches` is asked again after every read, so a set that depends on what was read (the open
  /// positions, the day shown) follows it.
  public func follow(
    _ owner: String, _ watches: @escaping @Sendable () async -> [Watch], read: @escaping @Sendable () async -> Void
  ) async {
    let changes = changes(owner: owner)
    watch(owner: owner, await watches())
    await read()
    watch(owner: owner, await watches())
    for await _ in changes {
      await read()
      watch(owner: owner, await watches())
    }
    watch(owner: owner, [])
  }
}

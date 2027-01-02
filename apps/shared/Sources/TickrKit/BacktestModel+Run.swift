import Foundation

extension BacktestModel {
  // MARK: The run

  /// Starts the rules on screen over the chosen days and follows them to the end, then reads what
  /// the part on screen shows.
  public func calculate() {
    guard let rules, let first, let last, let api, let source else { return }
    running?.cancel()
    forget()
    starting = true
    running = Task {
      defer { if !Task.isCancelled { starting = false } }
      do {
        let started = try await api().startBacktest(rules.rules, from: first, to: last)
        guard !Task.isCancelled, source == self.source else { return }
        run = started
        starting = false
        readDay()
        try await follow(started.key, first, last)
      } catch {
        guard !Task.isCancelled, source == self.source else { return }
        runFailure = ErrorText.describe(error) ?? runFailure
        // The day's stocks can be seen without a result.
        if run == nil { readDay() }
      }
    }
  }

  private func follow(_ key: String, _ first: WireDate, _ last: WireDate) async throws {
    while let run, run.state == .running {
      try await pause(Self.runSeconds)
      try Task.checkCancellation()
      guard let read = try await linked({ try await $0.backtestRun(key: key, from: first, to: last) }) else { continue }
      try Task.checkCancellation()
      self.run = read
      if let day, stocks?.counted != true, read.days.contains(where: { $0.day == day }) { readDay() }
    }
    guard run?.state == .done else { return }
    if part == .result { try await readResult(key, first, last) }
  }

  /// An answer, or nil when the link failed: the next read tries again.
  func linked<T: Sendable>(_ read: (APIClient) async throws -> T) async throws -> T? {
    guard let api else { return nil }
    do { return try await read(api()) } catch where ErrorText.isLinkFailure(error) { return nil }
  }

  /// Reads the result when its part is opened.
  func partChanged() {
    guard part == .result, let run, run.state == .done, trades == nil || compared.count < others.count else { return }
    running?.cancel()
    running = Task { try? await readResult(run.key, run.firstDay, run.lastDay) }
  }

  // MARK: The result

  /// The other sets that can be calculated.
  var others: [BacktestSetV1] { sets.filter { $0.id != setID && $0.rules != nil } }

  /// The run's trades, then the other sets over the same days one after another: the server
  /// calculates one at a time.
  private func readResult(_ key: String, _ first: WireDate, _ last: WireDate) async throws {
    try await readTrades(key, first, last)
    for other in others where compared[other.id] == nil {
      guard let rules = other.rules, let api else { return }
      // One that cannot be calculated now leaves its row without a figure.
      guard var found = try? await api().startBacktest(rules, from: first, to: last) else {
        try Task.checkCancellation()
        continue
      }
      while found.state == .running {
        try await pause(Self.runSeconds)
        let key = found.key
        if let read = try await linked({ try await $0.backtestRun(key: key, from: first, to: last) }) { found = read }
      }
      try Task.checkCancellation()
      if found.state == .done { compared[other.id] = found }
    }
  }

  private func readTrades(_ key: String, _ first: WireDate, _ last: WireDate) async throws {
    let limit = allTrades ? Self.mostTrades : Self.listedTrades
    let order = order
    let read = try await linked {
      try await $0.backtestTrades(key: key, from: first, to: last, order: order, limit: limit)
    }
    try Task.checkCancellation()
    if let read, order == self.order { trades = read }
  }

  public func list(_ order: BacktestOrder) {
    guard order != self.order else { return }
    self.order = order
    allTrades = false
    readTradesAgain()
  }

  public func listAllTrades() {
    guard !allTrades else { return }
    allTrades = true
    readTradesAgain()
  }

  private func readTradesAgain() {
    guard let run else { return }
    Task { try? await readTrades(run.key, run.firstDay, run.lastDay) }
  }
}

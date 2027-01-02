import Foundation

extension BacktestModel {
  // MARK: The run

  /// Starts the rules on screen over the chosen days and follows them to the end, then reads what
  /// the part on screen shows.
  public func calculate() {
    stopRun()
    forget()
    guard let question, let api, !away else { return }
    asked = question
    starting = true
    running = Task {
      do {
        let started = try await api().startBacktest(question.rules.rules, from: question.first, to: question.last)
        try Task.checkCancellation()
        run = started
        starting = false
        readDay()
        try await follow(started.key, question)
      } catch {
        guard !Task.isCancelled else { return }
        starting = false
        runFailure = ErrorText.describe(error)
        // The day's stocks can be seen without a result.
        if run == nil { readDay() }
      }
      running = nil
      readResult()
    }
  }

  private func follow(_ key: String, _ question: Question) async throws {
    while run?.state == .running {
      try await pause(Self.runSeconds)
      run = try await answer { try await $0.backtestRun(key: key, from: question.first, to: question.last) }
      if let day, isCounted(day), stocks?.key != key || stocks?.counted != true { readDay() }
    }
  }

  /// Reads the result when its part is opened.
  func partChanged() { readResult() }

  // MARK: The result

  /// The other sets that can be calculated.
  var others: [BacktestSetV1] { sets.filter { $0.id != setID && $0.rules != nil } }

  /// The trades of the finished run and the other sets over the same days, as far as they are not here.
  func readResult() {
    guard part == .result, !away, run?.state == .done else { return }
    if trades == nil { readTrades() }
    if others.contains(where: { compared[$0.id] == nil }) { compare() }
  }

  /// One set after another: the server calculates one at a time. One that cannot be calculated now
  /// leaves its row without a figure.
  private func compare() {
    guard let run else { return }
    comparing?.cancel()
    comparing = Task {
      for other in others where compared[other.id] == nil {
        let found = try? await result(of: other, from: run.firstDay, to: run.lastDay)
        guard !Task.isCancelled else { return }
        // Changed or deleted meanwhile: the figure is of other rules.
        if let found, sets.first(where: { $0.id == other.id })?.rules == other.rules { compared[other.id] = found }
      }
    }
  }

  private func result(of set: BacktestSetV1, from first: WireDate, to last: WireDate) async throws -> BacktestRunV1? {
    guard let rules = set.rules else { return nil }
    var found = try await answer { try await $0.startBacktest(rules, from: first, to: last) }
    while found.state == .running {
      try await pause(Self.runSeconds)
      let key = found.key
      found = try await answer { try await $0.backtestRun(key: key, from: first, to: last) }
    }
    return found.state == .done ? found : nil
  }

  /// One read of the trades at a time: the last one asked for is the one shown.
  private func readTrades() {
    guard let run, run.state == .done, !away else { return }
    readingTrades?.cancel()
    tradesFailure = nil
    let limit = allTrades ? Self.mostTrades : Self.listedTrades
    let order = order
    readingTrades = Task {
      do {
        trades = try await answer {
          try await $0.backtestTrades(key: run.key, from: run.firstDay, to: run.lastDay, order: order, limit: limit)
        }
      } catch {
        guard !Task.isCancelled else { return }
        trades = nil
        tradesFailure = ErrorText.describe(error)
      }
    }
  }

  public func list(_ order: BacktestOrder) {
    guard order != self.order else { return }
    self.order = order
    allTrades = false
    trades = nil
    readTrades()
  }

  public func listAllTrades() {
    guard !allTrades else { return }
    allTrades = true
    readTrades()
  }

  /// Reads the trades again after a failure.
  public func readTradesAgain() { readTrades() }
}

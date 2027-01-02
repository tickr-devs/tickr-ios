import Foundation

extension BacktestModel {
  /// Statuses by which the bot says that a change cannot be saved as it is: the rules are refused, the
  /// set is gone, or it was changed on another device. After any other failure the change stays.
  static let refusals: Set<Int> = [400, 404, 409]

  // MARK: Sets of rules

  public var set: BacktestSetV1? { catalog?.sets.first { $0.id == setID } }
  public var sets: [BacktestSetV1] { catalog?.sets ?? [] }

  /// Shows another set; a change of the one left is saved first, and stays on screen when it cannot be.
  public func choose(set id: String) {
    guard id != setID else { return }
    guard unsaved || writing != nil else { return show(set: id) }
    Task {
      if await keep() { show(set: id) } else { refresh() }
    }
  }

  private func show(set id: String) {
    if let chosen = sets.first(where: { $0.id == id }), let kept = chosen.rules {
      setID = id
      savedAt = chosen.savedAt
      rules = BacktestRules(kept)
      before = nil
      saveFailure = nil
    }
    refresh()
  }

  /// Changes the rules on screen. A built-in set stays as it is: its copy takes the change.
  public func change(_ changed: BacktestRules) {
    guard let rules, changed != rules, set != nil else { return }
    if !unsaved { before = run?.state == .done ? run?.summary.netUsd : nil }
    self.rules = changed
    saveFailure = nil
    unsaved = true
    edits += 1
    stopRun()
    settling?.cancel()
    settling = Task {
      try? await pause(Self.settleSeconds)
      if !Task.isCancelled { saveAgain() }
    }
  }

  /// Saves the change on screen and calculates it, also after a save that failed.
  public func saveAgain() {
    Task {
      await keep()
      refresh()
    }
  }

  // MARK: Writes

  /// Runs `write` after every write before it, and to its end: each builds on what the one before
  /// left. Nil when it failed, or without running it when another bot was opened meanwhile.
  private func queued<T: Sendable>(_ write: @escaping @MainActor () async -> T?) async -> T? {
    let visit = visit
    let before = writing
    let task = Task {
      await before?.value
      return visit == self.visit ? await write() : nil
    }
    let last = Task { _ = await task.value }
    writing = last
    let done = await task.value
    if writing == last { writing = nil }
    return visit == self.visit ? done : nil
  }

  /// Saves the change on screen; true when none is left and none was refused.
  @discardableResult
  func keep() async -> Bool {
    settling?.cancel()
    let lost = lost
    let saved = await queued { await self.saveChanges() }
    return saved == true && !unsaved && lost == self.lost
  }

  private func saveChanges() async -> Bool {
    while unsaved {
      let edit = edits
      guard let draft = changeDraft(), let read = await send(draft, refused: { takeBack() }) else { return false }
      if draft.replaces == nil, let new = read.sets.last(where: { $0.title == draft.title }) {
        setID = new.id
        copied = new.title
      }
      savedAt = set?.savedAt
      if edit == edits { unsaved = false }
    }
    return true
  }

  /// The rules on screen as they are saved: in their own set, or as a copy of a built-in one.
  private func changeDraft() -> BacktestSetDraft? {
    guard let set, let rules else { return nil }
    guard !set.builtIn, let savedAt else {
      return BacktestSetDraft(title: freeTitle(BacktestText.copyTitle(set.title)), about: BacktestText.copyAbout,
        fromAi: set.fromAi, rules: rules.rules)
    }
    return BacktestSetDraft(title: set.title, about: set.about, fromAi: set.fromAi, rules: rules.rules,
      replaces: .init(id: set.id, savedAt: savedAt))
  }

  /// `title`, with a number after it while another set has it.
  private func freeTitle(_ title: String) -> String {
    let taken = Set(sets.map(\.title))
    guard taken.contains(title) else { return title }
    return (Self.secondCopy...taken.count + Self.secondCopy).lazy.map { "\(title) \($0)" }
      .first { !taken.contains($0) } ?? title
  }

  private func send(_ draft: BacktestSetDraft, refused: () -> Void = {}) async -> BacktestV1? {
    await sent({ try await $0.saveBacktestSet(draft) }, refused: refused)
  }

  /// Writes; after a refusal the sets are read again.
  private func sent(
    _ write: (APIClient) async throws -> BacktestV1, refused: () -> Void = {}
  ) async -> BacktestV1? {
    guard let api else { return nil }
    let visit = visit
    do {
      let read = try await write(api())
      guard visit == self.visit else { return nil }
      take(read)
      saveFailure = nil
      return read
    } catch {
      guard visit == self.visit else { return nil }
      saveFailure = ErrorText.describe(error)
      if case .refused(let status, _, _) = error as? APIError, Self.refusals.contains(status) {
        refused()
        await readCatalog()
      }
      return nil
    }
  }

  /// Shows the set as the bot has it in place of a change the bot refused.
  private func takeBack() {
    dropChange()
    if let kept = set?.rules { rules = BacktestRules(kept) }
  }

  /// Gives up the change on screen.
  func dropChange() {
    settling?.cancel()
    lost += 1
    unsaved = false
    before = nil
  }

  /// A copy of the rules on screen as a new set; true once it is saved and shown.
  @discardableResult
  public func copy() async -> Bool {
    guard let set, let rules else { return false }
    if set.builtIn, unsaved {
      // Saving the change makes the copy.
      let kept = await keep()
      refresh()
      return kept
    }
    return await add(title: BacktestText.copyTitle(set.title), about: BacktestText.copyAbout, fromAi: set.fromAi, rules: rules)
  }

  /// Saves `rules` as a new set and shows it, after the change on screen was saved.
  @discardableResult
  public func add(title: String, about: String, fromAi: Bool, rules: BacktestRules) async -> Bool {
    defer { refresh() }
    guard await keep() else { return false }
    let added = await queued { () -> String? in
      let title = self.freeTitle(title)
      let draft = BacktestSetDraft(title: title, about: about, fromAi: fromAi, rules: rules.rules)
      return await self.send(draft)?.sets.last { $0.title == title }?.id
    }
    // A change made meanwhile is saved in the set it was made in.
    guard let added, await keep() else { return false }
    show(set: added)
    return true
  }

  /// Names the chosen saved set; true once the bot has it.
  public func rename(_ title: String) async -> Bool {
    defer { refresh() }
    let id = setID
    guard await keep() else { return false }
    return await queued {
      guard let set = self.set, set.id == id, !set.builtIn, let rules = set.rules, let at = set.savedAt else { return nil }
      let draft = BacktestSetDraft(title: title, about: set.about, fromAi: set.fromAi, rules: rules,
        replaces: .init(id: set.id, savedAt: at))
      guard await self.send(draft) != nil else { return nil }
      // A change made meanwhile goes over the renamed set.
      self.savedAt = self.set?.savedAt
      return true
    } ?? false
  }

  /// Deletes the chosen saved set, with a change of it, and shows the first one.
  public func delete() async {
    guard let set, !set.builtIn else { return }
    settling?.cancel()
    let id = set.id
    _ = await queued { self.setID == id ? await self.sent { try await $0.deleteBacktestSet(id: id) } : nil }
    if unsaved { saveAgain() } else { refresh() }
  }
}

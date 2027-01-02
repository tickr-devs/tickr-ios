import Foundation

extension BacktestModel {
  // MARK: Sets of rules

  public var set: BacktestSetV1? { catalog?.sets.first { $0.id == setID } }
  public var sets: [BacktestSetV1] { catalog?.sets ?? [] }

  /// Shows another set; a change of the one left is saved first, and stays on screen when it cannot be.
  public func choose(set id: String) {
    guard id != setID else { return }
    guard unsaved || saving != nil else { return show(set: id) }
    Task {
      await keep()
      if !unsaved { show(set: id) }
    }
  }

  private func show(set id: String) {
    guard let kept = catalog?.sets.first(where: { $0.id == id })?.rules else { return }
    setID = id
    rules = BacktestRules(kept)
    before = nil
    saveFailure = nil
    calculate()
  }

  /// Changes the rules on screen. A built-in set stays as it is: its copy takes the change.
  public func change(_ changed: BacktestRules) {
    guard let rules, changed != rules, set != nil else { return }
    if !unsaved { before = run?.state == .done ? run?.summary.netUsd : nil }
    self.rules = changed
    saveFailure = nil
    unsaved = true
    edits += 1
    running?.cancel()
    starting = false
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
      if !unsaved, saveFailure == nil { calculate() }
    }
  }

  /// Saves the change on screen, one save at a time.
  func keep() async {
    settling?.cancel()
    let task = saving ?? Task {
      await saveChanges()
      saving = nil
    }
    saving = task
    await task.value
  }

  private func saveChanges() async {
    while unsaved {
      let edit = edits
      guard let draft = draft(), let read = await send(draft) else { return }
      if draft.replaces == nil, let new = read.sets.last(where: { $0.title == draft.title }) {
        setID = new.id
        copied = new.title
      }
      if edit == edits { unsaved = false }
    }
  }

  /// The rules on screen as they are saved: in their own set, or as a copy of a built-in one.
  private func draft(title: String? = nil) -> BacktestSetDraft? {
    guard let set, let rules else { return nil }
    guard !set.builtIn, let savedAt = set.savedAt else {
      return BacktestSetDraft(title: freeTitle(BacktestText.copyTitle(set.title)), about: BacktestText.copyAbout,
        fromAi: set.fromAi, rules: rules.rules)
    }
    return BacktestSetDraft(title: title ?? set.title, about: set.about, fromAi: set.fromAi, rules: rules.rules,
      replaces: .init(id: set.id, savedAt: savedAt))
  }

  /// `title`, with a number after it while another set has it.
  private func freeTitle(_ title: String) -> String {
    let taken = Set(sets.map(\.title))
    guard taken.contains(title) else { return title }
    return (Self.secondCopy...taken.count + Self.secondCopy).lazy.map { "\(title) \($0)" }
      .first { !taken.contains($0) } ?? title
  }

  /// Saves; after a refusal the set is shown as the bot has it.
  private func send(_ draft: BacktestSetDraft) async -> BacktestV1? {
    guard let api, let source else { return nil }
    do {
      let read = try await api().saveBacktestSet(draft)
      guard source == self.source else { return nil }
      catalog = read
      saveFailure = nil
      return read
    } catch {
      guard source == self.source else { return nil }
      saveFailure = ErrorText.describe(error) ?? saveFailure
      if case APIError.refused = error { await readAgain() }
      return nil
    }
  }

  /// The set changed elsewhere, is gone, or its new rules were refused.
  private func readAgain() async {
    unsaved = false
    await readCatalog()
    calculate()
  }

  /// A copy of the rules on screen as a new set; true once it is saved and shown.
  @discardableResult
  public func copy() async -> Bool {
    guard let set, let rules else { return false }
    return await add(title: BacktestText.copyTitle(set.title), about: BacktestText.copyAbout, fromAi: set.fromAi, rules: rules)
  }

  /// Saves `rules` as a new set and shows it.
  @discardableResult
  public func add(title: String, about: String, fromAi: Bool, rules: BacktestRules) async -> Bool {
    await keep()
    let title = freeTitle(title)
    let draft = BacktestSetDraft(title: title, about: about, fromAi: fromAi, rules: rules.rules)
    guard !unsaved, let new = await send(draft)?.sets.last(where: { $0.title == title }) else { return false }
    show(set: new.id)
    return true
  }

  /// Names the chosen saved set; true once the bot has it.
  public func rename(_ title: String) async -> Bool {
    let changed = unsaved
    await keep()
    guard !unsaved, let set, !set.builtIn, let draft = draft(title: title) else { return false }
    let done = await send(draft) != nil
    if changed, done { calculate() }
    return done
  }

  /// Deletes the chosen saved set and shows the first one.
  public func delete() async {
    settling?.cancel()
    await saving?.value
    guard let set, !set.builtIn, let api, let source else { return }
    do {
      let read = try await api().deleteBacktestSet(id: set.id)
      guard source == self.source else { return }
      unsaved = false
      setID = nil
      before = nil
      saveFailure = nil
      take(read)
      calculate()
    } catch {
      guard source == self.source else { return }
      saveFailure = ErrorText.describe(error) ?? saveFailure
    }
  }
}

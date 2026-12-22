import Foundation
import Observation

/// The device's answer to "is this the owner" (Face ID, Touch ID, the passcode or password).
public enum OwnerCheck: Hashable, Sendable {
  case confirmed
  /// Declined or cancelled: nothing is sent and nothing more is said.
  case declined
  /// The device cannot ask (no passcode is set); why, in words.
  case unavailable(String)
}

/// The trading rules read from the bot and the owner's change on its way: the logic of the
/// "Trading rules" screens, one for every app. One change at a time, sent once; after it, and
/// after a failure, the rules are read again, so the screen shows what the bot holds.
@MainActor
@Observable
public final class TradingRulesStore {
  /// Where the owner's change stands: none, sent, or done (its card shows the check).
  public enum Phase: Hashable, Sendable {
    case ready, sending, done
  }

  /// The rules as last read; nil before the first read and after a failure that says they cannot
  /// be used. A lost link keeps them, with `readAt`.
  public private(set) var rules: TradingRules?
  /// When `rules` was read.
  public private(set) var readAt: Date?
  /// Why the rules could not be read, if they could not.
  public private(set) var readError: String?
  /// False once the bot said it has no such settings (an older bot, a recorded day).
  public private(set) var served = true
  /// Why the last change did not happen, in words; cleared by the next one.
  public private(set) var changeError: String?
  public private(set) var phase = Phase.ready
  /// The rules the last change moved, for one flash of their rows, and a count that tells two
  /// changes of the same rule apart.
  public private(set) var changed: Set<TradingRule> = []
  public private(set) var changeCount = 0
  /// Bumped by `clear()`, so an answer from the old address is dropped.
  @ObservationIgnored private var generation = 0
  /// Bumped by each change sent, so a read that crossed it never puts older rules back.
  @ObservationIgnored private var changes = 0

  public init() {}

  /// Forget everything read, as when the app's address changes.
  public func clear() {
    generation += 1
    rules = nil
    readAt = nil
    readError = nil
    served = true
    changeError = nil
    phase = .ready
    changed = []
  }

  /// Read the rules.
  public func refresh(_ client: APIClient) async {
    let asked = generation
    let sentBefore = changes
    do {
      async let schema = client.settingsSchema()
      async let values = client.settingsValues()
      async let history = client.settingsHistory()
      let read = try await TradingRules(schema: schema, values: values, history: history)
      guard asked == generation, sentBefore == changes else { return }
      rules = read
      readAt = .now
      readError = nil
      served = true
    } catch is CancellationError {
      return
    } catch {
      guard asked == generation else { return }
      if case .notServed = error as? APIError { served = false }
      if !ErrorText.isLinkFailure(error) { rules = nil }
      readError = ErrorText.describe(error) ?? readError
    }
  }

  /// Set `rule` to `value`. `confirm` asks the owner (Face ID, Touch ID, passcode) and is called
  /// only for a change that needs it; without a yes nothing is sent. True once the bot took the change.
  public func set(
    _ rule: TradingRule, to value: RuleValue, client: APIClient, confirm: () async -> OwnerCheck
  ) async -> Bool {
    guard let rules, phase == .ready else { return false }
    let effect = rules.effect(rule, value)
    guard effect != .same else { return false }
    return await send([rule], needsOwner: effect.needsOwner, client: client, confirm: confirm) {
      try await $0.applySettings(rules.drafts(rule, value), base: rules.base, confirmed: $1)
    }
  }

  /// Cancel the change of `rule` that waits: the present value stays. It never loosens anything,
  /// so nothing is asked.
  public func cancelWaiting(_ rule: TradingRule, client: APIClient) async -> Bool {
    guard let rules, phase == .ready, rules.waitingValue(rule) != nil, let present = rules.value(rule) else { return false }
    return await send([rule], needsOwner: false, client: client, confirm: { .confirmed }, request: {
      try await $0.applySettings(rules.drafts(rule, present), base: rules.base, confirmed: $1)
    })
  }

  /// Put the rules back as `plan` says, asking the owner as `set` does.
  public func putBack(_ plan: PutBackPlan, client: APIClient, confirm: () async -> OwnerCheck) async -> Bool {
    guard let rules, phase == .ready else { return false }
    return await send(Set(plan.lines.map(\.rule)), needsOwner: plan.effect.needsOwner, client: client, confirm: confirm) {
      try await $0.rollbackSettings(to: plan.version, base: rules.base, confirmed: $1)
    }
  }

  /// The sheet of a finished change closed: ready for the next one.
  public func settle() {
    if phase == .done { phase = .ready }
    changeError = nil
  }

  private func send(
    _ moved: Set<TradingRule>, needsOwner: Bool, client: APIClient, confirm: () async -> OwnerCheck,
    request: (APIClient, Bool) async throws -> SettingsAppliedV1
  ) async -> Bool {
    let asked = generation
    phase = .sending
    changeError = nil
    let owner = needsOwner ? await confirm() : .confirmed
    guard asked == generation else { return false }
    guard owner == .confirmed else {
      phase = .ready
      if case .unavailable(let why) = owner { changeError = why }
      return false
    }
    changes += 1
    do {
      _ = try await request(client, needsOwner)
      guard asked == generation else { return false }
      await refresh(client)
      guard asked == generation else { return false }
      phase = .done
      changed = moved
      changeCount += 1
      return true
    } catch {
      guard asked == generation else { return false }
      changeError = ErrorText.cause(error)
      await refresh(client)
      if asked == generation { phase = .ready }
      return false
    }
  }
}

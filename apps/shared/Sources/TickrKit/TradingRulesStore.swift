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
  /// The account document as last read with these rules (`keep`), for its dollars in force, shown
  /// with `readAt` while the bot is out of reach; nil before, and after a change until it is read again.
  public private(set) var account: AccountV1?
  /// Why the rules could not be read, if they could not.
  public private(set) var readError: String?
  /// False once the bot said it has no such settings (an older bot, a recorded day).
  public private(set) var served = true
  /// What went wrong with the last change, as a whole sentence: it was refused, it never
  /// left the device, its answer was lost, or the rules could not be read after it; cleared by the next one.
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
    account = nil
    readAt = nil
    readError = nil
    served = true
    changeError = nil
    phase = .ready
    changed = []
  }

  /// The account document was read: its dollars in force are kept for when the link is lost.
  public func keep(_ read: AccountV1) { account = read }

  /// Read the rules; true once they are read.
  @discardableResult public func refresh(_ client: APIClient) async -> Bool {
    let asked = generation
    let sentBefore = changes
    do {
      async let schema = client.settingsSchema()
      async let values = client.settingsValues()
      async let history = client.settingsHistory()
      let read = try await TradingRules(schema: schema, values: values, history: history)
      guard asked == generation, sentBefore == changes else { return false }
      rules = read
      readAt = .now
      readError = nil
      served = true
      return true
    } catch is CancellationError {
      return false
    } catch {
      guard asked == generation else { return false }
      if case .notServed = error as? APIError { served = false }
      if !ErrorText.isLinkFailure(error) { rules = nil }
      readError = ErrorText.describe(error) ?? readError
      return false
    }
  }

  /// Set `rule` to `value`. `confirm` asks the owner (Face ID, Touch ID, passcode) and is called
  /// only for a change that needs it; without a yes nothing is sent. True once the bot took the
  /// change and the rules were read again.
  public func set(
    _ rule: TradingRule, to value: RuleValue, client: APIClient, confirm: () async -> OwnerCheck
  ) async -> Bool {
    guard let rules, phase == .ready, rules.offers(rule) else { return false }
    let effect = rules.effect(rule, value)
    guard effect != .same else { return false }
    let drafts = rules.drafts(rule, value)
    let sent = Sent(rules: [rule], drafts: drafts, needsOwner: effect.needsOwner)
    return await send(sent, client: client, confirm: confirm) {
      try await $0.applySettings(drafts, base: rules.base, confirmed: $1)
    }
  }

  /// Cancel the change of `rule` that waits: the present value stays. It never loosens anything,
  /// so nothing is asked.
  public func cancelWaiting(_ rule: TradingRule, client: APIClient) async -> Bool {
    guard let rules, phase == .ready, rules.waitingValue(rule) != nil, let present = rules.value(rule) else { return false }
    let drafts = rules.drafts(rule, present)
    let sent = Sent(rules: [rule], drafts: drafts, needsOwner: false)
    return await send(sent, client: client, confirm: { .confirmed }, request: {
      try await $0.applySettings(drafts, base: rules.base, confirmed: $1)
    })
  }

  /// Put the rules back as `plan` says, asking the owner as `set` does.
  public func putBack(_ plan: PutBackPlan, client: APIClient, confirm: () async -> OwnerCheck) async -> Bool {
    guard let rules, phase == .ready else { return false }
    let drafts = plan.lines.flatMap { rules.drafts($0.rule, $0.then) }
    let sent = Sent(rules: Set(plan.lines.map(\.rule)), drafts: drafts, needsOwner: plan.effect.needsOwner)
    return await send(sent, client: client, confirm: confirm) {
      try await $0.rollbackSettings(to: plan.version, base: rules.base, confirmed: $1)
    }
  }

  /// The sheet of a finished change closed: ready for the next one.
  public func settle() {
    if phase == .done { phase = .ready }
    changeError = nil
  }

  /// One change on its way: the rules it moves, the settings it writes and whether it asks the owner.
  private struct Sent {
    let rules: Set<TradingRule>
    let drafts: [SettingDraft]
    let needsOwner: Bool
  }

  /// Sends one change and reads the rules again. An answer that was lost is settled by that read:
  /// the bot holding its settings took the change; otherwise its outcome stays unknown and is said so.
  /// Nothing is ever sent twice.
  private func send(
    _ sent: Sent, client: APIClient, confirm: () async -> OwnerCheck,
    request: (APIClient, Bool) async throws -> SettingsAppliedV1
  ) async -> Bool {
    let asked = generation
    phase = .sending
    changeError = nil
    let owner = sent.needsOwner ? await confirm() : .confirmed
    guard asked == generation else { return false }
    guard owner == .confirmed else {
      phase = .ready
      if case .unavailable(let why) = owner { changeError = String(localized: TradingRulesText.notChanged(why)) }
      return false
    }
    changes += 1
    account = nil
    var outcome = CommandSendOutcome?.none
    do {
      _ = try await request(client, sent.needsOwner)
    } catch {
      outcome = CommandSend.outcome(of: error)
    }
    guard asked == generation else { return false }
    let read = await refresh(client)
    guard asked == generation else { return false }
    if let failure = failure(of: sent, outcome, read: read) {
      changeError = String(localized: failure)
      phase = .ready
      return false
    }
    phase = .done
    changed = sent.rules
    changeCount += 1
    return true
  }

  /// What to tell the owner of a change that is not both taken and read again; `outcome` nil when
  /// the bot answered that it took it.
  private func failure(of sent: Sent, _ outcome: CommandSendOutcome?, read: Bool) -> LocalizedStringResource? {
    switch outcome {
    case .refused(let cause): return TradingRulesText.notChanged(cause)
    case .neverLeft: return TradingRulesText.notSentOffline
    case .unknown:
      if read, rules?.holds(sent.drafts) == true { return nil }
      return TradingRulesText.answerLost
    case .queued, nil: return read ? nil : TradingRulesText.savedUnread
    }
  }
}

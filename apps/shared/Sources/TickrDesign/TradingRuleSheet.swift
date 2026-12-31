import SwiftUI
import TickrKit

/// One rule's sheet (mockup PRules): what the rule does, its change that waits with a way to cancel
/// it, its switch, its figure between − and +, what the new value means, and the card held to set
/// it. It closes itself once the change is saved.
struct TradingRuleSheet: View {
  let rule: TradingRule
  let store: TradingRulesStore
  let hours: SessionTimesV1?
  let account: AccountV1?
  let reachable: Bool
  let owner: OwnerCheckLook
  let actions: TradingRulesActions
  let close: @MainActor () -> Void

  /// The value being chosen. The amount stays while the rule is off, for turning it on again.
  @State private var amount: Decimal
  @State private var isOn: Bool
  /// The same of the share of the account, for a rule that has one.
  @State private var share: Decimal
  @State private var sharesAccount: Bool
  /// Each figure on screen is the value the card would send (`RuleFigureField`).
  @State private var amountSettled = true
  @State private var shareSettled = true
  /// What the change sent means, kept on screen while the rules are read again under it.
  @State private var sent: RuleEffect?

  init(
    rule: TradingRule, store: TradingRulesStore, hours: SessionTimesV1?, account: AccountV1?,
    reachable: Bool, owner: OwnerCheckLook, actions: TradingRulesActions, close: @escaping @MainActor () -> Void
  ) {
    self.rule = rule
    self.store = store
    self.hours = hours
    self.account = account
    self.reachable = reachable
    self.owner = owner
    self.actions = actions
    self.close = close
    let present = store.rules?.value(rule)
    _amount = State(initialValue: store.rules?.startingAmount(rule) ?? 0)
    _isOn = State(initialValue: present?.isOn ?? false)
    _share = State(initialValue: store.rules?.startingShare(rule) ?? 0)
    _sharesAccount = State(initialValue: present?.share.map { $0 != 0 } ?? false)
  }

  var body: some View {
    ChoicePanel(title: rule.title, popover: false, close: close, closes: store.phase != .sending) {
      VStack(alignment: .leading, spacing: Tokens.Space.l) {
        if let rules = store.rules, let present = rules.value(rule) {
          editor(rules, present)
        } else {
          ReadFailureNote(TradingRulesText.readFailed, detail: store.changeError ?? store.readError, standsAlone: true)
        }
      }
    }
    // Saved: the card shows it for a moment, then the sheet goes.
    .task(id: store.phase) {
      guard store.phase == .done else { return }
      try? await Task.sleep(for: .seconds(Tokens.Hold.doneSeconds))
      if !Task.isCancelled { close() }
    }
  }

  @ViewBuilder private func editor(_ rules: TradingRules, _ present: RuleValue) -> some View {
    let effect = sent ?? rules.effect(rule, value)
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(rule.note(most: rules.most(rule)))
      if let span = rule.span(hours) { Text(span) }
    }
    .font(Tokens.Typography.callout)
    .foregroundStyle(Palette.textTertiary)
    .fixedSize(horizontal: false, vertical: true)
    if let waiting = rules.waitingValue(rule) {
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        WarningBanner(TradingRulesText.waitsFor(RuleWords.opening(rule.words(waiting)), RuleWords.moment(rules.nextDay)),
          detail: rule.unit == nil ? TradingRulesText.startsNote : TradingRulesText.limitStartsNote,
          systemImage: RuleSymbol.waits)
        Button { Task { _ = await actions.cancelWaiting(rule) } } label: {
          Text(TradingRulesText.cancelWaiting).frame(maxWidth: .infinity)
        }
        .buttonStyle(.action(.secondary))
        .disabled(!reachable || store.phase != .ready)
        .accessibilityIdentifier(Self.cancelID)
      }
    }
    if rule.hasSwitch {
      SwitchRow(rule.switchTitle, isOn: Binding(get: { isOn }, set: { turn($0, rules) }))
        .disabled(store.phase != .ready)
    }
    if rule.unit != nil { amountField(rules, present) }
    if let share = present.share { shareEditor(rules, share) }
    WarningBanner(effect.title(rule, from: rules.nextDay), detail: effect.note(rule, check: owner.name),
      systemImage: effect.symbol, tone: effect.tone)
      .animation(Tokens.Motion.quick, value: effect)
    if let error = store.changeError {
      InfoCaption(verbatim: error, systemImage: Symbols.failure, tone: .warning)
    }
    ActionCard(Text(command(effect)), done: Text(TradingRulesText.saved),
      consequence: Text(effect.title(rule, from: rules.nextDay)),
      symbol: effect.needsOwner ? owner.symbol : RuleSymbol.set, tone: effect.tone,
      press: .hold(seconds: Tokens.Hold.ruleSeconds), phase: store.phase.card) {
      send(effect)
    }
    // The banner above says what the change does.
    .commandLineBeside()
    .commandOff(store.phase == .ready && (effect == .same || !reachable || !settled), reachable ? nil : .noLink)
    .accessibilityIdentifier(Self.setID)
  }

  /// The hold card's accessibility identifier, for the UI tests.
  static let setID = "tradingRules.set"
  /// The same of the button that cancels a waiting change.
  static let cancelID = "tradingRules.cancelWaiting"

  /// The rule's own figure, with the present value under it and, for the two rules that multiply
  /// into it, what all open trades may lose together.
  private func amountField(_ rules: TradingRules, _ present: RuleValue) -> some View {
    var facts = [present.isOn ? now(rule.words(RuleValue(amount: present.amount))) : nowOff]
    if let risk = rules.openRisk(rule, at: amount) {
      facts.append(String(localized: TradingRulesText.openRisk(Money.wholeUSD(risk))))
    }
    return RuleFigureField(rule: rule, figure: .amount, rules: rules, line: facts, isOn: isOn, amount: $amount,
      settled: $amountSettled)
      .disabled(!isOn || store.phase != .ready)
  }

  /// The share of the account: its switch, then its figure, the present one and the dollars both
  /// limits come to now. A share being edited has no dollars yet: only the bot works them out.
  @ViewBuilder private func shareEditor(_ rules: TradingRules, _ present: Decimal) -> some View {
    Divider().overlay(Palette.separator)
    SwitchRow(TradingRulesText.useShare, detail: TradingRulesText.useShareNote, isOn: $sharesAccount)
      .disabled(store.phase != .ready)
      // The switch takes the field away or brings a new one: digits half typed in the old one are gone.
      .onChange(of: sharesAccount) { shareSettled = true }
      .accessibilityIdentifier(Self.shareID)
    if sharesAccount {
      let facts = [present == 0 ? nowOff : now(Percent.set(present)), rules.inForceWords(rule, account)]
      RuleFigureField(rule: rule, figure: .share, rules: rules, line: facts.compactMap { $0 }, isOn: true,
        amount: $share, settled: $shareSettled)
        .disabled(store.phase != .ready)
    }
  }

  /// The share's switch, for the UI tests.
  static let shareID = "tradingRules.useShare"

  private func now(_ value: String) -> String { String(localized: TradingRulesText.now(value)) }
  private var nowOff: String { String(localized: TradingRulesText.nowOff) }

  private var value: RuleValue {
    RuleValue(amount: rule.unit == nil ? nil : amount, isOn: isOn, share: chosenShare)
  }

  /// The share the card would send, 0 when it is off; nil for a rule without one.
  private var chosenShare: Decimal? {
    store.rules?.offersShare(rule) == true ? (sharesAccount ? share : 0) : nil
  }

  /// False while the digits being typed in a figure on screen are none, or outside the rule's
  /// bounds, so the card waits until they are brought within them.
  private var settled: Bool { amountSettled && (shareSettled || !sharesAccount) }

  private func turn(_ on: Bool, _ rules: TradingRules) {
    isOn = on
    if rule.unit != nil { amount = rules.clamped(rule, amount) }
  }

  private func command(_ effect: RuleEffect) -> LocalizedStringResource {
    if effect == .same { return TradingRulesText.changeFirst }
    if rule.unit == nil { return isOn ? TradingRulesText.turnOn : TradingRulesText.turnOff }
    guard isOn else { return TradingRulesText.turnOff }
    let dollars = rule.words(.amount, amount)
    guard let chosenShare, chosenShare != 0 else { return TradingRulesText.set(dollars) }
    return TradingRulesText.setBoth(dollars, rule.words(.share, chosenShare))
  }

  private func send(_ effect: RuleEffect) {
    sent = effect
    let chosen = value
    Task {
      if !(await actions.set(rule, chosen)) { sent = nil }
    }
  }
}

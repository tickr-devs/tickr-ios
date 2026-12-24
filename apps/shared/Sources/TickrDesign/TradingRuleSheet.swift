import SwiftUI
import TickrKit

/// One rule's sheet (mockup PRules): what the rule does, its change that waits with a way to cancel
/// it, its switch, its figure between − and +, what the new value means, and the card held to set
/// it. It closes itself once the change is saved.
struct TradingRuleSheet: View {
  let rule: TradingRule
  let store: TradingRulesStore
  let hours: SessionTimesV1?
  let reachable: Bool
  let owner: OwnerCheckLook
  let actions: TradingRulesActions
  let close: @MainActor () -> Void

  /// The value being chosen. The amount stays while the rule is off, for turning it on again.
  @State private var amount: Decimal
  @State private var isOn: Bool
  /// The figure as it reads in the field: its words, or the digits being typed.
  @State private var text: String
  @FocusState private var typing: Bool
  @Environment(\.dynamicTypeSize) private var typeSize
  /// What the change sent means, kept on screen while the rules are read again under it.
  @State private var sent: RuleEffect?

  init(
    rule: TradingRule, store: TradingRulesStore, hours: SessionTimesV1?, reachable: Bool, owner: OwnerCheckLook,
    actions: TradingRulesActions, close: @escaping @MainActor () -> Void
  ) {
    self.rule = rule
    self.store = store
    self.hours = hours
    self.reachable = reachable
    self.owner = owner
    self.actions = actions
    self.close = close
    let start = store.rules?.startingAmount(rule) ?? 0
    _amount = State(initialValue: start)
    _isOn = State(initialValue: store.rules?.value(rule)?.isOn ?? false)
    _text = State(initialValue: rule.words(RuleValue(amount: start)))
  }

  var body: some View {
    ChoicePanel(title: rule.title, popover: false, close: close, closes: store.phase != .sending) {
      VStack(alignment: .leading, spacing: Tokens.Space.l) {
        if let rules = store.rules, let present = rules.value(rule) {
          editor(rules, present)
        } else {
          ReadFailureNote(TradingRulesText.readFailed, detail: store.changeError ?? store.readError)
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
        WarningBanner(TradingRulesText.waitsFor(rule.words(waiting), RuleWords.moment(rules.nextDay)),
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
    if rule.unit != nil { figure(rules, present) }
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
    .environment(\.commandLineShared, true)
    .commandOff(store.phase == .ready && (effect == .same || !reachable || !settled(rules)), reachable ? nil : .noLink)
    .accessibilityIdentifier(Self.setID)
  }

  /// The hold card's accessibility identifier, for the UI tests.
  static let setID = "tradingRules.set"
  /// The same of the button that cancels a waiting change.
  static let cancelID = "tradingRules.cancelWaiting"

  /// −, the figure (typed over when tapped) and +, then the present value and, for the two rules
  /// that multiply into it, what all open trades may lose together.
  private func figure(_ rules: TradingRules, _ present: RuleValue) -> some View {
    VStack(spacing: Tokens.Space.xs) {
      // The buttons grow with the text: at an accessibility text size they stand under the figure,
      // which then has the whole width.
      if typeSize.isAccessibilitySize {
        field
        HStack(spacing: Tokens.Space.l) {
          lessButton(rules)
          moreButton(rules)
        }
      } else {
        HStack(spacing: Tokens.Space.s) {
          lessButton(rules)
          field
          moreButton(rules)
        }
      }
      Text(verbatim: line(rules, present))
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
      #if os(iOS)
      // The number pad has no return key, and a sheet without a navigation bar shows no bar over it.
      if typing {
        Button { typing = false } label: { Text(TradingRulesText.typed).frame(maxWidth: .infinity) }
          .buttonStyle(.action(.secondary))
          .accessibilityIdentifier(Self.typedID)
      }
      #endif
    }
    .frame(maxWidth: .infinity)
    .disabled(!isOn || store.phase != .ready)
    .onChange(of: typing) { _, now in
      if now {
        text = "\(amount)"
      } else {
        // The buttons write the figure's words, which are the amount they set.
        if text != words { amount = rules.clamped(rule, TradingRules.typed(text) ?? amount) }
        text = words
      }
    }
    .onChange(of: text) { _, now in
      guard typing, let typed = TradingRules.typed(now), rules.clamped(rule, typed) == typed else { return }
      amount = typed
    }
  }

  private var field: some View {
    TextField(text: $text) { Text(rule.title) }
      .textFieldStyle(.plain)
      .multilineTextAlignment(.center)
      .font(Tokens.Rules.figure)
      .foregroundStyle(isOn ? Palette.textPrimary : Palette.textTertiary)
      .focused($typing)
      .onSubmit { typing = false }
      #if os(iOS)
      .keyboardType(.numberPad)
      #endif
      .accessibilityIdentifier(Self.figureID)
  }

  private func lessButton(_ rules: TradingRules) -> some View {
    stepButton(RuleSymbol.less, TradingRulesText.less, up: false, rules)
      .disabled(amount <= rules.least(rule))
  }

  private func moreButton(_ rules: TradingRules) -> some View {
    stepButton(RuleSymbol.more, TradingRulesText.more, up: true, rules)
      .disabled(rules.most(rule).map { amount >= $0 } ?? false)
  }

  /// The button that ends typing, for the UI tests.
  static let typedID = "tradingRules.typed"
  /// The figure's field.
  static let figureID = "tradingRules.figure"
  /// Its two buttons.
  static let lessID = "tradingRules.less"
  /// The one that raises it.
  static let moreID = "tradingRules.more"

  private func stepButton(
    _ symbol: String, _ name: LocalizedStringResource, up: Bool, _ rules: TradingRules
  ) -> some View {
    Button {
      amount = rules.stepped(rule, from: amount, up: up)
      text = words
      typing = false
    } label: {
      Label { Text(name) } icon: { Image(systemName: symbol) }
    }
    .buttonStyle(.icon())
    .buttonRepeatBehavior(.enabled)
    .accessibilityIdentifier(up ? Self.moreID : Self.lessID)
  }

  private func line(_ rules: TradingRules, _ present: RuleValue) -> String {
    var facts = [String(localized: present.isOn ? TradingRulesText.now(rule.words(present)) : TradingRulesText.nowOff)]
    if let risk = rules.openRisk(rule, at: amount) {
      facts.append(String(localized: TradingRulesText.openRisk(Money.wholeUSD(risk))))
    }
    return facts.joined(separator: RuleWords.separator)
  }

  private var value: RuleValue { RuleValue(amount: rule.unit == nil ? nil : amount, isOn: isOn) }
  private var words: String { rule.words(RuleValue(amount: amount)) }

  /// The figure on screen is the value the card would send: false while the digits being typed are
  /// none, or outside the rule's bounds, so the card waits until they are brought within them.
  private func settled(_ rules: TradingRules) -> Bool {
    guard typing else { return true }
    return TradingRules.typed(text) == amount
  }

  private func turn(_ on: Bool, _ rules: TradingRules) {
    isOn = on
    typing = false
    guard rule.unit != nil else { return }
    amount = rules.clamped(rule, amount)
    text = words
  }

  private func command(_ effect: RuleEffect) -> LocalizedStringResource {
    if effect == .same { return TradingRulesText.changeFirst }
    if rule.unit == nil { return isOn ? TradingRulesText.turnOn : TradingRulesText.turnOff }
    return isOn ? TradingRulesText.set(rule.words(value)) : TradingRulesText.turnOff
  }

  private func send(_ effect: RuleEffect) {
    typing = false
    sent = effect
    let chosen = value
    Task {
      if !(await actions.set(rule, chosen)) { sent = nil }
    }
  }
}

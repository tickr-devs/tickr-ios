import SwiftUI
import TickrKit

/// One figure of a rule between − and +, typed over when tapped, with a line of facts under it.
/// Typed digits count only once they are within the bot's bounds; until then `settled` is false.
struct RuleFigureField: View {
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.dynamicTypeSize) private var typeSize
  let rule: TradingRule
  let figure: RuleFigure
  let rules: TradingRules
  /// What stands under the figure, joined on one line.
  let line: [String]
  /// The rule is on: its figure is written in full strength.
  let isOn: Bool
  @Binding var amount: Decimal
  @Binding var settled: Bool

  /// The figure as it reads in the field: its words, or the digits being typed.
  @State private var text: String
  @FocusState private var typing: Bool

  init(
    rule: TradingRule, figure: RuleFigure, rules: TradingRules, line: [String], isOn: Bool, amount: Binding<Decimal>,
    settled: Binding<Bool>
  ) {
    self.rule = rule
    self.figure = figure
    self.rules = rules
    self.line = line
    self.isOn = isOn
    _amount = amount
    _settled = settled
    _text = State(initialValue: rule.words(figure, amount.wrappedValue))
  }

  var body: some View {
    VStack(spacing: Tokens.Space.xs) {
      // The buttons grow with the text: at an accessibility text size they stand under the figure,
      // which then has the whole width.
      if typeSize.isAccessibilitySize {
        field
        HStack(spacing: Tokens.Space.l) {
          lessButton
          moreButton
        }
      } else {
        HStack(spacing: Tokens.Space.s) {
          lessButton
          field
          moreButton
        }
      }
      Text(verbatim: line.joined(separator: RuleWords.separator))
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
      #if os(iOS)
      // The number pad has no return key, and a sheet without a navigation bar shows no bar over it.
      if typing {
        Button { typing = false } label: { Text(TradingRulesText.typed).frame(maxWidth: .infinity) }
          .buttonStyle(.action(.secondary))
          .accessibilityIdentifier(id(Self.typedID))
      }
      #endif
    }
    .frame(maxWidth: .infinity)
    .onChange(of: typing) { _, now in
      if now {
        text = "\(amount)"
      } else {
        // The buttons write the figure's words, which are the amount they set.
        if text != words { amount = rules.clamped(rule, typed(text) ?? amount, figure) }
        text = words
        settled = true
      }
    }
    .onChange(of: text) { _, now in
      guard typing else { return }
      let digits = typed(now)
      if let digits, rules.clamped(rule, digits, figure) == digits { amount = digits }
      settled = digits == amount
    }
    // Changed from outside the field: the rule's switch brought it within bounds.
    .onChange(of: amount) { if !typing { text = words } }
    // The switch went off or the change was sent: the keyboard goes.
    .onChange(of: isEnabled) { _, now in if !now { typing = false } }
  }

  private var field: some View {
    TextField(text: $text) { Text(figure == .share ? TradingRulesText.useShare : rule.title) }
      .textFieldStyle(.plain)
      .multilineTextAlignment(.center)
      .font(Tokens.Rules.figure)
      .foregroundStyle(isOn ? Palette.textPrimary : Palette.textTertiary)
      .focused($typing)
      .onSubmit { typing = false }
      #if os(iOS)
      .keyboardType(figure == .share ? .decimalPad : .numberPad)
      #endif
      .accessibilityIdentifier(id(Self.figureID))
  }

  private var lessButton: some View {
    stepButton(RuleSymbol.less, TradingRulesText.less, up: false)
      .disabled(amount <= rules.least(rule, figure))
  }

  private var moreButton: some View {
    stepButton(RuleSymbol.more, TradingRulesText.more, up: true)
      .disabled(rules.most(rule, figure).map { amount >= $0 } ?? false)
  }

  /// The figure's field, for the UI tests.
  private static let figureID = "tradingRules.figure"
  /// Its button that lowers it.
  private static let lessID = "tradingRules.less"
  /// The one that raises it.
  private static let moreID = "tradingRules.more"
  /// The button that ends typing.
  private static let typedID = "tradingRules.typed"
  /// After each of these for the share's own field.
  private static let shareSuffix = ".share"

  private func id(_ name: String) -> String { figure == .share ? name + Self.shareSuffix : name }

  private var words: String { rule.words(figure, amount) }

  private func typed(_ text: String) -> Decimal? {
    switch figure {
    case .amount: TradingRules.typed(text)
    case .share: TradingRules.typedShare(text)
    }
  }

  private func stepButton(_ symbol: String, _ name: LocalizedStringResource, up: Bool) -> some View {
    Button {
      amount = rules.stepped(rule, figure, from: amount, up: up)
      text = words
      typing = false
    } label: {
      Label { Text(name) } icon: { Image(systemName: symbol) }
    }
    .buttonStyle(.icon())
    .buttonRepeatBehavior(.enabled)
    .accessibilityIdentifier(id(up ? Self.moreID : Self.lessID))
  }
}

extension TradingRules {
  /// The dollars in force for a rule with a share on, in words; nil without one.
  func inForceWords(_ rule: TradingRule, _ account: AccountV1?) -> String? {
    switch inForce(rule, account) {
    case .amount: nil
    case .known(let amount): String(localized: TradingRulesText.inForce(rule.words(.amount, amount)))
    case .unread: String(localized: TradingRulesText.inForceUnread)
    case .unknown: String(localized: TradingRulesText.inForceUnknown)
    }
  }
}

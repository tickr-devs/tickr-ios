import SwiftUI
import TickrKit

// The "Trading rules" screen on both apps (mockup PRules, variant A: each rule is changed at once,
// in a sheet of its own). Each app gives it the title, the scrolling, the first read and the way to
// the history; the rules, their words and what a change means are the same everywhere.

/// What the screens ask the app to do; true once the bot took it.
public struct TradingRulesActions {
  let set: @MainActor (TradingRule, RuleValue) async -> Bool
  let cancelWaiting: @MainActor (TradingRule) async -> Bool
  let putBack: @MainActor (PutBackPlan) async -> Bool

  public init(
    set: @escaping @MainActor (TradingRule, RuleValue) async -> Bool,
    cancelWaiting: @escaping @MainActor (TradingRule) async -> Bool,
    putBack: @escaping @MainActor (PutBackPlan) async -> Bool
  ) {
    self.set = set
    self.cancelWaiting = cancelWaiting
    self.putBack = putBack
  }
}

/// The rules, in cards: the limits, the trading hours, what never changes, and the way to the
/// history. A row opens its rule's sheet. While the bot is out of reach the last values stay, with
/// their time, and nothing can be changed.
public struct TradingRulesView: View {
  let store: TradingRulesStore
  let hours: SessionTimesV1?
  let limits: AccountLimitsInForce?
  let reachable: Bool
  let owner: OwnerCheckLook
  let actions: TradingRulesActions
  let openHistory: @MainActor () -> Void
  /// The rule whose sheet is open.
  @State private var editing: TradingRule?
  /// The rows that flash after a change, and the last change that did.
  @State private var flashing: Set<TradingRule> = []
  @State private var flashed = 0

  /// - Parameters:
  ///   - hours: today's sessions as the bot sends them (`/jobs`).
  ///   - limits: the dollars in force as the bot's account document has them (`/account`); nil
  ///     before it is read.
  ///   - reachable: false while the bot does not answer.
  ///   - owner: this device's check, asked before a looser rule.
  public init(
    _ store: TradingRulesStore, hours: SessionTimesV1?, limits: AccountLimitsInForce?, reachable: Bool,
    owner: OwnerCheckLook, actions: TradingRulesActions, openHistory: @escaping @MainActor () -> Void
  ) {
    self.store = store
    self.hours = hours
    self.limits = limits
    self.reachable = reachable
    self.owner = owner
    self.actions = actions
    self.openHistory = openHistory
  }

  /// The dollars in force; the last ones read, as the rules beside them, while the bot is out of reach.
  private var shownLimits: AccountLimitsInForce? { limits ?? (reachable ? nil : store.limits) }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      if !reachable, let readAt = store.readAt {
        let note = TradingRulesText.noLinkNote(ClockText.minutes(readAt))
        #if os(iOS)
        // The screen's own connection line already says the bot is out of reach.
        InfoCaption(Text(note).foregroundStyle(Palette.textSecondary))
        #else
        WarningBanner(TradingRulesText.noLink, detail: note, systemImage: Symbols.failure)
        #endif
      }
      if let error = store.changeError, editing == nil {
        InfoCaption(verbatim: error, systemImage: Symbols.failure, tone: .warning)
      }
      if let rules = store.rules {
        VStack(alignment: .leading, spacing: Tokens.Space.m) { cards(rules) }
          .linkDownDimmed(enabled: Self.dimsCards)
      } else if let error = store.readError {
        ReadFailureNote(TradingRulesText.readFailed, detail: error)
      } else {
        Skeleton(nil) { SkeletonRows(TradingRule.limits.count) }
      }
    }
    .sheet(item: $editing, onDismiss: closed) { rule in
      TradingRuleSheet(rule: rule, store: store, hours: hours, limits: shownLimits, reachable: reachable, owner: owner,
        actions: actions) {
        editing = nil
      }
      .ruleSheet(store)
    }
    .onAppear { flashed = store.changeCount }
  }

  #if os(iOS)
  /// The cards dim while the link is down and the note over them does not, so its time stays readable.
  static let dimsCards = true
  #else
  static let dimsCards = false
  #endif

  @ViewBuilder private func cards(_ rules: TradingRules) -> some View {
    RuleCard(TradingRulesText.risk) {
      ForEach(TradingRule.limits.filter(rules.offers)) { rule in
        row(rule, rules)
      }
    }
    RuleCard(TradingRulesText.hours) {
      if rules.offers(.premarket) { row(.premarket, rules) }
      fixedRow(TradingRulesText.regular, symbol: RuleSymbol.regular, colour: Palette.ruleRegular,
        detail: hours.map { RuleWords.span($0.regularOpen.date, $0.regularClose.date) }, badge: TradingRulesText.always)
      if rules.offers(.afterHours) { row(.afterHours, rules) }
    }
    RuleCard(TradingRulesText.alwaysOn) {
      fixedRow(TradingRulesText.stopAlways, badge: TradingRulesText.fixed)
      fixedRow(TradingRulesText.sentOnce, badge: TradingRulesText.fixed)
      fixedRow(TradingRulesText.noOvernight, badge: TradingRulesText.fixed)
    }
    RuleCard(nil) {
      Button(action: openHistory) {
        RuleRow(symbol: RuleSymbol.history, colour: Palette.ruleHistory, opens: true) {
          Text(TradingRulesText.history)
        } detail: {
          EmptyView()
        } value: {
          Text(verbatim: "\(rules.history.count)").foregroundStyle(Palette.textQuaternary)
        }
      }
      .buttonStyle(.washPress(Palette.ruleHistory))
      .accessibilityIdentifier(Self.historyID)
    }
  }

  /// The history row's accessibility identifier, for the UI tests.
  public static let historyID = "tradingRules.history"

  /// A rule's row: its name, the waiting value, both figures of a limit with a share, or the hours
  /// under it, and the present value (what counts now of the two; a session's as a switch's picture).
  private func row(_ rule: TradingRule, _ rules: TradingRules) -> some View {
    let value = rules.value(rule) ?? RuleValue(amount: nil, isOn: false)
    return Button { open(rule) } label: {
      RuleRow(symbol: rule.symbol, colour: rule.colour, opens: reachable && rule.unit != nil) {
        Text(rule.title)
      } detail: {
        if let waiting = rules.waitingValue(rule) {
          Label {
            Text(TradingRulesText.from(RuleWords.opening(rule.words(waiting)), RuleWords.short(rules.nextDay)))
          } icon: {
            Image(systemName: RuleSymbol.waits)
          }
          .labelStyle(ControlLabelStyle())
          .fontWeight(.semibold)
          .foregroundStyle(Palette.warningText)
        } else if let share = value.share, share != 0 {
          Text(verbatim: rule.words(value))
        } else if let span = rule.span(hours) {
          Text(span)
        }
      } value: {
        if rule.unit == nil {
          DesignSwitchFace(isOn: value.isOn, tint: Palette.accent)
            // Without the bot nothing here can be changed, and the switch looks it.
            .opacity(reachable ? 1 : Tokens.Opacity.border)
            .accessibilityHidden(true)
        } else {
          Text(verbatim: inForce(rule, rules, value)).foregroundStyle(value.isOn ? Palette.textPrimary : Palette.textQuaternary)
        }
      }
      .arrivalFlash(flashing.contains(rule), color: rule.colour,
        outset: EdgeInsets(top: 0, leading: Tokens.Space.s, bottom: 0, trailing: Tokens.Space.s))
    }
    .buttonStyle(.washPress(rule.colour))
    .allowsHitTesting(reachable)
    .accessibilityValue(Text(verbatim: spoken(rule, rules, value)))
    .accessibilityIdentifier(Self.rowID(rule))
  }

  /// What the rule comes to now, a dash while the bot has not said it.
  private func inForce(_ rule: TradingRule, _ rules: TradingRules, _ value: RuleValue) -> String {
    switch rules.inForce(rule, shownLimits) {
    case .amount: rule.words(value)
    case .known(let amount): rule.words(.amount, amount)
    case .unknown: Money.missing
    }
  }

  /// The value VoiceOver reads: both figures, and what they come to.
  private func spoken(_ rule: TradingRule, _ rules: TradingRules, _ value: RuleValue) -> String {
    let words = rule.words(value)
    // Without the bot a missing amount is the link's, which the screen says itself.
    guard reachable || shownLimits != nil, let now = rules.inForceWords(rule, shownLimits) else { return words }
    return words + RuleWords.separator + now
  }

  /// A rule row's accessibility identifier, for the UI tests.
  public static func rowID(_ rule: TradingRule) -> String { rowPrefix + rule.rawValue }

  /// Before the rule's own name in that identifier.
  private static let rowPrefix = "tradingRules."

  /// A rule nobody changes: a lock with its word where the others have a value.
  private func fixedRow(
    _ title: LocalizedStringResource, symbol: String = RuleSymbol.fixed, colour: Color = Palette.ruleFixed,
    detail: LocalizedStringResource? = nil, badge: LocalizedStringResource
  ) -> some View {
    RuleRow(symbol: symbol, colour: colour, opens: false) {
      Text(title)
    } detail: {
      if let detail { Text(detail) }
    } value: {
      Badge(badge, symbol: RuleSymbol.lock, tone: .highlight)
    }
    .accessibilityElement(children: .combine)
  }

  private func open(_ rule: TradingRule) {
    store.settle()
    flashing = []
    editing = rule
  }

  /// The sheet closed: the row it changed flashes once, now that it is in view.
  private func closed() {
    store.settle()
    guard store.changeCount != flashed else { return }
    flashed = store.changeCount
    flashing = store.changed
  }
}

/// A card of rule rows with a hairline between them, under its label when it has one.
struct RuleCard<Rows: View>: View {
  let title: LocalizedStringResource?
  let rows: Rows

  init(_ title: LocalizedStringResource?, @ViewBuilder rows: () -> Rows) {
    self.title = title
    self.rows = rows()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      if let title { SectionHeader(title) { EmptyView() } }
      VStack(alignment: .leading, spacing: 0) {
        Group(subviews: rows) { shown in
          ForEach(shown) { row in
            if row.id != shown.first?.id { Divider().overlay(Palette.separator) }
            row
          }
        }
      }
    }
    .padding(.horizontal, Tokens.Space.l)
    .padding(.top, title == nil ? Tokens.Space.xs : Tokens.Space.l)
    .padding(.bottom, Tokens.Space.xs)
    .tickrCard()
  }
}

/// A rule's row: its coloured tile, its name with a line under it, then its value and, when it
/// opens something, the chevron. At an accessibility text size the value goes under the name.
struct RuleRow<Title: View, Detail: View, Value: View>: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  let symbol: String
  let colour: Color
  let opens: Bool
  /// The value stands under the name at every text size: one too long for the row's end.
  let stacked: Bool
  let title: Title
  let detail: Detail
  let value: Value

  init(
    symbol: String, colour: Color, opens: Bool, stacked: Bool = false, @ViewBuilder title: () -> Title,
    @ViewBuilder detail: () -> Detail, @ViewBuilder value: () -> Value
  ) {
    self.symbol = symbol
    self.colour = colour
    self.opens = opens
    self.stacked = stacked
    self.title = title()
    self.detail = detail()
    self.value = value()
  }

  var body: some View {
    HStack(spacing: Tokens.Space.m) {
      SymbolTile(symbol, ink: Palette.onTile, fill: colour)
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        title
          .font(Tokens.Typography.body)
          .foregroundStyle(Palette.textPrimary)
        detail
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.textTertiary)
        if valueUnderName { figure }
      }
      .multilineTextAlignment(.leading)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      if !valueUnderName { figure.fixedSize() }
      if opens {
        Image(systemName: Symbols.next)
          .font(Tokens.Typography.chevron)
          .foregroundStyle(Palette.textQuaternary)
          .accessibilityHidden(true)
      }
    }
    .padding(.vertical, Tokens.Space.s)
    .touchTarget()
  }

  private var valueUnderName: Bool { stacked || typeSize.isAccessibilitySize }

  /// Largest text size the value follows: over it "Desactivado" broke inside the word on an iPhone.
  static var largestValue: DynamicTypeSize { .accessibility2 }

  private var figure: some View {
    value
      .font(Tokens.Rules.value)
      .dynamicTypeSize(...Self.largestValue)
  }
}

extension View {
  /// A rules sheet: as tall as its content on the surface; on the Mac its own width. It stays open
  /// while its change is on its way, so the outcome shows where the change was made.
  func ruleSheet(_ store: TradingRulesStore) -> some View {
    #if os(macOS)
    frame(width: Tokens.Rules.macSheet)
      .fixedSize(horizontal: false, vertical: true)
      .presentationSurface()
      .interactiveDismissDisabled(store.phase == .sending)
    #else
    sheetFitsContent().presentationSurface()
      .interactiveDismissDisabled(store.phase == .sending)
    #endif
  }
}

/// The words under the name of the Settings row that opens the rules, with how many changes wait.
public struct TradingRulesRowLine: View {
  let store: TradingRulesStore

  public init(_ store: TradingRulesStore) { self.store = store }

  /// The row's symbol, for an app that draws its own Settings row.
  public static var symbol: String { RuleSymbol.settings }

  public var body: some View {
    let waiting = store.rules?.waitingCount ?? 0
    if waiting == 0 {
      Text(TradingRulesText.rowLine)
    } else {
      Text.joined(Text(TradingRulesText.rowLine), Text(verbatim: RuleWords.separator),
        Text(TradingRulesText.waiting(waiting)).foregroundStyle(Palette.warningText))
    }
  }
}

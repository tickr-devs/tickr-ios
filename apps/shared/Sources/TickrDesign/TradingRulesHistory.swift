import SwiftUI
import TickrKit

/// The changes made to the trading rules from the apps, newest first (mockup PRules): each rule's
/// value before and after, when and on which device. A change opens the sheet that puts the rules
/// back as they were before it.
public struct TradingRulesHistoryView: View {
  let store: TradingRulesStore
  let reachable: Bool
  let owner: OwnerCheckLook
  let actions: TradingRulesActions
  @State private var opened: RulesHistoryEntry?

  public init(_ store: TradingRulesStore, reachable: Bool, owner: OwnerCheckLook, actions: TradingRulesActions) {
    self.store = store
    self.reachable = reachable
    self.owner = owner
    self.actions = actions
  }

  public var body: some View {
    let entries = store.rules?.history ?? []
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      if let error = store.changeError, opened == nil {
        InfoCaption(verbatim: error, systemImage: Symbols.failure, tone: .warning)
      }
      if store.rules != nil {
        if entries.isEmpty {
          InfoCaption(TradingRulesText.historyEmpty)
        } else {
          RuleCard(nil) {
            ForEach(entries) { entry in
              Button {
                store.settle()
                opened = entry
              } label: {
                HistoryRow(entry: entry)
              }
              .buttonStyle(.washPress(Palette.ruleHistory))
              .allowsHitTesting(reachable)
            }
          }
          InfoCaption(TradingRulesText.historyNote)
        }
      } else if let error = store.readError {
        ReadFailureNote(TradingRulesText.readFailed, detail: error)
      } else {
        Skeleton(nil) { SkeletonRows(Self.outlineRows) }
      }
    }
    .sheet(item: $opened, onDismiss: { store.settle() }, content: { entry in
      PutBackSheet(entry: entry, store: store, reachable: reachable, owner: owner, actions: actions) { opened = nil }
        .ruleSheet(store)
    })
  }

  /// Rows of the outline while the history is read.
  static let outlineRows = 4
}

/// A change in the history: what moved, then when and where, and its badges.
private struct HistoryRow: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  let entry: RulesHistoryEntry

  var body: some View {
    HStack(spacing: Tokens.Space.m) {
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        ForEach(Array(entry.lines.enumerated()), id: \.offset) { _, line in
          ChangeLine(line: line)
        }
        Text(verbatim: facts)
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize(horizontal: false, vertical: true)
        if typeSize.isAccessibilitySize { badges }
      }
      .multilineTextAlignment(.leading)
      .frame(maxWidth: .infinity, alignment: .leading)
      if !typeSize.isAccessibilitySize { badges }
      Image(systemName: Symbols.next)
        .font(Tokens.Typography.chevron)
        .foregroundStyle(Palette.textQuaternary)
        .accessibilityHidden(true)
    }
    .padding(.vertical, Tokens.Space.s)
    .touchTarget()
  }

  private var facts: String {
    [RuleWords.moment(entry.at), entry.device].compactMap { $0 }.joined(separator: RuleWords.separator)
  }

  private var badges: some View {
    VStack(alignment: .trailing, spacing: Tokens.Space.xs) {
      if entry.notSaved { Badge(TradingRulesText.notSavedBadge, tone: .loss) }
      if entry.waits { Badge(TradingRulesText.waits, tone: .warning) }
      if entry.dropped { Badge(TradingRulesText.droppedBadge, tone: .neutral) }
      if entry.putBack { Badge(TradingRulesText.putBackBadge, tone: .info) }
    }
  }
}

/// "Loss per trade  $60 → $50": the rule and its values on one line, or one under the other when
/// they do not fit.
private struct ChangeLine: View {
  let line: RuleChangeLine

  var body: some View {
    ViewThatFits(in: .horizontal) {
      HStack(spacing: Tokens.Space.s) {
        name.fixedSize()
        change.fixedSize()
      }
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        name.fixedSize(horizontal: false, vertical: true)
        change.fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  private var name: some View {
    (line.rule.map { Text($0.title) } ?? Text(verbatim: line.other ?? Money.missing))
      .font(Tokens.Typography.callout.weight(.semibold))
      .foregroundStyle(Palette.textPrimary)
  }

  private var change: some View {
    Text(TradingRulesText.change(words(line.before), words(line.after)))
      .font(Tokens.Typography.calloutMono)
      .foregroundStyle(Palette.textSecondary)
  }

  private func words(_ value: RuleValue) -> String {
    if let rule = line.rule { return rule.words(value) }
    if let amount = value.amount { return "\(amount)" }
    return String(localized: value.isOn ? TradingRulesText.on : TradingRulesText.off)
  }
}

/// "Put the rules back": every rule that would move, its value now and then, and when each works,
/// then the card held to do it. It closes itself once the rules are back.
private struct PutBackSheet: View {
  let entry: RulesHistoryEntry
  let store: TradingRulesStore
  let reachable: Bool
  let owner: OwnerCheckLook
  let actions: TradingRulesActions
  let close: @MainActor () -> Void
  /// The plan that was sent, kept on screen while the rules are read again under it.
  @State private var sent: PutBackPlan?

  var body: some View {
    ChoicePanel(title: TradingRulesText.putBackTitle, popover: false, close: close, closes: store.phase != .sending) {
      VStack(alignment: .leading, spacing: Tokens.Space.l) {
        if let plan = sent ?? store.rules?.putBack(before: entry.id) {
          Text(TradingRulesText.putBackNote(RuleWords.moment(entry.at)))
            .font(Tokens.Typography.callout)
            .foregroundStyle(Palette.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
          lines(plan)
          if let error = store.changeError {
            InfoCaption(verbatim: error, systemImage: Symbols.failure, tone: .warning)
          }
          card(plan)
        } else {
          InfoCaption(store.rules?.putBackMovesOthers(before: entry.id) == true
            ? TradingRulesText.putBackOthers : TradingRulesText.putBackNothing)
        }
      }
    }
    .task(id: store.phase) {
      guard store.phase == .done else { return }
      try? await Task.sleep(for: .seconds(Tokens.Hold.doneSeconds))
      if !Task.isCancelled { close() }
    }
  }

  private func lines(_ plan: PutBackPlan) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      ForEach(plan.lines, id: \.rule) { line in
        if line.rule != plan.lines.first?.rule { Divider().overlay(Palette.separator) }
        RuleRow(symbol: line.rule.symbol, colour: line.rule.colour, opens: false, stacked: line.namesShare) {
          Text(line.rule.title)
        } detail: {
          Text(when(line.effect)).foregroundStyle(line.effect.tone.text)
        } value: {
          if line.effect == .same {
            Text(verbatim: line.rule.words(line.now))
          } else {
            Text(TradingRulesText.change(line.rule.words(line.now), line.rule.words(line.then)))
          }
        }
        .accessibilityElement(children: .combine)
      }
    }
  }

  private func when(_ effect: RuleEffect) -> LocalizedStringResource {
    switch effect {
    case .same: TradingRulesText.lineCancels
    case .atOnce: TradingRulesText.lineAtOnce
    case .nextDay: TradingRulesText.lineFrom(RuleWords.moment(store.rules?.nextDay))
    }
  }

  private func card(_ plan: PutBackPlan) -> some View {
    let effect = plan.effect
    let starts = String(localized: when(effect))
    // Only waiting changes go: nothing gets looser, so the card is as calm as a stricter rule's.
    let tone: Tone = effect == .same ? .accent : effect.tone
    return ActionCard(Text(TradingRulesText.putBackHold), done: Text(TradingRulesText.saved),
      consequence: effect.needsOwner ? Text(CommandCardText.thenBiometry(starts, owner.name)) : Text(verbatim: starts),
      symbol: effect.needsOwner ? owner.symbol : RuleSymbol.set, tone: tone,
      press: .hold(seconds: Tokens.Hold.ruleSeconds), phase: store.phase.card) {
      sent = plan
      Task {
        if !(await actions.putBack(plan)) { sent = nil }
      }
    }
    // The sheet above says what comes back and when.
    .environment(\.commandLineShared, true)
    .commandOff(!reachable && store.phase == .ready, .noLink)
    .accessibilityIdentifier(Self.putBackID)
  }

  /// The hold card's accessibility identifier, for the UI tests.
  static let putBackID = "tradingRules.putBack"
}

private extension PutBackPlan.Line {
  /// A share of the account stands in either value: both figures twice are longer than a row's end.
  var namesShare: Bool { [now, then].contains { ($0.share ?? 0) != 0 } }
}

import SwiftUI
import TickrKit

/// The chosen set of rules: what it made, and every rule with its switch and value. A change is
/// calculated at once; a built-in set is copied first.
public struct BacktestRulesEditor: View {
  let model: BacktestModel
  let wide: Bool
  @State private var deleting = false
  @State private var naming = false
  @State private var title = ""

  /// On the buttons of the set: make a copy, give it another name, delete it.
  static let copySymbol = "doc.on.doc"
  static let renameSymbol = "pencil"
  static let deleteSymbol = "trash"

  public init(model: BacktestModel, wide: Bool) {
    self.model = model
    self.wide = wide
  }

  public var body: some View {
    VStack(spacing: Tokens.Space.m) {
      head
      if let rules = model.rules, let limits = model.catalog?.limits {
        if wide {
          ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: Tokens.Space.m) {
              section(.entry, rules, limits).frame(minWidth: Tokens.Backtest.columnLeast)
              VStack(spacing: Tokens.Space.m) { rest(rules, limits) }.frame(minWidth: Tokens.Backtest.columnLeast)
            }
            VStack(spacing: Tokens.Space.m) { all(rules, limits) }
          }
        } else {
          all(rules, limits)
        }
      }
    }
    .confirmationDialog(Text(BacktestText.deleteAsk(model.set?.title ?? "")), isPresented: $deleting,
      titleVisibility: .visible) {
      Button(role: .destructive) { Task { await model.delete() } } label: { Text(BacktestText.delete) }
    } message: {
      Text(BacktestText.deleteWhy)
    }
    .alert(Text(BacktestText.rename), isPresented: $naming) {
      TextField(text: $title) { Text(BacktestText.nameField) }
      Button { Task { await model.rename(title) } } label: { Text(BacktestText.rename) }
      Button(role: .cancel) {} label: { Text(ListWords.close) }
    }
  }

  // MARK: The set

  private var head: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      ViewThatFits(in: .horizontal) {
        HStack(alignment: .bottom, spacing: Tokens.Space.l) {
          figures
          Spacer(minLength: Tokens.Space.s)
          buttons
        }
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          ViewThatFits(in: .horizontal) {
            HStack(alignment: .bottom, spacing: Tokens.Space.l) { figures }
            VStack(alignment: .leading, spacing: Tokens.Space.m) { figures }
          }
          ChipFlow(spacing: Tokens.Space.s) { buttons }
        }
      }
      if model.set?.rules == nil, model.set != nil {
        InfoCaption(BacktestText.unusable, tone: .warning)
      } else if model.set?.builtIn == true {
        note(BacktestText.builtInStays)
      } else if model.copied == model.set?.title, model.copied != nil {
        note(BacktestText.copyMade)
      }
      if let failure = model.saveFailure {
        HStack(spacing: Tokens.Space.s) {
          ReadFailureNote(BacktestText.notSaved, detail: failure, defersToConnection: false)
          Spacer(minLength: Tokens.Space.s)
          if model.unsaved {
            Button { model.saveAgain() } label: { Text(BacktestText.retry) }
              .buttonStyle(.action(.ghost, size: .compact))
          }
        }
      }
      BacktestProgress(model: model)
      note(BacktestText.neverChangesBot)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(Tokens.Space.l)
    .tickrCard()
  }

  @ViewBuilder private var figures: some View {
    if let first = model.first, let last = model.last {
      let done = model.run?.state == .done && !model.unsaved ? model.run?.summary : nil
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        Text(verbatim: BacktestFigures.period(first, last))
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.textTertiary)
        Text(verbatim: done.map { Money.signedWholeUSD($0.netUsd.value) } ?? Money.missing)
          .font(Tokens.Typography.metric)
          .foregroundStyle(done.map { Palette.result($0.netUsd.value) } ?? Palette.textQuaternary)
          .contentTransition(.numericText())
      }
      .accessibilityElement(children: .combine)
      if let done {
        BacktestTile(BacktestText.buysName, "\(done.buys)")
        BacktestTile(BacktestText.won, BacktestFigures.won(done))
      }
      if let before = model.before?.value {
        BacktestTile(BacktestText.beforeChange, Money.signedWholeUSD(before), color: Palette.result(before))
      }
    }
  }

  @ViewBuilder private var buttons: some View {
    Button { Task { await model.copy() } } label: {
      Label { Text(BacktestText.copyAction) } icon: { Image(systemName: Self.copySymbol) }
    }
    .buttonStyle(.action(.secondary, size: .compact))
    .disabled(model.rules == nil)
    if let set = model.set, !set.builtIn {
      Button {
        title = set.title
        naming = true
      } label: {
        Label { Text(BacktestText.rename) } icon: { Image(systemName: Self.renameSymbol) }
      }
      .buttonStyle(.action(.secondary, size: .compact))
      Button(role: .destructive) { deleting = true } label: {
        Label { Text(BacktestText.delete) } icon: { Image(systemName: Self.deleteSymbol) }
      }
      .buttonStyle(.action(.secondary, size: .compact))
    }
  }

  private func note(_ text: LocalizedStringResource) -> some View {
    Text(text)
      .font(Tokens.Typography.caption)
      .foregroundStyle(Palette.textTertiary)
      .fixedSize(horizontal: false, vertical: true)
  }

  // MARK: The rules

  @ViewBuilder private func all(_ rules: BacktestRules, _ limits: [BacktestLimitV1]) -> some View {
    section(.entry, rules, limits)
    rest(rules, limits)
  }

  @ViewBuilder private func rest(_ rules: BacktestRules, _ limits: [BacktestLimitV1]) -> some View {
    section(.exit, rules, limits)
    section(.money, rules, limits)
  }

  private func section(_ group: BacktestRuleGroup, _ rules: BacktestRules, _ limits: [BacktestLimitV1]) -> some View {
    VStack(alignment: .leading, spacing: .zero) {
      BacktestCardTitle(Self.title(group))
        .padding(.horizontal, Tokens.Space.l)
        .padding(.vertical, Tokens.Space.m)
      ForEach(limits.filter { $0.group == group }, id: \.rule) { limit in
        if let title = BacktestText.title(limit) {
          Divider().overlay(Palette.separator)
          BacktestRuleRow(title: title, limit: limit, limits: limits,
            rules: Binding(get: { rules }, set: { model.change($0) }))
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .tickrCard()
  }

  static func title(_ group: BacktestRuleGroup) -> LocalizedStringResource {
    switch group {
    case .entry: BacktestText.buysWhen
    case .exit: BacktestText.sellsAt
    case .money: BacktestText.money
    }
  }
}

/// One rule: its switch where it can be off, its words, and its value between − and +.
struct BacktestRuleRow: View {
  let title: LocalizedStringResource
  let limit: BacktestLimitV1
  let limits: [BacktestLimitV1]
  @Binding var rules: BacktestRules
  @State private var text = ""
  @FocusState private var typing: Bool
  @Environment(\.dynamicTypeSize) private var typeSize

  private var isOn: Bool { rules.isOn(limit) }
  private var written: String { rules.value(limit).map { BacktestFigures.value($0, unit: limit.unit) } ?? "" }

  var body: some View {
    let layout = typeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.s))
      : AnyLayout(HStackLayout(spacing: Tokens.Space.m))
    layout {
      if limit.optional {
        Toggle(isOn: Binding(get: { isOn }, set: { rules = rules.switched(limit, on: $0, limits: limits) })) {
          Text(title)
        }
        .toggleStyle(.designSwitch(tint: Palette.accent))
      }
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        Text(title)
          .font(Tokens.Typography.callout)
          .foregroundStyle(isOn ? Palette.textPrimary : Palette.textTertiary)
        if let note = BacktestText.note(limit) {
          Text(note).font(Tokens.Typography.caption).foregroundStyle(Palette.textQuaternary)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .accessibilityHidden(limit.optional)
      if isOn, limit.unit != .flag { value }
    }
    .padding(.horizontal, Tokens.Space.l)
    .padding(.vertical, Tokens.Space.s)
  }

  private var value: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
    return HStack(spacing: .zero) {
      step(BacktestSymbols.zoomOut, BacktestText.decrease, -1)
      TextField(text: $text) { Text(title) }
        .textFieldStyle(.plain)
        .multilineTextAlignment(.center)
        .font(Tokens.Typography.calloutMono)
        .foregroundStyle(Palette.textPrimary)
        .focused($typing)
        .onSubmit { typing = false }
        #if os(iOS)
        .keyboardType(limit.unit == .time ? .numbersAndPunctuation : .decimalPad)
        #endif
        .frame(width: Tokens.Backtest.valueWidth)
      step(BacktestSymbols.zoomIn, BacktestText.increase, 1)
    }
    .background(Palette.surfaceSunken, in: shape)
    .overlay(shape.strokeBorder(typing ? Palette.info : Palette.separatorStrong, lineWidth: Tokens.Stroke.thin))
    .fixedSize()
    .onChange(of: written, initial: true) { _, now in if !typing { text = now } }
    .onChange(of: typing) { _, now in
      if now {
        text = rules.value(limit) ?? ""
      } else {
        rules = rules.typed(limit, text, limits: limits) ?? rules
        text = written
      }
    }
  }

  private func step(_ symbol: String, _ name: LocalizedStringResource, _ steps: Int) -> some View {
    Button {
      typing = false
      rules = rules.stepped(limit, by: steps, limits: limits)
    } label: {
      Image(systemName: symbol)
        .font(Tokens.Typography.chevron)
        .foregroundStyle(Palette.textPrimary)
        .frame(width: Tokens.Size.iconButton, height: Tokens.Size.iconButton)
        .contentShape(.rect)
        .dimmedWhenDisabled()
    }
    .buttonStyle(.glyph)
    .buttonRepeatBehavior(.enabled)
    .disabled(!rules.canStep(limit, by: steps))
    .accessibilityLabel(Text(name))
  }
}

/// The sets of rules under each other, each with what it is about: the Mac's and the iPad's list
/// beside the rules.
public struct BacktestSetList: View {
  let model: BacktestModel

  public init(model: BacktestModel) {
    self.model = model
  }

  public var body: some View {
    ScrollView {
      VStack(spacing: .zero) {
        ForEach(Array(model.sets.enumerated()), id: \.element.id) { place, set in
          Button { model.choose(set: set.id) } label: {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
              BacktestSetDot(place: place)
              VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                Text(verbatim: set.title)
                  .font(Tokens.Typography.callout.weight(.semibold))
                  .foregroundStyle(Palette.textPrimary)
                if set.fromAi { Text(BacktestText.fromAI).foregroundStyle(Palette.highlightText) }
                if !set.about.isEmpty { Text(verbatim: set.about).foregroundStyle(Palette.textTertiary) }
              }
              .font(Tokens.Typography.caption)
              .multilineTextAlignment(.leading)
              .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(Tokens.Space.m)
          }
          .buttonStyle(.selectionRow(chosen: set.id == model.setID))
          .accessibilityElement(children: .combine)
          .accessibilityAddTraits(set.id == model.setID ? [.isButton, .isSelected] : .isButton)
          .accessibilityIdentifier(BacktestID.set)
          Divider().overlay(Palette.separator)
        }
      }
    }
    .scrollEdgeHints()
    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.card, style: .continuous))
    .tickrCard()
  }
}

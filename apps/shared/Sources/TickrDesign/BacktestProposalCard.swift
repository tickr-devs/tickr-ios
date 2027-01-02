import SwiftUI
import TickrKit

/// Rules the AI proposes: what they change, what they made on the days it worked on and on the
/// days it never saw, and the way to see them in the Backtest.
struct BacktestProposalCard: View {
  let chat: BacktestChat
  let proposal: BacktestProposalV1
  /// The rules on the screen when it was asked.
  let asked: [BacktestRuleV1]?
  let opened: @MainActor () -> Void

  /// On the button that shows the rules in the Backtest.
  static let play = "play.fill"

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.large, style: .continuous)
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      Text(verbatim: proposal.title)
        .font(Tokens.Typography.callout.weight(.bold))
        .foregroundStyle(Palette.textPrimary)
      if !proposal.about.isEmpty {
        Text(verbatim: proposal.about).font(Tokens.Typography.caption).foregroundStyle(Palette.textSecondary)
      }
      changes
      results
      Text(Self.words(proposal.verdict)).font(Tokens.Typography.caption).foregroundStyle(Palette.textSecondary)
      if proposal.rules != nil {
        Button { Task { if await chat.open(proposal) { opened() } } } label: {
          Label { Text(BacktestText.aiOpen) } icon: { Image(systemName: Self.play) }
        }
        .buttonStyle(.action(size: .compact, tone: .accent))
        .disabled(chat.opening != nil)
        .accessibilityIdentifier(BacktestID.aiOpen)
      } else {
        InfoCaption(BacktestText.aiNewerRules, tone: .warning)
      }
      if let failure = chat.openFailure {
        ReadFailureNote(BacktestText.aiNotOpened, detail: failure, defersToConnection: false)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .padding(Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .overlay(shape.strokeBorder(Palette.highlight, lineWidth: Tokens.Stroke.thin))
    .accessibilityElement(children: .contain)
  }

  // MARK: What changes

  @ViewBuilder private var changes: some View {
    if let asked, let rules = proposal.rules, let limits = chat.backtest.catalog?.limits {
      let list = BacktestRuleChange.list(from: BacktestRules(asked), to: BacktestRules(rules), limits: limits)
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        if list.isEmpty { Text(BacktestText.aiSameRules).foregroundStyle(Palette.textTertiary) }
        ForEach(list, id: \.limit) { change in
          if let title = BacktestText.title(change.limit) { row(title, change) }
        }
      }
      .font(Tokens.Typography.caption)
    }
  }

  private func row(_ title: LocalizedStringResource, _ change: BacktestRuleChange) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.m) {
      Text(title).foregroundStyle(Palette.textTertiary)
      Spacer(minLength: .zero)
      HStack(spacing: Tokens.Space.s) {
        value(change.was, change.limit).strikethrough().foregroundStyle(Palette.textQuaternary)
        value(change.now, change.limit).fontWeight(.semibold).foregroundStyle(Palette.textPrimary)
      }
      .font(Tokens.Typography.captionMono)
    }
    .accessibilityElement(children: .combine)
  }

  private func value(_ value: String?, _ limit: BacktestLimitV1) -> Text {
    guard let value else { return Text(BacktestText.off) }
    return limit.unit == .flag ? Text(BacktestText.aiOn) : Text(verbatim: BacktestFigures.value(value, unit: limit.unit))
  }

  // MARK: What they made

  private var results: some View {
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .top, spacing: Tokens.Space.s) { both }
      VStack(spacing: Tokens.Space.s) { both }
    }
  }

  @ViewBuilder private var both: some View {
    result(BacktestText.aiWorkedDays(proposal.worked.days), proposal.worked, now: proposal.workedNow)
    result(BacktestText.aiFreshDays(proposal.fresh.days), proposal.fresh, now: proposal.freshNow)
  }

  private func result(
    _ title: LocalizedStringResource, _ made: BacktestBriefV1, now: BacktestBriefV1
  ) -> some View {
    let net = made.netUsd.value
    return VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(title)
      Text(verbatim: Money.signedWholeUSD(net))
        .font(Tokens.Typography.figure)
        .foregroundStyle(Tone.result(net, fractionDigits: 0).text)
      Text(BacktestText.buys(made.buys))
      Text(BacktestText.aiNow(Money.signedWholeUSD(now.netUsd.value)))
    }
    .font(Tokens.Typography.caption)
    .foregroundStyle(Palette.textTertiary)
    .frame(minWidth: Tokens.Backtest.proposalHalf, maxWidth: .infinity, alignment: .leading)
    .padding(Tokens.Space.s)
    .background(Palette.chipFill, in: RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous))
    .accessibilityElement(children: .combine)
  }

  static func words(_ verdict: BacktestVerdict) -> LocalizedStringResource {
    switch verdict {
    case .noBuys: BacktestText.aiNoBuys
    case .loses: BacktestText.aiLoses
    case .lucky: BacktestText.aiLucky
    case .worse: BacktestText.aiWorse
    case .better: BacktestText.aiBetter
    case .other: BacktestText.aiOther
    }
  }
}

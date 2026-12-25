import SwiftUI
import TickrKit

/// Under a refused entry's cause: whose rule it was ("Your limit", "Bot rule") and its value
/// beside the limit ("Quote 8.4 s old, limit 5 s" of one entry, "Limit 2%, up to 3.1% today" of a
/// count). Either may be missing; with neither there is no line.
public struct RefusedRuleLine: View {
  let owner: RuleOwner?
  let value: String?

  public init(owner: RuleOwner?, value: String?) {
    self.owner = owner
    self.value = value
  }

  public var body: some View {
    if owner != nil || value != nil {
      ChipFlow {
        if let owner {
          Badge(keepingCase: owner.title, tone: owner == .you ? .info : .neutral)
        }
        if let value {
          Text(verbatim: value)
            .font(Tokens.Typography.annotation)
            .foregroundStyle(Palette.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
    }
  }
}

/// The symbols one rule refused, each with its times and how often: "WXYZ 10:38–10:52 ×5".
public struct RefusedSymbolsList: View {
  let symbols: [RefusedSymbol]

  public init(_ symbols: [RefusedSymbol]) {
    self.symbols = symbols
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      ForEach(symbols) { refused in
        // One line while it fits, else the parts wrap.
        ViewThatFits(in: .horizontal) {
          HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
            name(refused)
            times(refused)
            Spacer(minLength: Tokens.Space.s)
            repeats(refused)
          }
          ChipFlow {
            name(refused)
            times(refused)
            repeats(refused)
          }
        }
        .accessibilityElement(children: .combine)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func name(_ refused: RefusedSymbol) -> some View {
    SymbolText(refused.symbol)
      .font(Tokens.Typography.captionMono.bold())
      .foregroundStyle(Palette.textPrimary)
  }

  private func times(_ refused: RefusedSymbol) -> some View {
    Text(verbatim: refused.times)
      .font(Tokens.Typography.captionMono)
      .foregroundStyle(Palette.textTertiary)
  }

  private func repeats(_ refused: RefusedSymbol) -> some View {
    Text(refused.repeats)
      .font(Tokens.Typography.captionMono.bold())
      .foregroundStyle(Palette.textPrimary)
  }
}

/// "22 blocked by 5 rules ›" over a day's list of signals not taken: the way to their count by
/// rule. Nothing on a day without a refusal.
public struct RefusedTally: View {
  let signals: [SkippedSignalV1]
  let action: () -> Void

  public init(_ signals: [SkippedSignalV1], action: @escaping () -> Void) {
    self.signals = signals
    self.action = action
  }

  public var body: some View {
    if let tally = RefusalCount.tally(signals) {
      Button(action: action) {
        HStack(spacing: Tokens.Space.s) {
          Text(tally)
            .font(Tokens.Typography.callout.weight(.semibold))
            .foregroundStyle(Palette.textPrimary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .contentTransition(.numericText())
          Spacer(minLength: Tokens.Space.s)
          Chevron()
            .foregroundStyle(Palette.textTertiary)
        }
        .touchTarget()
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
    }
  }
}

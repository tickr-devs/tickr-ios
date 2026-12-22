import SwiftUI
import TickrKit

// The live-trading readiness card's pieces on both apps (GET /readiness, boards MacGateAlerts and
// IOSGateAlerts). Each app puts them in its own card; everything they say comes from
// `ReadinessCard`. They show, and turn nothing on.

extension ReadinessCard {
  /// Amber while a check is left, green once every one passed.
  public var tone: Tone { ready ? .profit : .warning }
}

extension ReadinessCard.Row {
  /// Green passed, red failed, neutral when the bot could not tell; a count on its way is amber.
  var tone: Tone {
    switch check.state {
    case .pass: .profit
    case .fail: progress == nil ? .loss : .warning
    case .unknown: .neutral
    }
  }

  var symbol: String {
    switch check.state {
    case .pass: Symbols.passed
    case .fail: progress == nil ? Symbols.failed : Self.countingSymbol
    case .unknown: Self.unknownSymbol
    }
  }

  /// Symbol of a count on its way ("3 / 5" clean days).
  static let countingSymbol = "clock.fill"
  /// Symbol of a check the bot could prove neither way.
  static let unknownSymbol = "questionmark.circle.fill"
}

/// Paper | live with the bot's environment raised; the other mode is locked, as nothing in the
/// apps changes it. The demo day and an unknown name raise neither.
public struct TradingModeSwitch: View {
  let current: BotEnvironment?

  public init(_ current: BotEnvironment?) { self.current = current }

  public var body: some View {
    SegmentSwitch<BotEnvironment?>(options: [
      .init(BotEnvironment.sandbox, title: Text(BotEnvironment.sandbox.title), locked: current == .production),
      .init(BotEnvironment.production, title: Text(BotEnvironment.production.title), locked: current != .production),
    ], shown: current)
    .accessibilityLabel(Text(ReadinessText.tradingMode))
  }
}

/// The card's figure: "1 of 6".
public struct ReadinessCount: View {
  let card: ReadinessCard

  public init(_ card: ReadinessCard) { self.card = card }

  public var body: some View {
    Text(ReadinessText.count(card.passed, card.rows.count))
      .font(Tokens.Typography.heading)
      .monospacedDigit()
      .foregroundStyle(card.tone.text)
      .contentTransition(.numericText())
      .fixedSize()
  }
}

/// How far the checks are as a bar and, under it, the first one that has not passed.
public struct ReadinessNext: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  let card: ReadinessCard

  public init(_ card: ReadinessCard) { self.card = card }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      MeterBar(fraction: card.fraction, tone: card.tone)
      if let next = card.next {
        let layout = typeSize.stacksRows
          ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.xxs))
          : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Tokens.Space.s))
        layout {
          VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
            Text(ReadinessText.next)
              .font(Tokens.Typography.caption)
              .foregroundStyle(Palette.textTertiary)
            Text(next.title)
              .font(Tokens.Typography.body.weight(.semibold))
              .foregroundStyle(Palette.textPrimary)
          }
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity, alignment: .leading)
          Text(verbatim: next.value())
            .font(Tokens.Typography.calloutMono)
            .foregroundStyle(next.tone.text)
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
      }
    }
  }
}

/// Every check in the bot's order: its state as a tile, its name and what the bot found.
public struct ReadinessRows: View {
  /// Width of a counted check's own bar, in points; it stands only where the row is not stacked.
  static let barWidth: CGFloat = 56

  @Environment(\.dynamicTypeSize) private var typeSize
  let card: ReadinessCard

  public init(_ card: ReadinessCard) { self.card = card }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      ForEach(card.rows) { row in
        if row.id > 0 { Divider().overlay(Palette.separator) }
        SystemRow(row.title, symbol: row.symbol, health: .unknown, tone: row.tone, note: nil) {
          HStack(spacing: Tokens.Space.s) {
            if let progress = row.progress, !typeSize.stacksRows {
              MeterBar(fraction: progress, tone: row.tone)
                .frame(width: Self.barWidth)
                .accessibilityHidden(true)
            }
            Text(verbatim: row.value()).foregroundStyle(row.tone.text)
          }
        }
      }
    }
  }
}

/// The owner's approval as a tile and a word, with the day it was signed or why it is refused.
public struct ApprovalState: View {
  let approval: ReadinessCard.Approval

  /// Symbol of an approval not signed yet.
  static let notSignedSymbol = "minus"

  public init(_ approval: ReadinessCard.Approval) { self.approval = approval }

  public var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.m) {
      SymbolTile(symbol, ink: tone.text, fill: tone.fill.opacity(Tokens.Opacity.wash))
      VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
        Text(title)
          .font(Tokens.Typography.heading)
          .foregroundStyle(Palette.textPrimary)
        if let line {
          Text(verbatim: line)
            .font(Tokens.Typography.callout)
            .foregroundStyle(Palette.textTertiary)
        }
      }
      .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .combine)
  }

  private var tone: Tone {
    switch approval {
    case .notSigned: .neutral
    case .signed: .profit
    case .notValid: .loss
    }
  }

  private var symbol: String {
    switch approval {
    case .notSigned: Self.notSignedSymbol
    case .signed: Symbols.passed
    case .notValid: Symbols.failed
    }
  }

  private var title: LocalizedStringResource {
    switch approval {
    case .notSigned: ReadinessText.approvalNotSigned
    case .signed: ReadinessText.approvalSigned
    case .notValid: ReadinessText.approvalNotValid
    }
  }

  private var line: String? {
    switch approval {
    case .notSigned: nil
    case .signed(let day): day?.dayText()
    case .notValid(let cause): cause
    }
  }
}

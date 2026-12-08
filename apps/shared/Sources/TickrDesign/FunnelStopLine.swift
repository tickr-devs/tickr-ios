import SwiftUI
import TickrKit

// MARK: - the look of each kind of stop

extension FunnelStops.Kind {
  /// The bot watches the stop: an eye.
  public static let botSymbol = "eye"
  /// The broker refused the stop: a warning triangle.
  public static let refusedSymbol = "exclamationmark.triangle"
  /// The trade closed before its stop was confirmed: a clock.
  public static let closedUnconfirmedSymbol = "clock"

  /// The chip's and the headline's symbol: the broker's shield with a check, the bot's eye, a
  /// refused stop's triangle, the waiting hourglass, a clock for a trade that closed unconfirmed,
  /// the unknown shield.
  public var symbol: String {
    switch self {
    case .broker: StopState.verifiedSymbol
    case .bot: Self.botSymbol
    case .refused: Self.refusedSymbol
    case .waiting: StopState.pendingSymbol
    case .closedUnconfirmed: Self.closedUnconfirmedSymbol
    case .unknown: StopState.unknownSymbol
    }
  }

  /// Green at the broker, teal by the bot, red refused or unknown, amber waiting or unconfirmed.
  public var tone: Tone {
    switch self {
    case .broker: .profit
    case .bot: .accent
    case .refused, .unknown: .loss
    case .waiting, .closedUnconfirmed: .warning
    }
  }
}

// MARK: - the line

/// The funnel's line on the day's stops (board PFunnelStops, variant A): a short headline with its
/// symbol ("9 bought · all protected" in green, or the worst problem in its colour), and under it
/// a chip per kind of stop, a problem's first, followed by `footnote` ("from 2,659 found today").
/// The chips wrap; no text is cut. iPhone Home's funnel and the Overview's live flow use it.
public struct FunnelStopLine: View {
  let stops: FunnelStops
  let footnote: Text
  let pending: Bool

  /// `pending`: the figures are still being read and stand as a skeleton.
  public init(_ stops: FunnelStops, footnote: Text, pending: Bool = false) {
    self.stops = stops
    self.footnote = footnote
    self.pending = pending
  }

  public var body: some View {
    let problem = stops.problem
    let tone = problem?.kind.tone ?? .profit
    // A row's gap between the headline and the chips: the chips read as their own row.
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      Label {
        Text(stops.headline)
          .foregroundStyle(problem == nil ? Palette.textPrimary : tone.text)
      } icon: {
        Image(systemName: problem?.kind.symbol ?? StopState.verifiedSymbol)
          .foregroundStyle(tone.text)
      }
      .font(Tokens.Typography.subheadline.weight(.semibold))
      .fixedSize(horizontal: false, vertical: true)
      ChipFlow(spacing: Tokens.Space.xs) {
        ForEach(stops.chips) { chip in
          FunnelStopChip(chip)
        }
        footnote
          .font(Tokens.Typography.footnote)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize(horizontal: false, vertical: true)
      }
      .skeleton(pending)
    }
    .accessibilityElement(children: .combine)
  }
}

/// One chip of the stop line: the kind's symbol, its count in bold and its words, on the kind's
/// wash and outline ("✓ **8** at broker").
public struct FunnelStopChip: View {
  let chip: FunnelStops.Chip

  public init(_ chip: FunnelStops.Chip) {
    self.chip = chip
  }

  public var body: some View {
    HStack(spacing: Tokens.Space.xs) {
      Image(systemName: chip.kind.symbol)
      Text(AttributedString(localized: FunnelStopText.chip(chip.kind, count: chip.count)))
        .monospacedDigit()
    }
    .font(Tokens.Typography.caption)
    .foregroundStyle(chip.kind.tone.text)
    .fixedSize()
    .chipFace(selected: true, tone: chip.kind.tone, small: true)
  }
}

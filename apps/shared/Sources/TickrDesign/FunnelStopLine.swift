import SwiftUI
import TickrKit

// MARK: - the look of each kind of stop

extension FunnelStops.Kind {
  /// The bot watches the stop: an eye.
  public static let botSymbol = "eye"
  /// The broker refused the stop: a warning triangle.
  public static let refusedSymbol = "exclamationmark.triangle"
  /// No stop to speak of (nothing open, or nothing said of it): a plain check, never a shield.
  public static let noneSymbol = "checkmark"

  /// The chip's and the headline's symbol: the broker's shield with a check, the bot's eye, a
  /// refused stop's triangle, the waiting hourglass, the unknown shield.
  public var symbol: String {
    switch self {
    case .broker: StopState.verifiedSymbol
    case .bot: Self.botSymbol
    case .refused: Self.refusedSymbol
    case .missing: StopState.missingSymbol
    case .waiting: StopState.pendingSymbol
    case .unknown: StopState.unknownSymbol
    }
  }

  /// Green at the broker, teal by the bot, red refused, missing or unknown, amber waiting.
  public var tone: Tone {
    switch self {
    case .broker: .profit
    case .bot: .accent
    case .refused, .missing, .unknown: .loss
    case .waiting: .warning
    }
  }
}

// MARK: - the line

/// The funnel's line on the day's buys and open stops: a short headline with its symbol
/// ("11 bought · 1 open, protected", or the worst problem in its colour), and under it a chip per
/// kind of open position's stop, a problem's first, followed by `footnote` ("from 2,659 found today").
/// The chips wrap; no text is cut. iPhone Home's funnel uses it; the Mac and wide-iPad flow card
/// puts the same line in its title row (`FunnelStopTitleLine`).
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
    // A row's gap between the headline and the chips: the chips read as their own row.
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      FunnelStopHeadline(stops)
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

/// The stop line's headline: the worst problem's symbol and words in its colour, the shield and
/// "11 bought · 1 open, protected", or a plain check and "8 bought · none open now".
struct FunnelStopHeadline: View {
  let stops: FunnelStops

  init(_ stops: FunnelStops) {
    self.stops = stops
  }

  var body: some View {
    let problem = stops.problem
    let tone = problem?.kind.tone ?? .profit
    Label {
      Text(stops.headline)
        .foregroundStyle(problem == nil ? Palette.textPrimary : tone.text)
    } icon: {
      Image(systemName: problem?.kind.symbol ?? (stops.chips.isEmpty ? FunnelStops.Kind.noneSymbol : StopState.verifiedSymbol))
        .foregroundStyle(tone.text)
    }
    .font(Tokens.Typography.subheadline.weight(.semibold))
    .fixedSize(horizontal: false, vertical: true)
  }
}

/// The stop line in one line for a card's title row (board PFlowStopTitle, variant C): the
/// headline, then a chip per kind of stop, a problem's first, then `trailing` (the card's time).
/// In a narrow card the whole line wraps under the title (`CardHeaderLayout`) and its parts wrap
/// across rows; no text is cut.
public struct FunnelStopTitleLine<Trailing: View>: View {
  let stops: FunnelStops
  let trailing: Trailing

  public init(_ stops: FunnelStops, @ViewBuilder trailing: () -> Trailing) {
    self.stops = stops
    self.trailing = trailing()
  }

  public var body: some View {
    ChipFlow(spacing: Tokens.Space.s) {
      FunnelStopHeadline(stops)
      ForEach(stops.chips) { chip in
        FunnelStopChip(chip)
      }
      trailing
    }
    .accessibilityElement(children: .combine)
    // In a card's title row it goes under the title rather than squeeze it into two lines.
    .cardControlYields()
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

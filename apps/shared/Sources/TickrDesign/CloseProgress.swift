import SwiftUI
import TickrKit

/// The close of one position as the bot reports it (`PositionCloseV1`), drawn where the position's
/// protection is (mockup Proposals, "command progress", variant C): a heading with a spinner while
/// the close works, then three steps with a bar each, "Stop off", "Selling N" ("Sold 4 of 10" once
/// part has filled) and "Sold". A stuck close (refused, not filled, held outside the session) turns
/// red or amber, says what happened and that the stop protects the position again: its first step
/// then reads "Stop back on" (or "Stop stays" when the stop was never taken off), done. A close whose
/// stop the broker never confirmed off waits at that first step, amber.
///
/// The steps only follow the bot's status: nothing here guesses a step from time passing.
public struct CloseProgress: View {
  /// Height of a step's bar, in points.
  static let barHeight: CGFloat = 4
  /// Side of the heading's glyph at the default text size, in points; it grows with the text.
  static let glyphSide: CGFloat = 18
  /// The heading's SF Symbol once the broker refused the sale or it did not fill.
  static let failedSymbol = "xmark.circle.fill"
  /// The heading's SF Symbol once the close waits for the regular session.
  static let heldSymbol = "pause.circle.fill"
  /// The steps at which a stuck close waits rather than failed: amber, with `heldSymbol`.
  private static let waiting: Set<CloseStep> = [.held, .stopUnconfirmed]

  @ScaledMetric(relativeTo: .subheadline) private var glyphSide = Self.glyphSide
  @Environment(\.dynamicTypeSize) private var typeSize
  let close: PositionCloseV1
  /// The shares the close sells: those still held and those it already sold.
  let quantity: Decimal

  /// `quantity`: the position's own, which falls with every fill of the close.
  public init(_ close: PositionCloseV1, quantity: Decimal) {
    self.close = close
    self.quantity = close.shares(held: quantity)
  }

  /// Where each of the three steps stands.
  enum Mark: Equatable { case waiting, current, done, failed }

  static func marks(_ step: CloseStep) -> [Mark] {
    switch step {
    case .cancellingStop: return [.current, .waiting, .waiting]
    case .selling: return [.done, .current, .waiting]
    case .refused, .notFilled, .held: return [.done, .failed, .waiting]
    case .stopUnconfirmed: return [.failed, .waiting, .waiting]
    }
  }

  private var tone: Tone {
    switch close.step {
    case .cancellingStop, .selling: return .warning
    case .refused, .notFilled: return .loss
    case .held, .stopUnconfirmed: return .warning
    }
  }

  private var heading: LocalizedStringResource {
    switch close.step {
    case .cancellingStop, .selling: return CloseStepText.closing
    case .refused: return CloseStepText.refused
    case .notFilled: return CloseStepText.notFilled
    case .held: return CloseStepText.held
    case .stopUnconfirmed: return CloseStepText.waits
    }
  }

  private var line: LocalizedStringResource? {
    switch close.step {
    case .cancellingStop, .selling: return nil
    case .refused: return CloseStepText.refusedLine
    case .notFilled: return CloseStepText.notFilledLine
    case .held: return CloseStepText.heldLine
    case .stopUnconfirmed: return CloseStepText.waitsLine(partSold: close.partSold)
    }
  }

  /// The first step: the stop came off, or for a stuck close, that it protects again.
  private var stopLabel: LocalizedStringResource {
    switch close.step {
    case .cancellingStop, .selling: return CloseStepText.stopOff
    case .refused, .notFilled: return CloseStepText.stopBack
    case .held: return CloseStepText.stopKept
    case .stopUnconfirmed: return CloseStepText.stopUnconfirmed
    }
  }

  private var sellingLabel: LocalizedStringResource {
    let sold = close.soldQuantity.value
    if sold > 0 { return CloseStepText.soldOf(Shares.text(sold), Shares.text(quantity)) }
    switch close.step {
    case .cancellingStop, .selling: return CloseStepText.selling(Shares.text(quantity))
    case .refused: return CloseStepText.refusedStep
    case .notFilled: return CloseStepText.notFilledStep
    case .held: return CloseStepText.heldStep
    case .stopUnconfirmed: return CloseStepText.waitsStep
    }
  }

  public var body: some View {
    let marks = Self.marks(close.step)
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      // The glyph stays by the heading's first line however many lines it wraps to.
      // At accessibility sizes the time goes under the heading: beside it, it squeezes the
      // heading until a word breaks ("re-fused") and itself breaks ("14:4 1").
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        glyph
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
          Text(heading)
            .font(Tokens.Typography.subheadlineStrong)
            .foregroundStyle(close.step.stuck ? tone.text : Palette.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
          if typeSize.isAccessibilitySize { startedAt }
        }
        Spacer(minLength: 0)
        if !typeSize.isAccessibilitySize { startedAt }
      }
      // Three in a row; at accessibility sizes a third of the card is too narrow for "Selling 310",
      // as it is for a six-figure count of shares, which would break inside the number: then the
      // steps stack, each with the card's width.
      if typeSize.isAccessibilitySize {
        stacked(marks)
      } else {
        ViewThatFits(in: .horizontal) {
          HStack(alignment: .top, spacing: Tokens.Space.s) { steps(marks) }
          stacked(marks)
        }
      }
      if let line {
        Text(line)
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .animation(Tokens.Motion.standard, value: close)
    .accessibilityElement(children: .combine)
  }

  /// When the close began, one line that never breaks.
  @ViewBuilder
  private var startedAt: some View {
    if let since = close.since?.date {
      Text(verbatim: ClockText.minutes(since))
        .font(Tokens.Typography.captionMono)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize()
    }
  }

  @ViewBuilder
  private var glyph: some View {
    if close.step.stuck {
      Image(systemName: Self.waiting.contains(close.step) ? Self.heldSymbol : Self.failedSymbol)
        .font(Tokens.Typography.subheadlineStrong)
        .foregroundStyle(tone.text)
        .frame(width: glyphSide, height: glyphSide)
    } else {
      // A spinner has no text baseline: it is an overlay of a hidden symbol framed as the stuck
      // glyph is, and an overlay keeps its base's alignment guides, so the row aligns it to the
      // heading's first line exactly as the stuck glyph.
      Image(systemName: Self.failedSymbol)
        .font(Tokens.Typography.subheadlineStrong)
        .hidden()
        .frame(width: glyphSide, height: glyphSide)
        .overlay { Spinner(color: Palette.warningText) }
    }
  }

  private func stacked(_ marks: [Mark]) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) { steps(marks) }
  }

  @ViewBuilder
  private func steps(_ marks: [Mark]) -> some View {
    step(String(localized: stopLabel), marks[0])
    step(String(localized: sellingLabel), marks[1])
    step(String(localized: CloseStepText.sold), marks[2])
  }

  /// The words of a step's label: each stays whole, the line breaks only between them.
  static func words(_ label: String) -> [String] { label.split(separator: " ").map(String.init) }

  private func step(_ label: String, _ mark: Mark) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      Capsule()
        .fill(color(mark))
        .frame(height: Self.barHeight)
      ZStack(alignment: .topLeading) {
        // Never drawn: gives the step the width of its longest word, and the row its least width.
        VStack(spacing: 0) {
          ForEach(Array(Self.words(label).enumerated()), id: \.offset) { _, word in
            Text(verbatim: word).fixedSize()
          }
        }
        .frame(height: 0)
        .hidden()
        Text(verbatim: label)
          .fixedSize(horizontal: false, vertical: true)
          .frame(minWidth: 0, idealWidth: 0, maxWidth: .infinity, alignment: .leading)
      }
      .font(Tokens.Typography.caption.weight(mark == .current ? .semibold : .regular))
      .foregroundStyle(textColor(mark))
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private func color(_ mark: Mark) -> Color {
    switch mark {
    case .waiting: return Palette.separator
    case .current: return Palette.warning
    case .done: return Palette.profit
    case .failed: return tone.fill
    }
  }

  private func textColor(_ mark: Mark) -> Color {
    switch mark {
    case .waiting: return Palette.textQuaternary
    case .current: return Palette.warningText
    case .done: return Palette.profitText
    case .failed: return tone.text
    }
  }
}

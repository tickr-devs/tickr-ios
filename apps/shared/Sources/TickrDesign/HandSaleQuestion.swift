import SwiftUI
import TickrKit

/// A position the broker holds none of (`PositionMismatchV1.brokerHoldsNone`), drawn where the
/// position's protection is (mockup Proposals, "sold by hand", look P1): an amber heading "The
/// broker shows no ABCD", the shares the bot's records hold beside the broker's 0, and "I did not
/// sell it". The held answer that closes the trade ("I sold it · close it") is the screen's own
/// action card under it, as every command's is.
///
/// "I did not sell it" sends nothing: the position stays open with entries paused, the line says
/// that the question goes away by itself once the broker shows the shares again, and "Ask again"
/// brings the question back. The question only follows the bot's status: it goes once the bot
/// no longer reports the disagreement.
public struct HandSaleQuestion: View {
  /// Side of the heading's glyph at the default text size, in points; it grows with the text.
  static let glyphSide: CGFloat = 18
  /// The heading's SF Symbol.
  static let symbol = "exclamationmark.circle.fill"
  /// SF Symbol of the held answer that closes the trade; nonisolated so the Mac command list (not
  /// on the main actor) can name it.
  nonisolated public static let answerSymbol = "checkmark"
  /// SF Symbol at the end of the answer row.
  static let chevron = "chevron.right"

  @ScaledMetric(relativeTo: .subheadline) private var glyphSide = Self.glyphSide
  @Environment(\.dynamicTypeSize) private var typeSize
  let mismatch: PositionMismatchV1
  @Binding var kept: Bool
  /// The held answer "I sold it" is on its way or done: "I did not sell it" then answers nothing.
  let answering: Bool

  /// - Parameters:
  ///   - kept: whether "I did not sell it" was answered (kept by the app model, per symbol).
  ///   - answering: whether the held answer "I sold it" is on its way or done.
  public init(_ mismatch: PositionMismatchV1, kept: Binding<Bool>, answering: Bool) {
    self.mismatch = mismatch
    _kept = kept
    self.answering = answering
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      // The glyph stays by the heading's first line however many lines it wraps to.
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        Image(systemName: Self.symbol)
          .font(Tokens.Typography.subheadlineStrong)
          .foregroundStyle(Palette.warningText)
          .frame(width: glyphSide, height: glyphSide)
        Text(kept ? HandSaleText.kept : HandSaleText.headline(mismatch.symbol))
          .font(Tokens.Typography.subheadlineStrong)
          .foregroundStyle(kept ? Palette.textPrimary : Palette.warningText)
          .fixedSize(horizontal: false, vertical: true)
      }
      // Side by side; one under the other at accessibility text sizes, so a name never breaks
      // inside a word.
      let figures = typeSize.isAccessibilitySize
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.s))
        : AnyLayout(HStackLayout(alignment: .top, spacing: Tokens.Space.s))
      figures {
        figure(HandSaleText.records, Shares.text(mismatch.quantity.value), color: Palette.textPrimary)
        figure(HandSaleText.atBroker, Shares.text(mismatch.brokerQuantity.value), color: Palette.warningText)
      }
      if kept {
        Text(HandSaleText.keptLine(mismatch.symbol))
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.textTertiary)
          .fixedSize(horizontal: false, vertical: true)
        Button { kept = false } label: { Text(HandSaleText.askAgain) }
          .buttonStyle(.borderless)
          .font(Tokens.Typography.caption.weight(.semibold))
      } else {
        Button { kept = true } label: {
          // The answer with what stays so beside it; in a narrow column the second line goes under
          // it, so neither is ever cut.
          HStack(spacing: Tokens.Space.s) {
            ViewThatFits(in: .horizontal) {
              HStack(spacing: Tokens.Space.s) {
                noTitle.fixedSize()
                Spacer(minLength: Tokens.Space.s)
                noTail.fixedSize()
              }
              VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
                noTitle
                noTail
              }
            }
            Spacer(minLength: 0)
            Image(systemName: Self.chevron)
              .font(Tokens.Typography.caption.weight(.semibold))
              .foregroundStyle(Palette.textTertiary)
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(answering)
      }
    }
    .animation(Tokens.Motion.standard, value: kept)
  }

  private var noTitle: some View {
    Text(HandSaleText.no)
      .font(Tokens.Typography.subheadlineStrong)
      .foregroundStyle(Palette.textPrimary)
      .fixedSize(horizontal: false, vertical: true)
  }

  private var noTail: some View {
    Text(HandSaleText.noTail)
      .font(Tokens.Typography.caption)
      .foregroundStyle(Palette.textTertiary)
      .fixedSize(horizontal: false, vertical: true)
  }

  /// One figure: its name over a bold mono value.
  private func figure(_ label: LocalizedStringResource, _ value: String, color: Color) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(label)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
      Text(verbatim: value)
        .font(Tokens.Typography.subheadlineMonoBold)
        .foregroundStyle(color)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

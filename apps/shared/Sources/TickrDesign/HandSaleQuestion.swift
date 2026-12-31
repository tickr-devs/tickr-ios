import SwiftUI
import TickrKit

/// A position the broker holds none of (`PositionMismatchV1.brokerHoldsNone`), drawn where the
/// position's protection is: an amber heading "The broker shows no ABCD" and the shares the bot's
/// records hold beside the broker's 0. The question with both answers stands under the position
/// (`HandSaleChoice`).
///
/// Once the answer was "I did not sell it", the line says that this goes away by itself once the
/// broker shows the shares again, and "Ask again" brings the question back. All of it only follows
/// the bot's status: it goes once the bot no longer reports the disagreement.
public struct HandSaleQuestion: View {
  /// Side of the heading's glyph at the default text size, in points; it grows with the text.
  static let glyphSide: CGFloat = 18
  /// The heading's SF Symbol.
  static let symbol = "exclamationmark.circle.fill"
  /// SF Symbol of the held answer that closes the trade; nonisolated so the Mac command list (not
  /// on the main actor) can name it.
  nonisolated public static let answerSymbol = "checkmark"
  /// SF Symbol of the answer that keeps the position open.
  static let keepSymbol = "xmark"

  @ScaledMetric(relativeTo: .subheadline) private var glyphSide = Self.glyphSide
  @Environment(\.dynamicTypeSize) private var typeSize
  let mismatch: PositionMismatchV1
  @Binding var kept: Bool

  /// `kept`: whether "I did not sell it" was answered (kept by the app model, per symbol).
  public init(_ mismatch: PositionMismatchV1, kept: Binding<Bool>) {
    self.mismatch = mismatch
    _kept = kept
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
      }
    }
    .animation(Tokens.Motion.standard, value: kept)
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

/// "Did you sell it by hand?" and both its answers, one under the other: the held one that closes the
/// trade from the owner's own sale (`sold`, the screen's own command card), then "I did not sell it",
/// a tap that sends nothing and keeps the position open.
public struct HandSaleChoice<Sold: View>: View {
  @Binding var kept: Bool
  /// The held answer is on its way or done: the other one then answers nothing.
  let answering: Bool
  let sold: Sold

  public init(kept: Binding<Bool>, answering: Bool, @ViewBuilder sold: () -> Sold) {
    _kept = kept
    self.answering = answering
    self.sold = sold()
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      Text(HandSaleText.question)
        .font(Tokens.Typography.subheadlineStrong)
        .foregroundStyle(Palette.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, Tokens.Space.xxs)
      sold
      ActionCard(Text(HandSaleText.no), done: Text(HandSaleText.no), consequence: Text(HandSaleText.noLine),
        symbol: HandSaleQuestion.keepSymbol, tone: .neutral) { kept = true }
        .commandOff(answering, nil)
    }
  }
}

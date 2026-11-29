import SwiftUI
import TickrKit

/// A not-clean day's causes as the DayReasons board draws them: one row per cause, a warning
/// glyph, what happened and what it means. No ids and no bot text here: those are in
/// `DayReasonDetails`, behind the card's "Details" link.
public struct DayReasonRows: View {
  let reasons: [DayReason]

  public init(_ reasons: [DayReason]) { self.reasons = reasons }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      ForEach(reasons) { reason in
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          Image(systemName: Symbols.notCleanDay)
            .font(Tokens.Typography.symbolCompact)
            .foregroundStyle(Palette.warningText)
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
            Text(verbatim: reason.title)
              .font(Tokens.Typography.callout.weight(.semibold))
              .foregroundStyle(Palette.textPrimary)
            Text(verbatim: reason.hint)
              .font(Tokens.Typography.caption)
              .foregroundStyle(Palette.textTertiary)
          }
          .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // One phrase for VoiceOver: the title, then the hint.
        .accessibilityElement(children: .combine)
      }
    }
  }
}

/// "Details" of a not-clean day: each cause's title, the bot's own text in mono and the journal
/// entries that show it. In a sheet on the iPhone and iPad, in a popover on the Mac.
public struct DayReasonDetails: View {
  let reasons: [DayReason]

  public init(_ reasons: [DayReason]) { self.reasons = reasons }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.l) {
      ForEach(reasons) { reason in
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
          Text(verbatim: reason.title)
            .font(Tokens.Typography.callout.weight(.semibold))
            .foregroundStyle(Palette.textPrimary)
          Text(verbatim: reason.raw)
            .font(Tokens.Typography.captionMono)
            .foregroundStyle(Palette.textSecondary)
            .textSelection(.enabled)
          if let line = reason.journalLine {
            Text(verbatim: line)
              .font(Tokens.Typography.caption)
              .foregroundStyle(Palette.textTertiary)
          }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
  }
}

/// A not-clean day under its result (board DayReasons): the causes, then "Details", which opens
/// the bot's own text in a sheet (iPhone, iPad) or a popover (Mac). Nothing for any other verdict.
public struct DayReasonsBlock: View {
  let reasons: [DayReason]
  /// Accessibility id of the "Details" link, for the UI tests.
  public static let detailsID = "day-reasons.details"

  public init(_ clean: CleanDay) { reasons = DayReason.list(clean) }

  public var body: some View {
    if !reasons.isEmpty {
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        DayReasonRows(reasons)
        FooterDetail(DayReason.details, endsCard: false, id: Self.detailsID) {
          DayReasonDetails(reasons)
        }
      }
    }
  }
}

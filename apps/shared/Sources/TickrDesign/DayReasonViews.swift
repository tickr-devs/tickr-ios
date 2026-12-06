import SwiftUI
import TickrKit

/// A not-clean recorded day's badge as the one way to its causes (board DayReasons, approved
/// look B): "Needs a look · 2 ›" opens every cause in plain words, a popover from the badge on
/// the Mac and a sheet on the iPhone and iPad. Nothing for any other verdict.
public struct NeedsLookButton: View {
  let clean: CleanDay
  @State private var open = false
  /// Accessibility id of the badge, for the UI tests.
  public static let id = "day-reasons.badge"

  public init(_ clean: CleanDay) { self.clean = clean }

  public var body: some View {
    if clean.verdict == .notClean {
      Button { open = true } label: {
        Badge(verbatim: DayReason.link(clean), color: Palette.warningText).touchReach()
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier(Self.id)
      .accessibilityAddTraits(open ? .isSelected : [])
      #if os(macOS)
      .popover(isPresented: $open, arrowEdge: .bottom) { sheet().inPopover() }
      #else
      .sheet(isPresented: $open) { sheet() }
      #endif
    }
  }

  /// Built only when it opens.
  private func sheet() -> CardSheet<DayReasonList> {
    let shown = $open
    let reasons = DayReason.list(clean)
    return CardSheet(title: DayReason.sheetTitle(clean), subtitle: nil, close: { shown.wrappedValue = false },
      rows: { DayReasonList(reasons) })
  }
}

/// Every cause of a not-clean day: a warning glyph and its title, what it means, its facts in a
/// grid of two columns, and "Every time, N ›" when it happened more than once.
public struct DayReasonList: View {
  let reasons: [DayReason]

  public init(_ reasons: [DayReason]) { self.reasons = reasons }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xl) {
      ForEach(reasons) { reason in
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
          Label {
            Text(verbatim: reason.title)
              .font(Tokens.Typography.callout.weight(.semibold))
              .foregroundStyle(Palette.textPrimary)
          } icon: {
            Image(systemName: Symbols.notCleanDay)
              .font(Tokens.Typography.symbolCompact)
              .foregroundStyle(Palette.warningText)
          }
          Text(verbatim: reason.hint)
            .font(Tokens.Typography.caption)
            .foregroundStyle(Palette.textSecondary)
          if !reason.facts.isEmpty { DayReasonFacts(reason.facts) }
          if reason.occurrences.count > 1 {
            FooterDetail(DayReason.everyTime, count: reason.occurrences.count, endsCard: false) {
              DayReasonOccurrences(reason.occurrences)
            }
          }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
    }
  }
}

/// A cause's facts, two to a row, each a small label over its value.
struct DayReasonFacts: View {
  let facts: [DayReason.Fact]
  /// Two facts to a row, as the board draws them.
  static let columns = 2

  init(_ facts: [DayReason.Fact]) { self.facts = facts }

  var body: some View {
    let column = GridItem(.flexible(), spacing: Tokens.Space.s, alignment: .topLeading)
    return LazyVGrid(columns: Array(repeating: column, count: Self.columns), alignment: .leading, spacing: Tokens.Space.s) {
      ForEach(facts) { fact in
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          CardLabel(fact.label)
          Text(verbatim: fact.value)
            .font(Tokens.Typography.calloutMono.weight(.semibold))
            .foregroundStyle(Palette.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Tokens.Space.s)
        .background(Palette.surfaceSunken, in: RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous))
        .accessibilityElement(children: .combine)
      }
    }
  }
}

/// Every time a cause happened, one row each: "11:02  ABCD  until 11:03".
struct DayReasonOccurrences: View {
  let occurrences: [DayReason.Occurrence]

  init(_ occurrences: [DayReason.Occurrence]) { self.occurrences = occurrences }

  var body: some View {
    ForEach(occurrences) { occurrence in
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.m) {
        Text(verbatim: occurrence.time)
          .foregroundStyle(Palette.textTertiary)
        if let symbol = occurrence.symbol {
          Text(verbatim: symbol)
            .fontWeight(.semibold)
            .foregroundStyle(Palette.textPrimary)
        }
        Spacer(minLength: Tokens.Space.s)
        if let until = occurrence.until {
          Text(verbatim: until)
            .foregroundStyle(Palette.textQuaternary)
        }
      }
      .font(Tokens.Typography.calloutMono)
      .padding(.vertical, Tokens.Space.xs)
      .accessibilityElement(children: .combine)
      Divider().overlay(Palette.separator)
    }
  }
}

/// The owner's own trades of a recorded day, a plain grey line, never a warning: "Your own
/// trades in the account: SOFI, UK." Nothing when there were none.
public struct OwnTradesLine: View {
  let text: String?

  public init(_ clean: CleanDay) { text = DayReason.ownTrades(clean) }

  public var body: some View {
    if let text {
      Label {
        Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
      } icon: {
        Image(systemName: Symbols.ownTrades)
      }
      .font(Tokens.Typography.caption)
      .foregroundStyle(Palette.textTertiary)
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

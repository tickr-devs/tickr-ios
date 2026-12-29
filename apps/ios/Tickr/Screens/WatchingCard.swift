import SwiftUI
import TickrDesign
import TickrKit

/// "Watching closely": the symbols the strategy is nearest to entering, each with its verdict, the
/// check that decided it and how close that check is to passing. The closest few here; the card's
/// footer link "Show all N ›" (`CardFooterLink`, as on the Mac) opens every row the bot sent in a
/// sheet (`WatchingSheet`).
struct WatchingCard: View {
  let watching: WatchingV1?
  /// The strip of a failed read (board CardStale); nil while the reads answer.
  let stale: CardStale?
  /// Retry on the strip: reads the rows again; true when it answered.
  let retry: @MainActor @Sendable () async -> Bool
  @State private var showsAll = false

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      CardLabel(L10n.Watching.title)
      if let watching {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          if watching.rows.isEmpty {
            Text(L10n.Watching.none)
              .font(Tokens.Typography.callout)
              .foregroundStyle(Palette.textTertiary)
          }
          // The strip dims the whole list while a refresh failed; the rows stay as drawn.
          ForEach(WatchingList.top(watching.rows), id: \.symbol) { row in
            WatchingRow(row: row, current: true)
          }
        }
        .staleDimmed(stale)
        let rows = WatchingList.top(watching.rows)
        if WatchingList.hasMore(watching.rows) {
          CardFooterLink(L10n.Watching.showAll, count: watching.rows.count,
            hint: watching.total > rows.count ? L10n.Watching.closestOf(rows.count, watching.total) : nil) {
            showsAll = true
          }
        }
      } else if stale == nil {
        Skeleton(L10n.Common.loading) { SkeletonRows(Tokens.Loading.fewRows, badge: true) }
      }
      CardStaleStrip(stale, retry: retry)
    }
    .padding(Tokens.Space.l)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tickrCard()
    .sheet(isPresented: $showsAll) {
      // The card's own rows, so the sheet follows each new read while it is open.
      WatchingSheet(watching: watching, current: stale == nil)
    }
  }
}

struct WatchingRow: View {
  let row: WatchingRowV1
  /// False while a refresh failed and the row is the last read: its bar is dimmed.
  let current: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      RowStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        SymbolText(row.symbol)
          .font(Tokens.Typography.calloutMono.bold())
          .foregroundStyle(Palette.textPrimary)
          .fixedSize()
        // The verdict as every verdict tag on both apps: a `Badge` (WATCH in blue).
        Badge(row.verdict.title, color: row.verdict.color)
        Spacer(minLength: 0)
        // The symbol's live bid, as every other place shows it (the check below is the decision's
        // own measurement, once a minute).
        if let live = Container.shared.appModel().livePrice(row.symbol) {
          Text(verbatim: Money.price(live.bid))
            .font(Tokens.Typography.captionMono)
            .foregroundStyle(Palette.textPrimary)
            .contentTransition(.numericText())
            .accessibilityLabel(Text(L10n.Activity.hintBid))
            .accessibilityValue(Text(verbatim: Money.price(live.bid)))
        }
        Text(verbatim: Format.time(row.at.date))
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textQuaternary)
      }
      // The check's name, then where the measured value stands against what it needs
      // (`WatchingCheck`: never a comparison the record contradicts); without a failed check,
      // what the record holds and lacks. Wraps rather than cutting the figures.
      PartsText(verbatim: [WatchingCheck.title(row), WatchingCheck.state(row, prices: .money)].compactMap { $0 }
        .joined(separator: Format.separator))
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
      if let share = WatchingCheck.progress(row) {
        // As on the board: a thin bar that grows in, and to each new closeness the bot measures;
        // for a check against the trigger it runs from the invalidation to the trigger.
        GeometryReader { proxy in
          ZStack(alignment: .leading) {
            Capsule().fill(Palette.separator)
            Capsule()
              .fill(current ? row.verdict.color : Palette.textQuaternary)
              .frame(width: proxy.size.width * share)
              .grows(with: share)
          }
        }
        .frame(height: Tokens.Size.barThin)
        .accessibilityElement()
        .accessibilityLabel(Text(L10n.Watching.closeness))
        .accessibilityValue(Text(share, format: .percent.precision(.fractionLength(0))))
        .accessibilityHint(Text(verbatim: WatchingCheck.scale(row, prices: .money) ?? String()))
      } else if let cause = WatchingCheck.unmeasured(row) {
        Text(verbatim: cause)
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textQuaternary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .accessibilityElement(children: .combine)
  }
}

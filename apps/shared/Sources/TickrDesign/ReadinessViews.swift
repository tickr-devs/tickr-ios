import SwiftUI
import TickrKit

// The checks before live trading as both apps' Settings draw them (GET /readiness): the content of the
// trading mode card. Everything they say comes from `ReadinessCard`. Turning live trading on and off is
// in LiveTradingViews.swift.

extension ReadinessCard {
  /// Amber while a check is left, green once every one passed.
  var tone: Tone { ready ? .profit : .warning }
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

/// The trading mode card's content: paper | live with the bot's environment raised, how many of the
/// checks passed, the next one, and "Show all" which unfolds every check in place. Live is locked
/// while a check is left; a press on it says which. Once the bot says it can be turned on (`live`), a
/// press on it asks, and while it is on the card shows that, and turns it off, in place of the checks.
/// A bot that serves no checks leaves the switch alone.
public struct TradingModePanel: View {
  /// Accessibility id of "Show all", for the UI tests.
  public static let showAllID = "settings-readiness-show-all"

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let current: BotEnvironment?
  let card: ReadinessCard?
  let error: String?
  let live: LiveControl?
  @State private var showsAll = false
  @State private var explains = false
  @State private var question: LiveQuestion?

  /// `current`: nil for an environment the app does not know, which raises neither mode.
  /// `error`: why the checks could not be read, if they could not. `live`: nil from a bot that
  /// cannot switch live trading.
  public init(_ current: BotEnvironment?, card: ReadinessCard?, error: String?, live: LiveControl? = nil) {
    self.current = current?.tradingMode
    self.card = card
    self.error = error
    self.live = live
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      modes
        .accessibilityLabel(Text(ReadinessText.tradingMode))
        // A later read can leave nothing to explain (it failed, or every check passed): never an empty list.
        .onChange(of: explain == nil) { _, nothing in if nothing { explains = false } }
        // So can a question: the card could not be read, or another device answered it.
        .onChange(of: question.map { live?.card.asks($0) == true }) { _, asks in if asks == false { question = nil } }
        .sheet(item: $question) { asked in
          if let live { LiveQuestionSheet(question: asked, control: live) { question = nil } }
        }
        #if os(macOS)
        .popover(isPresented: $explains, arrowEdge: .bottom) { lockedSheet.inPopover() }
        #else
        .sheet(isPresented: $explains) { lockedSheet }
        #endif
      if let live, live.showsState {
        LiveStateRows(control: live) { question = $0 }
      } else if let card {
        ReadinessSummary(card, namesNext: !showsAll)
        if showsAll { ReadinessRows(card.rows) }
        toggle(card.rows.count)
      } else if let error {
        ReadFailureNote(ReadinessText.readFailed, detail: error)
      }
    }
  }

  /// Paper | live: a press asks where the bot can switch; else the switch only shows, live locked
  /// before it was ever on.
  private var modes: SegmentSwitch<BotEnvironment?> {
    guard let live, live.card.state != .locked else {
      return SegmentSwitch(options: options(locked: true), shown: current, onLocked: explain)
    }
    guard live.card.state == .ready || live.card.canTurnOff else {
      return SegmentSwitch(options: options(locked: false), shown: current)
    }
    // While it is being turned on, live is raised already and paper takes it back at once.
    if live.card.state == .starting {
      return SegmentSwitch(options: options(locked: false), selection: Binding(get: { BotEnvironment.production },
        set: { pressed in
          if pressed == .sandbox, !live.live.busy { Task { await live.turnOff() } }
        }))
    }
    return SegmentSwitch(options: options(locked: false), selection: Binding(get: { current }, set: { pressed in
      if pressed == .production, live.card.state == .ready { question = .on }
      if pressed == .sandbox, current != .sandbox, live.card.canTurnOff { question = .off }
    }))
  }

  private func options(locked: Bool) -> [SegmentSwitch<BotEnvironment?>.Option] {
    [
      .init(BotEnvironment.sandbox, title: Text(BotEnvironment.sandbox.title), locked: locked && current == .production,
        dot: .accent),
      .init(BotEnvironment.production, title: Text(BotEnvironment.production.title),
        locked: locked && current != .production, dot: .loss),
    ]
  }

  /// Why live is locked: the open checks. A popover on the Mac, a sheet on iOS, as `FooterDetail`.
  private var lockedSheet: CardSheet<ReadinessRows> {
    CardSheet(title: ReadinessText.lockedTitle, subtitle: ReadinessText.lockedBody, close: { explains = false },
      rows: { ReadinessRows(card?.open ?? []) })
  }

  /// Only locked live, with a check left, has something to explain.
  private var explain: (() -> Void)? {
    guard current != .production, let card, !card.open.isEmpty else { return nil }
    return { explains = true }
  }

  private func toggle(_ count: Int) -> some View {
    Button {
      withAnimation(reduceMotion ? nil : Tokens.Motion.quick) { showsAll.toggle() }
    } label: {
      HStack(spacing: Tokens.Space.s) {
        if showsAll {
          Text(ReadinessText.showFewer)
        } else {
          Text(ListWords.showAll)
          Text(count, format: .number)
        }
        ExpandChevron(open: showsAll)
      }
      .font(Tokens.Typography.footerLink)
      .foregroundStyle(Palette.infoText)
      .frame(maxWidth: .infinity, minHeight: Tokens.Size.footerLink, alignment: .leading)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityIdentifier(Self.showAllID)
  }
}

/// "Ready for live trading", "1 of 6", how far that is as a bar and the first check that has not
/// passed.
struct ReadinessSummary: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  let card: ReadinessCard

  /// False while every check is unfolded under it, the next one among them.
  let namesNext: Bool

  init(_ card: ReadinessCard, namesNext: Bool) {
    self.card = card
    self.namesNext = namesNext
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      HStack(spacing: Tokens.Space.s) {
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          Text(ReadinessText.title)
            .font(Tokens.Typography.caption)
            .foregroundStyle(Palette.textTertiary)
          Text(ReadinessText.count(card.passed, card.rows.count))
            .font(Tokens.Typography.heading)
            .monospacedDigit()
            .foregroundStyle(card.tone.text)
            .contentTransition(.numericText())
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        if card.ready { Badge(ReadinessText.ready, tone: .profit) }
      }
      .accessibilityElement(children: .combine)
      MeterBar(fraction: card.fraction, tone: card.tone)
      if namesNext, let next = card.next {
        let layout = typeSize.stacksRows
          ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.xxs))
          : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: Tokens.Space.s))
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

/// Checks in the bot's order: each one's state as a tile, its name and what the bot found.
struct ReadinessRows: View {
  /// Width of a counted check's own bar, in points; it stands only where the row is not stacked.
  static let barWidth: CGFloat = 56

  @Environment(\.dynamicTypeSize) private var typeSize
  let rows: [ReadinessCard.Row]

  init(_ rows: [ReadinessCard.Row]) { self.rows = rows }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      ForEach(rows) { row in
        if row.id != rows.first?.id { Divider().overlay(Palette.separator) }
        SystemRow(row.title, symbol: row.symbol, health: .unknown, tone: row.tone, note: nil) {
          HStack(spacing: Tokens.Space.s) {
            if let progress = row.progress, !typeSize.stacksRows {
              MeterBar(fraction: progress, tone: row.tone)
                .frame(width: Self.barWidth)
                .accessibilityHidden(true)
            }
            Text(verbatim: row.value()).foregroundStyle(row.tone.text)
          }
          // Beside its name the value keeps one line; the name wraps in what is left.
          .fixedSize(horizontal: !typeSize.stacksRows, vertical: true)
        }
      }
    }
  }
}

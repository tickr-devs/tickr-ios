import SwiftUI
import TickrDesign
import TickrKit

/// The Chart's right rail (mockup MacChart): the symbols to chart (open positions, waiting
/// symbols, the screeners' first ones), what the bot decided at the pointed candle, and the shown
/// symbol's open position. A fixed width; it scrolls on its own when taller than the window.
struct ChartRail: View {
  @Environment(AppModel.self) private var model
  let symbol: String?
  /// Symbols the chart can show; the list offers the ones among them.
  let symbols: [String]
  let pick: (String) -> Void
  let plot: ChartPlot?
  let pointer: ChartPointer
  let decisions: DecisionsV1?
  let error: String?
  let showsDay: Bool
  let position: PositionRow?

  /// Width of the rail, in points: narrow enough that at the window's least width the chart keeps
  /// most of the room.
  static let width: CGFloat = 240
  /// Most screener candidates the list shows.
  static let candidateLimit = 5

  var body: some View {
    ScrollView {
      VStack(spacing: Tokens.Space.m) {
        SymbolList(
          rows: rows, positions: model.positions.count, symbol: symbol, pick: pick)
        ChartExplainCard(
          symbol: symbol, plot: plot, pointer: pointer, decisions: decisions, error: error, showsDay: showsDay)
        if let position {
          PositionCard(row: position, status: model.status, current: model.standingStatus != nil)
        }
      }
    }
    .scrollEdgeHints()
    // A fixed least and largest size, whatever the content: a pane that reported the size of its
    // rows (wrapped texts, a spinner, then the list) resized the window's columns inside AppKit's
    // layout pass, and on macOS 27 AppKit threw ("needs another Update Constraints in Window
    // pass").
    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
  }

  /// Open positions first, then the symbols the strategy is watching, then the screeners'
  /// candidates not listed yet.
  private var rows: [SymbolList.Row] {
    var seen = Set<String>()
    var rows: [SymbolList.Row] = []
    for row in model.positions where seen.insert(row.id).inserted {
      let verified = row.position.stop.state.isProtected
      let old = verified && model.standingStatus == nil
      let note = row.stop.map {
        old ? L10n.Risk.slotStop(Format.price($0))
          : verified ? L10n.Chart.railStop(Format.price($0)) : L10n.Chart.railStopUnverified(Format.price($0))
      }
      rows.append(SymbolList.Row(symbol: row.id, kind: .position, note: note,
        old: old ? model.stopTitle(row.position) : nil))
    }
    for watched in model.watching?.rows ?? [] where watched.verdict == .watch && seen.insert(watched.symbol).inserted {
      rows.append(SymbolList.Row(
        symbol: watched.symbol, kind: .watch, note: L10n.Chart.railSince(Format.marketMinute(watched.at.date))))
    }
    for chip in Self.candidates(model.flow) where seen.insert(chip.symbol).inserted {
      rows.append(SymbolList.Row(symbol: chip.symbol, kind: .candidate, note: Self.screenerNote(chip)))
    }
    return rows.filter { symbols.contains($0.symbol) }
  }

  /// Symbols the strategy is watching (its latest verdict is WATCH).
  static func watched(_ watching: WatchingV1?) -> [String] {
    (watching?.rows ?? []).filter { $0.verdict == .watch }.map(\.symbol)
  }

  /// The screeners' symbols the universe admitted, at most `candidateLimit`.
  static func candidates(_ flow: FlowV1?) -> [FlowChipV1] {
    Array((flow?.chips ?? []).filter { $0.excludedCause == nil }.prefix(candidateLimit))
  }

  /// "gainers +16.6%": the candidate's first screener and its change from the previous close.
  private static func screenerNote(_ chip: FlowChipV1) -> LocalizedStringResource? {
    guard let source = chip.sources.first else { return nil }
    let name = switch source {
    case .gainers: String(localized: L10n.Chart.sourceGainers)
    case .losers: String(localized: L10n.Chart.sourceLosers)
    case .topActives: String(localized: L10n.Chart.sourceActives)
    }
    let change = chip.changePct.map {
      Percent.signed(points: $0.value, fractionDigits: Percent.moverDigits)
    }
    return L10n.Chart.railScreener(name, change ?? Format.missing)
  }
}

/// The rail while a day is replayed: what the bot held and had done by the minute shown, then the
/// symbols it traded that day. The strategy's reasons and the live position stay out: they would
/// tell what comes, or what is now.
struct ReplayRail: View {
  let session: ReplaySession
  let pick: (String) -> Void

  var body: some View {
    ScrollView {
      VStack(spacing: Tokens.Space.m) {
        if let frame = session.frame, let minute = session.player?.minute {
          ChartFacts(quote: nil, holding: frame.position.map { ChartHolding($0) }, trades: frame.closed, today: false,
            replayed: minute)
            .padding(Tokens.Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .tickrCard()
        }
        if session.record != nil {
          SymbolList(rows: rows, positions: nil, symbol: session.symbol, pick: pick)
        }
      }
    }
    .scrollEdgeHints()
    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
  }

  /// The symbols of the day's trades by name, the shown one among them; the header's list has
  /// every symbol with candles. By name, as their order would tell which one trades next.
  private var rows: [SymbolList.Row] {
    let traded = Set(session.record?.trades.map(\.symbol) ?? [])
    return traded.union([session.symbol].compactMap { $0 }).sorted()
      .map { SymbolList.Row(symbol: $0, kind: .traded, note: nil) }
  }
}

/// "Symbols": the symbols to chart, the shown one highlighted.
private struct SymbolList: View {
  struct Row: Identifiable {
    /// `traded`: one of the replayed day's, without a tag.
    enum Kind { case position, watch, candidate, traded }
    let symbol: String
    let kind: Kind
    let note: LocalizedStringResource?
    /// A silent bot's working stop: the note is amber with a clock, and these are its words, "Checked
    /// 15:03:09". Nil for any other note.
    var old: String?

    var id: String { symbol }
  }

  let rows: [Row]
  /// Positions open now; nil in a replay, which shows another moment.
  let positions: Int?
  let symbol: String?
  let pick: (String) -> Void

  /// Width of the symbol column, in points.
  static let symbolWidth: CGFloat = 46
  /// Symbol after a stop a silent bot last saw working.
  static let oldSymbol = "clock"

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        CardLabel(L10n.Chart.rail)
          .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
        if let positions {
          Text(L10n.Chart.railCount(positions))
            .font(Tokens.Typography.annotation)
            .foregroundStyle(Palette.textQuaternary)
            .fixedSize()
        }
      }
      .padding(.bottom, Tokens.Space.xs)
      if rows.isEmpty {
        Text(L10n.Chart.railEmpty)
          .font(Tokens.Typography.caption)
          .foregroundStyle(Palette.textTertiary)
          .offlineOutline(lines: Tokens.Loading.fewLines)
      }
      ForEach(rows) { row in
        let button = Button { pick(row.symbol) } label: { label(row) }
          .buttonStyle(.plain)
        // The clock beside an old stop has no room for its time: the hint says it.
        if let old = row.old { button.tip(Text(verbatim: old)) } else { button }
      }
    }
    .padding(Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tickrCard()
    .animation(Tokens.Motion.quick, value: symbol)
  }

  private func label(_ row: Row) -> some View {
    let selected = row.symbol == symbol
    let shape = RoundedRectangle(cornerRadius: Tokens.Radius.medium, style: .continuous)
    return HStack(spacing: Tokens.Space.s) {
      SymbolText(row.symbol)
        .font(Tokens.Typography.calloutMono.bold())
        .foregroundStyle(Palette.textPrimary)
        .frame(width: Self.symbolWidth, alignment: .leading)
      tag(row.kind)
      Spacer(minLength: Tokens.Space.xs)
      if let note = row.note {
        HStack(spacing: Tokens.Space.xxs) {
          Text(note)
            .multilineTextAlignment(.trailing)
            .fixedSize(horizontal: false, vertical: true)
          if let old = row.old {
            Image(systemName: Self.oldSymbol).accessibilityLabel(Text(verbatim: old))
          }
        }
        .font(Tokens.Typography.annotation)
        .foregroundStyle(row.old == nil ? Palette.textTertiary : Palette.warningText)
      }
    }
    .padding(.horizontal, Tokens.Space.s)
    .padding(.vertical, Tokens.Space.s)
    .background(selected ? Palette.selection : .clear, in: shape)
    .overlay(shape.strokeBorder(selected ? Palette.separatorStrong : .clear, lineWidth: Tokens.Stroke.thin))
    .contentShape(shape)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  @ViewBuilder private func tag(_ kind: Row.Kind) -> some View {
    switch kind {
    case .position: Badge(L10n.Chart.railPosition, color: Palette.accentText)
    case .watch: Badge(L10n.Chart.railWatch, color: Palette.infoText)
    case .candidate: Badge(L10n.Chart.railCandidate, color: Palette.textTertiary)
    case .traded: EmptyView()
    }
  }
}

/// The open position's title and its result now. The result and "now" keep their line, and the title's two
/// words go under each other for a long one. At the accessibility text sizes the title stands above, and
/// the result is as large as the card's width allows.
struct PositionCardHead: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  let r: Decimal?

  var body: some View {
    if typeSize.isAccessibilitySize {
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        CardLabel(L10n.Chart.positionOnChart)
        SizedToFit { result }
      }
    } else {
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
        CardLabel(L10n.Chart.positionOnChart)
        Spacer(minLength: 0)
        result
      }
    }
  }

  private var result: some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
      Text(verbatim: r.map(Risk.text) ?? Format.missing)
        .font(Tokens.Typography.figure)
        .foregroundStyle(r.map(Palette.result) ?? Palette.textQuaternary)
      Text(L10n.Chart.positionRNow)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
    }
    .fixedSize()
  }
}

/// "Open position" (mockup MacChart): the R it stands at now, big, then its entry and its stop as
/// the chart draws them.
private struct PositionCard: View {
  let row: PositionRow
  /// The status the position was read from, never the model's latest: a sold position's card fades out
  /// with its old position, whose stop is off, and the next status no longer has its close, so the
  /// two together would flash a missing stop.
  let status: StatusV1?
  /// Whether that status still stands; a silent bot's last one proves no stop.
  let current: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      PositionCardHead(r: row.resultR ?? row.latestResultR)
      VStack(spacing: Tokens.Space.xs) {
        line(L10n.Chart.positionEntry) {
          Text(L10n.Chart.positionEntryValue(
            Format.marketMinute(row.position.openedAt.date), Format.price(row.entry), Format.quantity(row.quantity)))
            .foregroundStyle(Palette.textPrimary)
        }
        line(L10n.Chart.positionStop) { stop }
      }
      .font(Tokens.Typography.captionMono)
      .foregroundStyle(Palette.textTertiary)
    }
    .padding(Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tickrCard()
  }

  /// "label ........ value", the value right-aligned.
  private func line<Value: View>(_ label: LocalizedStringResource, @ViewBuilder value: () -> Value) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
      Text(label).fixedSize()
      Spacer(minLength: Tokens.Space.xs)
      // Asked before the spacer, so the value gets all that the whole label leaves of the line.
      value().layoutPriority(1)
    }
  }

  /// The stop's price, then its state as a `Badge` (as on the iOS position chain) in the state's
  /// tone (`StopState.tone`): green VERIFIED, amber pending or last checked by a bot now silent, red
  /// missing or unknown.
  @ViewBuilder private var stop: some View {
    if let price = row.stop {
      let said = status?.stopSaid(row.position, current: current)
      let state = said?.state ?? row.position.stop.state
      let amount = Text(verbatim: Format.price(price)).foregroundStyle(Palette.lossText)
      let badge = Badge(verbatim: said?.title ?? Board.stopStateTitle(state), color: state.tone.text)
      // The badge goes under a price it leaves no room for: a price never breaks.
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Tokens.Space.xs) {
          amount
          badge
        }
        VStack(alignment: .trailing, spacing: Tokens.Space.xs) {
          amount
          badge
        }
      }
    } else if let status, status.isClosing(row.position.symbol) {
      // The bot took the stop off for the sale.
      Text(verbatim: status.coverTitle(row.position)).foregroundStyle(Palette.warningText)
    } else {
      Text(L10n.Chart.positionNoStop).foregroundStyle(Palette.lossText)
    }
  }
}

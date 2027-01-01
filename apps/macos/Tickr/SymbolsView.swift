import SwiftUI
import TickrDesign
import TickrKit

// The Symbols screen behind the Overview funnel (mockup MacSymbols, 2026-11-25): every symbol of
// the shown day in one column grid, by the funnel stage it got to, with why each one stopped in
// short, and the fast movers (their three figures only on that tab). A funnel stage or the fast
// movers' "Show all" opens it on that tab; "Overview" or Esc goes back. A click on a column's title
// sorts by it. The rows are the full list, never capped; the list scrolls, and no text is cut.

struct SymbolsView: View {
  @Environment(AppModel.self) private var model
  @State private var filter = SymbolsFilter.all
  @State private var places = Container.shared.openPlaces()
  /// The sort chosen by a click on a column title; nil keeps the tab's own.
  @State private var order: SymbolsOrder?
  /// The symbol the detail shows; nil shows the first line's.
  @State private var selected: String?
  /// The screen's width, nil until it is laid out; the detail's own height.
  @State private var screenWidth: CGFloat?
  @State private var detailHeight: CGFloat?
  /// The widths of the columns sized by their content, nil until they are laid out.
  @State private var room: SymbolsColumnRoom?
  /// Whether the person has moved the line of tabs since the shown one was chosen.
  @State private var tabsMoved = false

  /// Width of the detail beside the table, in points (the design's).
  static let detailWidth: CGFloat = 300
  /// Width of the search field, in points (the design's).
  static let searchWidth: CGFloat = 220
  /// Accessibility id of the screen, for the UI tests.
  static let id = "symbols"

  /// Kept across a fold (`OpenPlaces`).
  private var search: String { places.symbolsSearch }
  private var tab: SymbolsTab { model.symbolsTab ?? .stage(.screeners) }
  private var shownOrder: SymbolsOrder { order ?? SymbolsOrder.standard(tab) }

  /// Whether the detail stands beside the table, as on the board: where the table keeps room for
  /// every column. Narrower (an unfolded iPhone, an upright iPad with its sidebar), the detail
  /// stands under the table, as the Trades screen's columns do: beside it the outcome had room for
  /// one letter a line, and the reasons and times were gone.
  private var beside: Bool {
    guard let screenWidth, let room else { return true }
    return Self.showsDetailBeside(screen: screenWidth, fastMovers: tab == .fastMovers, room: room)
  }

  /// Whether a screen of `screen` points holds the table with every column readable and the
  /// detail beside it.
  static func showsDetailBeside(screen: CGFloat, fastMovers: Bool, room: SymbolsColumnRoom) -> Bool {
    screen - Tokens.Space.l * CardArrangement.paddedEdges - detailWidth - Tokens.Space.m
      >= SymbolsGrid.leastWidth(fastMovers: fastMovers, room: room)
  }

  var body: some View {
    let beside = beside
    let columns = beside ? AnyLayout(HStackLayout(alignment: .top, spacing: Tokens.Space.m))
      : AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.m))
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      header(beside: beside)
      tabs
      columns {
        fittedTable.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        ScrollView(.vertical) {
          detail.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { detailHeight = $0 }
        }
        .scrollEdgeHints()
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: beside ? Self.detailWidth : nil)
        // Under the table: as tall as its content, and no more than half of the room.
        .frame(maxHeight: beside ? nil : detailHeight)
      }
      .frame(maxHeight: .infinity, alignment: .top)
    }
    .padding(Tokens.Space.l)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { screenWidth = $0 }
    .background { SymbolsColumnRoom.Probe(room: $room) }
    .accessibilityIdentifier(Self.id)
    // Esc goes back to the Overview, as the back capsule does.
    #if os(macOS)
    .onExitCommand { close() }
    #endif
  }

  private func close() {
    withAnimation(Tokens.Motion.standard) { model.symbolsTab = nil }
  }

  // MARK: header

  /// One line beside the detail; two where the screen is narrower, so the filter and the search
  /// never push the screen past its edge.
  @ViewBuilder private func header(beside: Bool) -> some View {
    if beside {
      HStack(alignment: .center, spacing: Tokens.Space.m) {
        titles
        Spacer(minLength: 0)
        controls
      }
    } else {
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        HStack(alignment: .center, spacing: Tokens.Space.m) { titles }
        HStack(alignment: .center, spacing: Tokens.Space.m) {
          controls
          Spacer(minLength: 0)
        }
      }
    }
  }

  @ViewBuilder private var titles: some View {
    Button(action: close) { BackCapsule(L10n.Symbols.back) }
      .buttonStyle(.backCapsule)
    Text(L10n.Symbols.title)
      .font(Tokens.Typography.heading)
      .foregroundStyle(Palette.textPrimary)
      .accessibilityAddTraits(.isHeader)
    Text(verbatim: context)
      .font(Tokens.Typography.captionMono)
      .foregroundStyle(Palette.textQuaternary)
      .fixedSize(horizontal: false, vertical: true)
  }

  @ViewBuilder private var controls: some View {
    if case .stage = tab {
      SegmentSwitch(options: SymbolsFilter.allCases.map { ($0, Text(SymbolsText.filterCount($0, filterCount($0)))) },
        selection: $filter)
        .fixedSize()
        .accessibilityLabel(Text(L10n.Symbols.show))
    } else if let rule = fastRule {
      FastRuleButton(rule: rule)
    }
    TextField(text: $places.symbolsSearch, prompt: Text(L10n.Symbols.search)) { Text(L10n.Symbols.search) }
      .boxedField()
      .frame(width: Self.searchWidth)
  }

  /// "Mon Nov 16 · 10:48 ET · From the screeners": the day, the end of the latest discovery pass
  /// and the tab's caption; the bot's cause when no pass is recorded.
  private var context: String {
    let day = DayText.day(model.shownDay)
    guard let symbols = model.symbols else {
      return [day, model.symbolsError.map { _ in String(localized: L10n.ReadFailed.symbols) }]
        .compactMap { $0 }.joined(separator: Format.itemSeparator)
    }
    guard let asOf = symbols.asOf?.date else {
      return [day, symbols.asOfCause].compactMap { $0 }.joined(separator: Format.itemSeparator)
    }
    return String(localized: L10n.Symbols.context(day, Format.marketTime(asOf),
      SymbolsBoard.caption(tab, symbols: symbols)))
  }

  /// The fast mover rule in one sentence, or why there is none; nil before the movers are read.
  private var fastRule: String? {
    guard let movers = model.movers else {
      return model.moversError.map { _ in String(localized: L10n.ReadFailed.movers) }
    }
    return movers.rules.map(SymbolsBoard.fastRule) ?? movers.rulesCauseText
  }

  private func filterCount(_ filter: SymbolsFilter) -> Int {
    guard case .stage(let stage) = tab else { return 0 }
    return SymbolsBoard.rows(model.symbols?.rows ?? [], stage: stage, filter: filter, sort: .symbol, search: search).count
  }

  // MARK: tabs

  /// The tabs in one line; where they do not fit (an unfolded iPhone with its sidebar open) they
  /// scroll sideways, as on the iPhone screens, instead of cutting the stages' names.
  private var tabs: some View {
    ViewThatFits(in: .horizontal) {
      tabLine
      ScrollViewReader { proxy in
        ScrollView(.horizontal) {
          tabLine
            // The counts arrive and widen the tabs before the shown one. A line the person has moved stays
            // where they left it: a count gains a digit during the day too.
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in
              if !tabsMoved { proxy.scrollTo(TabButton(tab: tab), anchor: .center) }
            }
        }
          .withoutScrollIndicators()
          .onAppear {
            tabsMoved = false
            proxy.scrollTo(TabButton(tab: tab), anchor: .center)
          }
          .onScrollPhaseChange { _, phase in
            if phase == .interacting { tabsMoved = true }
          }
          .onChange(of: tab) { _, tab in
            tabsMoved = false
            withAnimation(Tokens.Motion.quick) { proxy.scrollTo(TabButton(tab: tab), anchor: .center) }
          }
          // The sidebar opens beside it: the shown tab stays in sight as the line narrows, unless moved.
          .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _ in
            if !tabsMoved { proxy.scrollTo(TabButton(tab: tab), anchor: .center) }
          }
      }
    }
    .frame(height: UnderlineTab.macHeight)
    .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.thin) }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text(L10n.Symbols.stages))
  }

  /// A tab's id: the line's own ids also cover the divider before the fast movers.
  private struct TabButton: Hashable {
    let tab: SymbolsTab
  }

  private var tabLine: some View {
    HStack(spacing: 0) {
      ForEach(SymbolsTab.all) { item in
        if item == .fastMovers {
          Spacer(minLength: Tokens.Space.m)
          Rectangle().fill(Palette.separatorStrong).frame(width: Tokens.Stroke.thin, height: Tokens.Space.l)
            .padding(.trailing, Tokens.Space.s)
        }
        Button {
          withAnimation(Tokens.Motion.quick) {
            model.symbolsTab = item
            order = nil
            filter = .all
            selected = nil
          }
        } label: {
          UnderlineTab(item.title, count: count(item), selected: item == tab,
            systemImage: item == .fastMovers ? SymbolsTab.fastMoversSymbol : nil)
        }
        .buttonStyle(.plain)
        .id(TabButton(tab: item))
        if case .stage(let stage) = item, stage != SymbolStage.allCases.last {
          Image(systemName: Symbols.next)
            .font(Tokens.Typography.chevron)
            .foregroundStyle(Palette.separatorStrong)
            .accessibilityHidden(true)
        }
      }
    }
  }

  private func count(_ item: SymbolsTab) -> String {
    SymbolsBoard.count(item, symbols: model.symbols, movers: model.movers).map(String.init) ?? Format.missing
  }

  // MARK: table

  private var held: Set<String>? { SymbolsBoard.held(model.status, live: model.isLive) }

  private var lines: [SymbolsLine] {
    SymbolsBoard.lines(tab, symbols: model.symbols, movers: model.movers, positions: held,
      query: SymbolsQuery(filter: filter, search: search, order: shownOrder, live: { model.shownPrice($0) }))
  }

  /// The table across the screen's width, in the widest form that fits it (`SymbolsTableFit.Arrangement`): an
  /// upright iPad with its sidebar and an unfolded iPhone are narrower than the whole table. Narrower than
  /// even the narrowest form, it scrolls sideways at that width, as the table of Trades does, and no column
  /// is cut or runs to the screen's edge.
  @ViewBuilder private var fittedTable: some View {
    let fastMovers = tab == .fastMovers
    let width = screenWidth.map { $0 - Tokens.Space.l * CardArrangement.paddedEdges }
    if !beside, let room, let width {
      let fit = SymbolsTableFit(room: room, form: .fitting(width, fastMovers: fastMovers, room: room))
      let least = SymbolsGrid.leastWidth(fastMovers: fastMovers, room: room, form: fit.form)
      if width < least {
        ScrollView(.horizontal) { table(fit).frame(width: least) }
          .withoutScrollIndicators()
      } else {
        table(fit)
      }
    } else {
      table(SymbolsTableFit(room: room))
    }
  }

  private func table(_ fit: SymbolsTableFit) -> some View {
    let shown = lines
    let fastMovers = tab == .fastMovers
    let current = selected ?? shown.first?.symbol
    return VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 0) {
        ForEach(fit.columns(fastMovers: fastMovers)) { column in
          VStack(alignment: column.isFigure ? .trailing : .leading, spacing: 0) {
            sortButton(column)
            if let below = fit.below(column) { sortButton(below) }
          }
          .modifier(SymbolsGrid.Cell(column: column))
        }
      }
      .frame(minHeight: SymbolsGrid.headerHeight)
      .padding(.horizontal, Tokens.Space.xs)
      .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.thin) }
      ScrollViewReader { proxy in
        ScrollView(.vertical) {
          LazyVStack(alignment: .leading, spacing: 0) {
            if loading {
              // Rows in the table's own column grid (mockup v102).
              Skeleton(L10n.Common.loading) {
                VStack(alignment: .leading, spacing: 0) {
                  ForEach(0..<SymbolsSkeleton.rows, id: \.self) { index in
                    SymbolsSkeletonRow(index: index, fastMovers: fastMovers)
                  }
                }
              }
            }
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, line in
              Button {
                selected = line.symbol
              } label: {
                SymbolsGrid(line: line, fastMovers: fastMovers, zebra: !index.isMultiple(of: SymbolsGrid.stripeEvery),
                  selected: line.symbol == current)
              }
              .buttonStyle(.plain)
              .id(line.symbol)
            }
            if shown.isEmpty && !loading {
              Footnote(verbatim: emptyText)
                .padding(Tokens.Space.m)
            }
          }
          // One list per tab: rows of one tab never stay on screen under another tab's columns.
          .id(tab)
        }
        .scrollEdgeHints()
        .scrollBounceBehavior(.basedOnSize)
        .focusable()
        .focusEffectDisabled()
        #if os(macOS)
        .onMoveCommand { direction in
          guard let moved = SymbolsGrid.step(shown, from: current, direction) else { return }
          selected = moved
          withAnimation(Tokens.Motion.quick) { proxy.scrollTo(moved) }
        }
        #endif
      }
      Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.thin)
      HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.m) {
        // Fast movers: the flagged symbols, and apart from them the open positions and waiting
        // symbols pinned on top, so the tab's count and this line agree.
        let pinned = tab == .fastMovers ? shown.filter { $0.mover == nil }.count : 0
        if !shown.isEmpty {
          Text(pinned > 0 ? L10n.Symbols.showingMovers(shown.count - pinned, pinned)
            : L10n.Symbols.showingAll(shown.count))
        }
        Spacer(minLength: 0)
        Text(SymbolsText.sortHint)
      }
      .font(Tokens.Typography.annotation)
      .foregroundStyle(Palette.textQuaternary)
      .padding(.horizontal, Tokens.Space.m)
      .padding(.vertical, Tokens.Space.s)
    }
    .tickrCard()
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text(L10n.Symbols.listLabel))
    .environment(\.symbolsFit, fit)
  }

  /// A column's title, which sorts the table by it.
  private func sortButton(_ column: SymbolsColumn) -> some View {
    Button {
      let next = shownOrder.clicked(column)
      // Where live prices move the lines the detail stays on its symbol, not on whichever is first.
      if next.followsLivePrices { selected = selected ?? lines.first?.symbol }
      order = next
    } label: {
      SymbolsColumnTitle(column: column, fastMovers: tab == .fastMovers, order: shownOrder)
    }
    .buttonStyle(.plain)
  }

  /// Whether the shown tab's rows are being read: none yet and no failure.
  private var loading: Bool {
    tab == .fastMovers ? model.movers == nil && model.moversError == nil
      : model.symbols == nil && model.symbolsError == nil
  }

  private var emptyText: String {
    if !search.trimmingCharacters(in: .whitespaces).isEmpty {
      return String(localized: L10n.Symbols.noMatch(search))
    }
    if tab == .fastMovers {
      return model.moversError.map { _ in String(localized: L10n.ReadFailed.movers) }
        ?? String(localized: L10n.Symbols.noMovers)
    }
    return model.symbolsError.map { _ in String(localized: L10n.ReadFailed.symbols) }
      ?? model.symbols?.asOfCause ?? String(localized: L10n.Symbols.noneHere)
  }

  // MARK: detail

  @ViewBuilder private var detail: some View {
    let shown = lines
    let symbol = selected ?? shown.first?.symbol
    if loading {
      SymbolsSkeletonDetail()
    } else if let symbol {
      let line = shown.first { $0.symbol == symbol }
        ?? SymbolsLine(symbol: symbol, row: model.symbols?.rows.first { $0.symbol == symbol },
          mover: model.movers?.movers.first { $0.symbol == symbol },
          positions: held)
      SymbolsDetailPanel(line: line)
    } else {
      Footnote(L10n.Symbols.selectHint)
        .padding(Tokens.Space.l)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .tickrCard()
    }
  }
}

// MARK: - loading

/// The Symbols screen while its rows load (mockup v102): skeleton rows in the table's own column
/// grid (`SymbolsGrid`), beside the detail panel's own (`SymbolsSkeletonDetail`).
@MainActor
private enum SymbolsSkeleton {
  /// Skeleton rows in the table, as the board's.
  static let rows = 18
  /// Widths of the blocks that differ row to row, in points, repeating: the symbol and the
  /// outcome's words.
  static let symbols: [CGFloat] = [44, 38, 50, 42, 36, 48]
  static let outcomes: [CGFloat] = [120, 90, 140, 104, 80, 128]
  /// Fixed blocks of a row, in points: a figure, the stage track (and its height) with the
  /// stage's name, the outcome's pill.
  static let figure: CGFloat = 28
  static let track: CGFloat = 57
  static let trackHeight: CGFloat = 10
  static let stage: CGFloat = 52
  /// What stands under a symbol and a price in the narrow table: a time, a change.
  static let below: CGFloat = 48
  static let outcomePill: CGFloat = 64
}

/// The detail panel while its symbol loads: the panel's own parts with sample words, each a block of its
/// own size, so the table above keeps its height when the symbol arrives. The fast mover's figures have
/// their place on every tab: the first symbols of a stage are mostly fast movers too.
struct SymbolsSkeletonDetail: View {
  /// Widths of the blocks, in points: the screeners' line, the headline's word and caption, the fast
  /// mover's figures, and the steps' title and count.
  static let foundBy: CGFloat = 220
  static let headlineWord: CGFloat = 90
  static let caption: CGFloat = 170
  static let figures: CGFloat = 260
  static let steps: CGFloat = 80
  static let passed: CGFloat = 90

  var body: some View {
    Skeleton(nil) {
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
          HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
            SymbolText(SkeletonSample.symbol).font(Tokens.Typography.quote).fontWeight(.bold)
              .skeleton(true, .value)
            Spacer(minLength: Tokens.Space.s)
            Text(verbatim: Money.price(SkeletonSample.price)).font(Tokens.Typography.figure)
              .skeleton(true, .value)
          }
          line(Tokens.Typography.annotation, width: Self.foundBy)
        }
        DayLinePlace(closes: nil, previousClose: nil, loading: true)
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          line(Tokens.Typography.figure, width: Self.headlineWord)
          line(Tokens.Typography.caption, width: Self.caption)
        }
        // With its symbol, which makes the line taller than its words.
        Label { Text(verbatim: SkeletonSample.symbol) } icon: { Image(systemName: SymbolsDetailPanel.fastSymbol) }
          .font(Tokens.Typography.annotation)
          .hidden()
          .overlay(alignment: .leading) { SkeletonBlock(.line, width: Self.figures) }
        FooterDetail(SymbolsText.stepsToday, endsCard: false) {}
          .hidden()
          .overlay {
            HStack {
              SkeletonBlock(.line, width: Self.steps)
              Spacer(minLength: Tokens.Space.s)
              SkeletonBlock(.line, width: Self.passed)
            }
          }
        ChipFlow(spacing: Tokens.Space.s) {
          link(HeaderLink(L10n.Symbols.openChart, systemImage: SymbolsDetailPanel.chartSymbol, endsCard: true) {})
          link(HeaderLink(L10n.Symbols.tradesAndDays, endsCard: true) {})
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, Tokens.Space.s)
        .overlay(alignment: .top) { SkeletonGridLine() }
      }
    }
    // The sample links lead nowhere, by a click or by the keyboard.
    .disabled(true)
    .padding(Tokens.Space.l)
    .frame(maxWidth: .infinity, alignment: .topLeading)
    .tickrCard()
  }

  /// A block as large as the link's capsule, in the link's own place: these links end the card, so each is
  /// laid out as tall as its capsule.
  private func link(_ link: HeaderLink) -> some View {
    link.hidden().overlay { SkeletonBlock(.block(height: Tokens.Size.headerLink)) }
  }

  /// A block as wide as `width` in a line as tall as `font`'s.
  private func line(_ font: Font, width: CGFloat) -> some View {
    Text(verbatim: SkeletonSample.symbol).font(font)
      .hidden()
      .frame(width: width, alignment: .leading)
      .overlay { SkeletonBlock(.line) }
  }
}

/// One skeleton row of the table: a block in every column of the grid, as tall as a line, one under the
/// other where the line's own parts are (`SymbolsTableFit`), so nothing moves when the lines arrive.
struct SymbolsSkeletonRow: View {
  private typealias Look = SymbolsSkeleton
  let index: Int
  let fastMovers: Bool
  @Environment(\.symbolsFit) private var fit

  var body: some View {
    HStack(spacing: 0) {
      ForEach(fit.columns(fastMovers: fastMovers)) { column in
        VStack(alignment: column.isFigure ? .trailing : .leading, spacing: Tokens.Space.xs) {
          cell(column)
          if fit.below(column) != nil { SkeletonBlock(.line, width: Look.below) }
        }
        .modifier(SymbolsGrid.Cell(column: column))
      }
    }
    .padding(.horizontal, Tokens.Space.xs)
    .padding(.vertical, Tokens.Space.xs)
    .frame(maxWidth: .infinity, minHeight: fit.rowHeight, alignment: .leading)
    .overlay(alignment: .bottom) { SkeletonGridLine() }
  }

  @ViewBuilder private func cell(_ column: SymbolsColumn) -> some View {
    let stacked = fit.form != .whole
    let parts = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.xxs))
      : AnyLayout(HStackLayout(spacing: Tokens.Space.xs))
    switch column {
    case .symbol: SkeletonBlock(.line, width: pick(Look.symbols))
    case .stage:
      parts {
        SkeletonBlock(.block(height: Look.trackHeight), width: stacked ? Look.stage : Look.track)
        SkeletonBlock(.line, width: Look.stage)
      }
    case .outcome:
      parts {
        SkeletonBlock(.pill, width: Look.outcomePill)
        // The reason has the room left beside the badge, as its words do: with the detail beside the table a
        // longer block pushed the time over the card's edge.
        SkeletonBlock(.line).frame(maxWidth: stacked ? Look.stage : pick(Look.outcomes))
      }
    case .last, .change, .volume, .atr, .dollars, .screener, .time: SkeletonBlock(.line, width: Look.figure)
    }
  }

  /// This row's width of `widths`, which repeat row after row.
  private func pick(_ widths: [CGFloat]) -> CGFloat { widths[index % widths.count] }
}

// MARK: - table row

/// One line of the table in the design's column grid (mockup v101): every tab and every kind of
/// line uses the same columns, an empty cell reads "—" and nothing moves into another column.
/// Zebra rows, a blue bar on the selected one; a long reason makes the row taller, never cut.
struct SymbolsGrid: View {
  @Environment(AppModel.self) private var model
  let line: SymbolsLine
  let fastMovers: Bool
  let zebra: Bool
  let selected: Bool
  @Environment(\.symbolsFit) private var fit

  /// The design's column widths, in points; the outcome takes the rest. A column whose title has a longer
  /// word is as wide as that word (`SymbolsTableFit.width`).
  static let symbolWidth: CGFloat = 130
  static let lastWidth: CGFloat = 66
  static let changeWidth: CGFloat = 80
  /// Wide enough for the widest figure on its bold capsule ("40.1×", "-21.2", "51.8×").
  static let volumeWidth: CGFloat = 60
  static let atrWidth: CGFloat = 60
  static let dollarsWidth: CGFloat = 64
  static let stageWidth: CGFloat = 142
  /// The time column is as wide as its clock ("09:32:01") in the lines' font, never a set width:
  /// a time on two lines read "09:32" over ":01".
  static let timeShapes = FigureShapes.shapes([ClockText.seconds(.distantPast)])
  /// Every second line is striped.
  static let stripeEvery = 2

  static func width(_ column: SymbolsColumn) -> CGFloat? {
    switch column {
    case .symbol: symbolWidth
    case .last: lastWidth
    case .change: changeWidth
    case .volume: volumeWidth
    case .atr: atrWidth
    case .dollars: dollarsWidth
    case .stage: stageWidth
    case .screener, .outcome, .time: nil
    }
  }

  /// The narrowest table of `form` with every column readable, in points: the design's columns, and the
  /// clock, the outcome and the longer words as wide as `room` measured them.
  static func leastWidth(
    fastMovers: Bool, room: SymbolsColumnRoom, form: SymbolsTableFit.Arrangement = .whole
  ) -> CGFloat {
    let fit = SymbolsTableFit(room: room, form: form)
    let columns = fit.columns(fastMovers: fastMovers).map { column in
      fit.width(column) ?? (column == .time ? room.time
        : form == .whole ? room.outcome : room.badge - fit.saved)
    }
    return columns.reduce(0, +) + Tokens.Space.xs * CardArrangement.paddedEdges
  }

  /// Heights of the title row and the least height of a line, in points (the design's).
  static let headerHeight: CGFloat = 30
  static let rowHeight: CGFloat = 32
  /// The least height of a line of the narrow table, in points: two lines of text in most cells.
  static let narrowRowHeight: CGFloat = 44
  /// The room at each side of a column of the narrow table, in points.
  static let narrowInset: CGFloat = 6
  /// Opacity of the zebra stripe (the design's 2.2 %).
  static let zebraOpacity = 0.022

  /// A column's frame: its width, the clock's for the time, or the rest for the outcome, figures
  /// to the right.
  struct Cell: ViewModifier {
    let column: SymbolsColumn
    @Environment(\.symbolsFit) private var fit

    func body(content: Content) -> some View {
      let alignment: Alignment = column.isFigure ? .trailing : .leading
      if column == .time {
        // The clock's room in the lines' font under the title and every line alike.
        ZStack(alignment: alignment) {
          SteadyFigure("", shapes: SymbolsGrid.timeShapes)
            .font(Tokens.Typography.captionMono)
            .hidden()
          content
        }
        .fixedSize()
        .padding(.horizontal, fit.inset)
      } else if let width = fit.width(column) {
        content.padding(.horizontal, fit.inset).frame(width: width, alignment: alignment)
      } else {
        content.padding(.horizontal, fit.inset).frame(maxWidth: .infinity, alignment: alignment)
      }
    }
  }

  #if os(macOS)
  /// The symbol after or before `current` for an arrow key; nil at an end.
  static func step(_ lines: [SymbolsLine], from current: String?, _ direction: MoveCommandDirection) -> String? {
    guard let index = lines.firstIndex(where: { $0.symbol == current }) else { return lines.first?.symbol }
    switch direction {
    case .down: return lines.indices.contains(index + 1) ? lines[index + 1].symbol : nil
    case .up: return index > 0 ? lines[index - 1].symbol : nil
    default: return nil
    }
  }
  #endif

  var body: some View {
    HStack(spacing: 0) {
      ForEach(fit.columns(fastMovers: fastMovers)) { column in
        VStack(alignment: column.isFigure ? .trailing : .leading, spacing: Tokens.Space.xxs) {
          cell(column)
          if let below = fit.below(column) { cell(below).font(Tokens.Typography.annotation) }
        }
        .modifier(Cell(column: column))
      }
    }
    .font(Tokens.Typography.captionMono)
    .foregroundStyle(Palette.textSecondary)
    .padding(.horizontal, Tokens.Space.xs)
    .padding(.vertical, Tokens.Space.xs)
    .frame(maxWidth: .infinity, minHeight: fit.rowHeight, alignment: .leading)
    .background(selected ? Palette.selection : zebra ? Palette.textPrimary.opacity(Self.zebraOpacity) : .clear)
    .overlay(alignment: .leading) {
      if selected { Rectangle().fill(Palette.info).frame(width: Tokens.Stroke.bold) }
    }
    .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.hairline) }
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  /// The line's price and change: live where the bot's quotes hold the symbol.
  private var shown: SymbolsPrice { SymbolsBoard.shown(line, live: model.shownPrice(line.symbol)) }

  @ViewBuilder private func cell(_ column: SymbolsColumn) -> some View {
    let row = line.row
    let mover = line.mover
    switch column {
    case .symbol:
      SymbolsNameCell(symbol: line.symbol, open: line.position)
    case .last:
      figure(shown.price.map { Money.price($0) })
    case .change:
      figure(SymbolsBoard.tableChange(shown.changePct), color: (shown.changePct ?? 0) < 0
        ? Palette.droppedText : Palette.profitText)
    case .volume:
      mover.map { MoverFigure(text: SymbolsBoard.ratio($0.volumeRatio), fired: $0.fired(.volume)) }
        ?? MoverFigure(text: Format.missing, fired: false)
    case .atr:
      mover.map { MoverFigure(text: SymbolsBoard.atr($0.moveAtr), fired: $0.fired(.move)) }
        ?? MoverFigure(text: Format.missing, fired: false)
    case .dollars:
      mover.map { MoverFigure(text: SymbolsBoard.ratio($0.dollarVolumeRatio), fired: $0.fired(.dollars)) }
        ?? MoverFigure(text: Format.missing, fired: false)
    case .screener:
      // Not a column of the table: the screeners are in the selected symbol's detail.
      dash
    case .stage:
      if let row {
        StageTrack(colors: row.trackColors, title: line.stageTitle ?? row.furthest.title, stacked: fit.form != .whole)
      } else {
        dash
      }
    case .outcome:
      if let row {
        let layout = fit.form != .whole ? AnyLayout(VStackLayout(alignment: .leading, spacing: Tokens.Space.xxs))
          : AnyLayout(HStackLayout(alignment: .center, spacing: Tokens.Space.s))
        layout {
          SymbolsOutcomeBadge.slot(SymbolsOutcome(row))
          if let why = SymbolsBoard.shortWhy(row) {
            Text(verbatim: why)
              .foregroundStyle(Palette.textSecondary)
              .fixedSize(horizontal: false, vertical: true)
          }
        }
      } else {
        dash
      }
    case .time:
      figure(Format.marketTime(fastMovers ? mover?.at.date : row?.firstSeen?.date), color: Palette.textQuaternary)
    }
  }

  private func figure(_ text: String?, color: Color = Palette.textSecondary) -> some View {
    Text(verbatim: text ?? Format.missing)
      .monospacedDigit()
      .foregroundStyle(text == nil ? Palette.textQuaternary : color)
  }

  private var dash: some View {
    Text(verbatim: Format.missing).foregroundStyle(Palette.textQuaternary)
  }
}

/// How the table's columns stand: in one of three forms, as wide as `room` measured where a word is wider
/// than the design's column; the sort's arrow stands in the gap after a column that has no room for it
/// (`arrowInGap`).
struct SymbolsTableFit: Equatable {
  enum Arrangement: Equatable {
    /// Every column on its own, the reason and the stage's name beside their badge and track.
    case whole
    /// The outcome's reason under its badge, the stage's name under its track and the sort's arrow in the
    /// gap after its column.
    case compact
    /// Compact, with the time under the symbol, the change under the price, and short titles.
    case narrow

    /// The first form that `width` points hold with every column readable; the narrow one where none does.
    @MainActor static func fitting(_ width: CGFloat, fastMovers: Bool, room: SymbolsColumnRoom) -> Arrangement {
      [Arrangement.whole, .compact].first {
        width >= SymbolsGrid.leastWidth(fastMovers: fastMovers, room: room, form: $0)
      } ?? .narrow
    }
  }

  /// nil until measured: the design's widths.
  var room: SymbolsColumnRoom?
  var form = Arrangement.whole

  /// The table's columns: the narrow form has none for the time and the change (`below`).
  func columns(fastMovers: Bool) -> [SymbolsColumn] {
    SymbolsColumn.table(fastMovers: fastMovers).filter { form != .narrow || ($0 != .time && $0 != .change) }
  }

  /// The column that stands under `column` in the narrow form; nil for none.
  func below(_ column: SymbolsColumn) -> SymbolsColumn? {
    guard form == .narrow else { return nil }
    return column == .symbol ? .time : column == .last ? .change : nil
  }

  /// The room at each side of a column, in points, and what a column saves against the usual room.
  @MainActor var inset: CGFloat { form == .narrow ? SymbolsGrid.narrowInset : Tokens.Space.s }
  @MainActor var saved: CGFloat { (Tokens.Space.s - inset) * CardArrangement.paddedEdges }

  /// The least height of a line, in points.
  @MainActor var rowHeight: CGFloat { form == .narrow ? SymbolsGrid.narrowRowHeight : SymbolsGrid.rowHeight }

  /// Whether `column`'s title stands at the right of its room, as its figures do: the narrow table has the
  /// time under the symbol, at the left.
  func standsRight(_ column: SymbolsColumn) -> Bool { column.isFigure && !(form == .narrow && column == .time) }

  /// The least height of a column's title, in points: the title row's, which two share where one stands
  /// under the other.
  @MainActor func titleHeight(_ column: SymbolsColumn) -> CGFloat {
    guard form == .narrow else { return SymbolsGrid.headerHeight }
    let stacked = SymbolsColumn.allCases.contains { below($0) == column } || below(column) != nil
    return SymbolsColumnTitle.stackedHeight * (stacked ? 1 : SymbolsColumnTitle.stackedTitles)
  }

  /// A column's width, in points; nil for the clock's and the outcome's, sized by their content.
  @MainActor func width(_ column: SymbolsColumn) -> CGFloat? {
    guard let own = ownWidth(column) else { return nil }
    guard form == .narrow else { return own }
    let symbol = column == .symbol ? room?.symbol ?? 0 : 0
    return max(own, symbol, below(column).flatMap { ownWidth($0) } ?? 0) - saved
  }

  /// `column`'s width with the usual room at its sides, without what stands under it.
  @MainActor private func ownWidth(_ column: SymbolsColumn) -> CGFloat? {
    let titles = form == .narrow ? room?.shortTitles : room?.titles
    let title = titles?[column] ?? 0
    // The clock is narrower than any symbol with its badge: only its title counts.
    if column == .time && form == .narrow { return title }
    guard let design = SymbolsGrid.width(column) else { return nil }
    guard column == .stage, let room else { return max(design, title) }
    return form == .whole ? max(design, room.stage, title) : max(room.stageBelow, title)
  }

  /// Whether the sort's arrow stands in the gap after `column` instead of beside its title: in the compact
  /// and the narrow table always, else where the title's longest word leaves it no room. A column made wider for it would
  /// push the detail under the table in the window's first width.
  @MainActor func arrowInGap(_ column: SymbolsColumn) -> Bool {
    guard form == .whole else { return true }
    guard let room, let word = room.titles[column], let width = width(column) else { return false }
    return word + room.arrow > width
  }
}

extension EnvironmentValues {
  /// The Symbols table's columns, for its titles, its lines and its skeleton alike.
  @Entry var symbolsFit = SymbolsTableFit()
}

/// The least widths of what the table's columns hold, in points, measured as drawn: the clock, the
/// widest outcome badge of the shown language with room for its reason, the widest stage and the longest
/// word of each title. All grow with the text size, and all but the clock with the language.
struct SymbolsColumnRoom: Equatable {
  var time: CGFloat
  var outcome: CGFloat
  /// The symbol's column with a long symbol and the badge of an open position.
  var symbol: CGFloat = 0
  /// The outcome's column with the badge alone, its reason under it.
  var badge: CGFloat = 0
  /// The stage's column with the widest name beside its track, and under it.
  var stage: CGFloat = 0
  var stageBelow: CGFloat = 0
  /// The columns of a set width as their titles' longest words need them, and the sort's arrow with its gap.
  var titles: [SymbolsColumn: CGFloat] = [:]
  /// The same for the narrow table's titles, the clock's too.
  var shortTitles: [SymbolsColumn: CGFloat] = [:]
  var arrow: CGFloat = 0

  /// Draws nothing; keeps `room` at the columns' widths.
  struct Probe: View {
    @Binding var room: SymbolsColumnRoom?
    @ScaledMetric(relativeTo: .caption) private var reason = Self.reasonLeast
    /// Room for a reason's words beside the badge at the standard text size, in points: under it a
    /// reason broke into single letters.
    static let reasonLeast: CGFloat = 56
    /// As long as a stock's symbol gets.
    static let longSymbol = "WWWWW"

    var body: some View {
      VStack(alignment: .leading, spacing: 0) {
        Color.clear.modifier(SymbolsGrid.Cell(column: .time))
          .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in keep { $0.time = width } }
        SymbolsNameCell(symbol: Self.longSymbol, open: true)
          .padding(.horizontal, Tokens.Space.s)
          .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in keep { $0.symbol = width } }
        SymbolsOutcomeBadge.slot(.waiting)
          .padding(.horizontal, Tokens.Space.s)
          .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in keep { $0.badge = width } }
        HStack(spacing: Tokens.Space.s) {
          SymbolsOutcomeBadge.slot(.waiting)
          Color.clear.frame(width: reason)
        }
        .padding(.horizontal, Tokens.Space.s)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in keep { $0.outcome = width } }
        stages(stacked: false)
          .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in keep { $0.stage = width } }
        stages(stacked: true)
          .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in keep { $0.stageBelow = width } }
        ForEach(SymbolsColumn.allCases.filter { SymbolsGrid.width($0) != nil }) { column in
          SymbolsColumnTitle.LongestWord(column: column)
            .padding(.horizontal, Tokens.Space.s)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
              keep { $0.titles[column] = width }
            }
        }
        ForEach(SymbolsColumn.allCases) { column in
          SymbolsColumnTitle.LongestWord(column: column, short: true)
            .padding(.horizontal, Tokens.Space.s)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in
              keep { $0.shortTitles[column] = width }
            }
        }
        SymbolsColumnTitle.arrow(ascending: true)
          .padding(.leading, Tokens.Space.xxs)
          .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width in keep { $0.arrow = width } }
      }
      .fixedSize()
      .hidden()
      .accessibilityHidden(true)
    }

    private func keep(_ change: (inout SymbolsColumnRoom) -> Void) {
      var next = room ?? SymbolsColumnRoom(time: 0, outcome: 0)
      change(&next)
      room = next
    }

    /// Every stage's cell over one another, so the widest gives the width.
    private func stages(stacked: Bool) -> some View {
      ZStack {
        ForEach(SymbolStage.allCases, id: \.self) { stage in
          StageTrack(colors: SymbolStage.allCases.map { _ in .clear }, title: stage.title, stacked: stacked)
        }
      }
      .padding(.horizontal, Tokens.Space.s)
    }
  }
}

/// A column's title: a button that sorts by it; the sorted one shows ▲ or ▼ in blue.
struct SymbolsColumnTitle: View {
  let column: SymbolsColumn
  let fastMovers: Bool
  let order: SymbolsOrder
  @Environment(\.symbolsFit) private var fit

  /// The least height of a title that has another one under or over it, in points: the least size of a
  /// control on iOS and iPadOS (Apple HIG, Accessibility).
  static let stackedHeight: CGFloat = 28
  /// Titles over one another in a stacked column.
  static let stackedTitles: CGFloat = 2

  /// Where the arrow stands before its title: the compact table's time, which the card's edge follows, and
  /// the narrow table's figures, which the next title follows closely. Its volume has room after it alone:
  /// the longest of these titles, with the shortest one next.
  private var arrowFirst: Bool {
    switch fit.form {
    case .whole: false
    case .compact: column == .time
    case .narrow: column.isFigure && column != .volume && column != .time
    }
  }

  var body: some View {
    let sorted = order.column == column
    let title = column.title(fastMovers: fastMovers)
    let inGap = fit.arrowInGap(column)
    HStack(spacing: Tokens.Space.xxs) {
      Self.words(Text(fit.form == .narrow ? column.shortTitle(fastMovers: fastMovers) : title))
        .foregroundStyle(sorted ? Palette.textPrimary : Palette.textQuaternary)
        .fixedSize(horizontal: false, vertical: true)
        .overlay(alignment: arrowFirst ? .leading : .trailing) {
          if sorted && inGap {
            Self.arrow(ascending: order.ascending)
              .fixedSize()
              .padding(arrowFirst ? .trailing : .leading, Tokens.Space.xxs)
              // No width of its own, so it stands outside the title instead of over its letters.
              .frame(width: 0, alignment: arrowFirst ? .trailing : .leading)
          }
        }
      if sorted && !inGap { Self.arrow(ascending: order.ascending) }
    }
    // The whole of the column's title cell answers a tap, not the word alone.
    .multilineTextAlignment(fit.standsRight(column) ? .trailing : .leading)
    .frame(maxWidth: .infinity, minHeight: fit.titleHeight(column), alignment: fit.standsRight(column) ? .trailing : .leading)
    .contentShape(Rectangle())
    .accessibilityLabel(Text(title))
    .accessibilityAddTraits(sorted ? [.isSelected, .isButton] : .isButton)
  }

  private static func words(_ text: Text) -> some View {
    text
      .textCase(.uppercase)
      .font(Tokens.Typography.label)
      .tracking(Tokens.Typography.labelTracking)
  }

  static func arrow(ascending: Bool) -> some View {
    Image(systemName: ascending ? Self.ascending : Self.descending)
      .font(Tokens.Typography.chevron)
      .foregroundStyle(Palette.infoText)
  }

  /// SF Symbols of the sort direction.
  static let ascending = "arrowtriangle.up.fill"
  static let descending = "arrowtriangle.down.fill"

  /// The title's words over one another: the narrowest the title is with no word broken. For the column's width (`SymbolsColumnRoom.Probe`).
  struct LongestWord: View {
    let column: SymbolsColumn
    var short = false

    var body: some View {
      ZStack {
        let title = String(localized: short ? column.shortTitle(fastMovers: true) : column.title(fastMovers: true))
        ForEach(title.split(separator: " ").map(String.init), id: \.self) { word in
          SymbolsColumnTitle.words(Text(verbatim: word)).fixedSize()
        }
      }
    }
  }
}

/// A line's symbol with the OPEN badge of its position.
private struct SymbolsNameCell: View {
  let symbol: String
  let open: Bool

  var body: some View {
    HStack(spacing: Tokens.Space.s) {
      SymbolText(symbol)
        .font(Tokens.Typography.symbolCompact.monospaced())
        .fontWeight(.bold)
        .foregroundStyle(Palette.textPrimary)
      SymbolsLineBadge(open: open)
    }
  }
}

/// The OPEN badge (teal) beside a symbol with an open position.
private struct SymbolsLineBadge: View {
  let open: Bool

  var body: some View {
    if open {
      Badge(SymbolsText.position, color: Palette.accentText)
    }
  }
}

/// The fast mover rule behind an "i" button beside the Fast movers caption (mockup MacSymbols):
/// a real popover with the rule in one sentence.
private struct FastRuleButton: View {
  let rule: String
  @State private var open = false

  var body: some View {
    Button { open = true } label: {
      Image(systemName: InfoCaption.infoSymbol)
        .font(Tokens.Typography.caption)
        .foregroundStyle(Palette.textTertiary)
        .frame(minWidth: Tokens.Size.headerLink, minHeight: Tokens.Size.headerLink)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .linkPointer()
    .tip(Text(SymbolsText.fastRuleLabel))
    .accessibilityLabel(Text(SymbolsText.fastRuleLabel))
    .popover(isPresented: $open, arrowEdge: .bottom) {
      VStack(alignment: .leading, spacing: Tokens.Space.s) {
        CardLabel(SymbolsText.fastRuleLabel)
        Text(verbatim: rule)
          .font(Tokens.Typography.callout)
          .foregroundStyle(Palette.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
      }
      .padding(Tokens.Space.l)
      .frame(idealWidth: Tokens.Size.popover, maxWidth: Tokens.Size.popover, alignment: .leading)
      .background(Palette.surface)
    }
  }
}

/// ENTERED green, WAITING blue; SKIPPED, DROPPED and NOT REACHED neutral (mockup MacSymbols).
private struct SymbolsOutcomeBadge: View {
  let outcome: SymbolsOutcome

  var body: some View { Badge(outcome.title, color: outcome.color) }

  /// The badge in a slot as wide as the widest outcome badge in the shown language, so the words
  /// after it line up on every line and never run under a long badge ("NOT REACHED", "NO ALCANZADO").
  static func slot(_ outcome: SymbolsOutcome) -> some View {
    ZStack(alignment: .leading) {
      ForEach(SymbolsOutcome.allCases, id: \.self) { SymbolsOutcomeBadge(outcome: $0).hidden() }
      SymbolsOutcomeBadge(outcome: outcome)
    }
    .fixedSize()
  }
}

// MARK: - detail

/// The selected symbol (mockup MacSymbols, 300 pt, as tall as its content): the symbol, its price
/// and change, the screeners that found it and when, today's line, what happened in one word and
/// one caption, its fast bar's signals, every stage of its steps today with the time and the
/// measured value behind its footer link, and links to its chart and days.
struct SymbolsDetailPanel: View {
  @Environment(AppModel.self) private var model
  @AppStorage(ChartView.Keys.symbol) private var chartSymbol = ""
  /// Today's price line, kept while the same symbol's line is read again.
  @State private var dayLine: SymbolDayLine?
  /// The symbol whose line was read last, with a line or without; nil while another's is read.
  @State private var shownLineSymbol: String?
  let line: SymbolsLine

  /// SF Symbols of the chart link, the fast mover's bolt and the path steps.
  static let chartSymbol = "chart.xyaxis.line"
  static let fastSymbol = "bolt.fill"
  static let passedSymbol = "checkmark"
  static let droppedSymbol = "xmark"
  static let waitingSymbol = "clock"
  static let aheadSymbol = "minus"

  /// The line's price and change: live where the bot's quotes hold the symbol.
  private var shown: SymbolsPrice { SymbolsBoard.shown(line, live: model.shownPrice(line.symbol)) }

  var body: some View {
    let row = line.row
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          SymbolText(line.symbol)
            .font(Tokens.Typography.quote)
            .fontWeight(.bold)
            .foregroundStyle(Palette.textPrimary)
          SymbolsLineBadge(open: line.position)
          Spacer(minLength: Tokens.Space.s)
          Text(verbatim: shown.price.map { Money.price($0) } ?? Format.missing)
            .font(Tokens.Typography.figure)
            .foregroundStyle(Palette.textPrimary)
          if let change = SymbolsBoard.tableChange(shown.changePct) {
            Text(verbatim: change)
              .font(Tokens.Typography.captionMono)
              .fontWeight(.semibold)
              .foregroundStyle((shown.changePct ?? 0) < 0 ? Palette.droppedText : Palette.profitText)
          }
        }
        if let found = foundBy(row) {
          Text(verbatim: found)
            .font(Tokens.Typography.annotation)
            .foregroundStyle(Palette.textQuaternary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      .task(id: line) { await readDayLine() }
      let plotted = dayLine?.plotted
      DayLinePlace(closes: plotted?.closes, previousClose: plotted?.previousClose, loading: shownLineSymbol != line.symbol)
      if let row {
        let headline = SymbolsBoard.headline(row, stops: model.flow?.stops ?? [], sold: line.sold)
        SymbolHeadline(headline.title, caption: headline.caption, color: SymbolsOutcome(row).headlineColor)
      }
      if let mover = line.mover {
        Label {
          Text(verbatim: SymbolsBoard.fastNote(mover, time: Format.marketTime(mover.at.date)))
            .fixedSize(horizontal: false, vertical: true)
        } icon: {
          Image(systemName: Self.fastSymbol)
        }
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.warningText)
      }
      if let row {
        FooterDetail(SymbolsText.stepsToday,
          summary: String(localized: SymbolsText.stepsPassed(SymbolsBoard.stepsPassed(row), SymbolStage.allCases.count)),
          endsCard: false) {
          VStack(alignment: .leading, spacing: 0) {
            ForEach(SymbolsBoard.path(row)) { step in pathStep(step, row: row) }
          }
        }
      }
      ChipFlow(spacing: Tokens.Space.s) {
        HeaderLink(L10n.Symbols.openChart, systemImage: Self.chartSymbol, endsCard: true) {
          chartSymbol = line.symbol
          model.section = .chart
        }
        HeaderLink(L10n.Symbols.tradesAndDays, endsCard: true) { model.section = .trades }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.top, Tokens.Space.s)
      .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.thin) }
    }
    .padding(Tokens.Space.l)
    .frame(maxWidth: .infinity, alignment: .topLeading)
    .tickrCard()
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text(L10n.Symbols.detailLabel))
  }

  /// "Found by Top gainers #3, Most active #7 · first seen 09:41"; only the time without a
  /// screener; nil without either.
  private func foundBy(_ row: SymbolRowV1?) -> String? {
    guard let row, let seen = row.firstSeen?.date else { return nil }
    let time = Format.marketTime(seen)
    guard let screeners = SymbolsBoard.foundBy(row) else { return String(localized: SymbolsText.seen(time)) }
    return String(localized: SymbolsText.foundBy(screeners, time))
  }

  /// Reads the line again whenever the row changes; another symbol's line never stays shown.
  private func readDayLine() async {
    let symbol = line.symbol
    let previous = SymbolDayLine.previousClose(price: SymbolsBoard.price(line), changePct: line.row?.changePct)
    if shownLineSymbol != symbol {
      dayLine = nil
      shownLineSymbol = nil
    }
    let read = await model.symbolDayLine(symbol, previousClose: previous)
    guard !Task.isCancelled, line.symbol == symbol else { return }
    dayLine = read
    shownLineSymbol = symbol
  }

  private func pathStep(_ step: SymbolsBoard.Step, row: SymbolRowV1) -> some View {
    let reachedAt = SymbolsBoard.time(step, row: row)
    let (glyph, color): (String, Color) = switch step.mark {
    case .passed, .here(.passed): (Self.passedSymbol, Palette.profitText)
    case .here(.dropped): (Self.droppedSymbol, Palette.textTertiary)
    case .here(.waiting): (Self.waitingSymbol, Palette.infoText)
    case .here(.notReached): (Self.waitingSymbol, Palette.warningText)
    case .ahead: (Self.aheadSymbol, Palette.textQuaternary)
    }
    let detail = step.mark == .ahead ? String(localized: SymbolsText.stepNotReached) : step.detail
    let detailColor = switch step.mark {
    case .passed, .here(.passed): Palette.textTertiary
    case .ahead: Palette.textQuaternary
    case .here: color
    }
    return SymbolPathStep(systemImage: glyph, color: color, title: step.stage.title,
      time: step.mark == .ahead ? Format.missing : Format.marketTime(reachedAt), detail: detail,
      detailColor: detailColor, reached: step.mark != .ahead)
  }
}

// MARK: - colours and glyphs

extension SymbolRowV1 {
  /// One segment per stage (mockup MacSymbols): passed teal, where it stands blue when waiting,
  /// neutral when dropped and amber when not reached, a hairline where it never got.
  var trackColors: [Color] {
    SymbolStage.allCases.map { stage in
      if stage == self.stage {
        switch state {
        case .passed: return Palette.accent
        case .waiting: return Palette.info
        case .dropped: return Palette.textTertiary
        case .notReached: return Palette.warning
        }
      }
      return stage.order < self.stage.order || stage.order <= furthestOrder ? Palette.accent : Palette.separatorStrong
    }
  }
}

extension SymbolsOutcome {
  /// ENTERED green, WAITING blue; SKIPPED, DROPPED and NOT REACHED neutral (mockup MacSymbols).
  var color: Color {
    switch self {
    case .passed: Palette.profitText
    case .waiting: Palette.infoText
    case .skipped, .dropped, .notReached: Palette.textTertiary
    }
  }

  /// The detail headline's colour: green or blue as the badge, the text's own colour otherwise.
  var headlineColor: Color {
    switch self {
    case .passed, .waiting: color
    case .skipped, .dropped, .notReached: Palette.textPrimary
    }
  }
}

extension SymbolsTab {
  /// The Fast movers tab's bolt.
  static let fastMoversSymbol = "bolt.fill"
}

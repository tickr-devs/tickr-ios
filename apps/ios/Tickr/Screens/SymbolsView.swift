import SwiftUI
import TickrDesign
import TickrKit

// The Symbols screen behind Home's funnel (mockup IOSSymbols, 2026-11-25): every symbol of today by
// the funnel stage it got to, with why each one stopped in short, and the fast movers. A funnel
// stage or the Fast movers card's "Show all" pushes it on that tab; "‹ Home" goes back. The funnel
// tabs scroll sideways; a menu sorts the rows. A tap on a row pushes the symbol's detail. The rows
// are the full list, never capped; texts wrap, never cut. On an iPhone's side the date and the
// search move into the bar (a date the bar has no room for stands under the caption), the caption
// stands beside the switch and a row takes one line, so the list gets most of the screen.

struct SymbolsView: View {
  @Environment(AppModel.self) private var model
  @State private var places = Container.shared.openPlaces()
  @State private var filter = SymbolsFilter.all
  /// The tab still drawn while the screen slides away, its own already forgotten.
  @State private var leaving: SymbolsTab?
  /// The sort chosen in the menu; nil keeps the tab's own.
  @State private var order: SymbolsOrder?
  /// The symbol whose detail is pushed.
  @State private var selected: SelectedSymbol?
  /// The fast mover rule shows under its caption.
  @State private var showsRule = false
  /// The sort chips show under the controls.
  @State private var showsSort = false
  /// Whether the search field is typed in.
  @FocusState private var typing: Bool
  @Environment(\.verticalSizeClass) private var verticalSizeClass
  @Environment(\.dynamicTypeSize) private var typeSize

  /// Accessibility id of the screen, for the UI tests.
  static let id = "symbols"
  /// SF Symbols of the search field, the sort button and the sorted chip's direction.
  static let searchSymbol = "magnifyingglass"
  /// The field's own prompt: none, as the wrapping prompt is drawn under it (without one the
  /// field would draw its label there too).
  static let noPrompt = ""
  static let sortSymbol = "arrow.up.arrow.down"
  static let ascendingSymbol = "arrow.up"
  static let descendingSymbol = "arrow.down"
  /// The columns the sort chips offer, as the table's titles name them.
  static let sortColumns: [SymbolsColumn] = [.stage, .change, .last, .symbol, .screener, .atr, .volume, .dollars, .time]

  /// Width of the search field in the bar of a screen on its side, in points.
  static let barSearch: CGFloat = 300
  /// Widest the switch gets beside its caption on a screen on its side, in points.
  static let sideSwitch: CGFloat = 430

  /// The iPhone is on its side, and the text leaves room for the parts to share rows.
  private var sideways: Bool { verticalSizeClass == .compact && !typeSize.stacksRows }

  /// The tab and the search are kept across a fold (`OpenPlaces`).
  private var tab: SymbolsTab { places.symbolsTab ?? leaving ?? .stage(.screeners) }
  private var search: String { places.symbolsSearch }

  private var shownOrder: SymbolsOrder { order ?? SymbolsOrder.standard(tab) }

  var body: some View {
    Screen(L10n.Symbols.title, back: L10n.App.home) {
      EmptyView()
    } actions: {
      if sideways { searchField.frame(width: Self.barSearch) }
    } content: {
      if !sideways {
        ContextLine(text: context)
        searchField
      }
      tabs
      controls
      list
    }
    .sideSubtitle(sideways ? context : "")
    .accessibilityIdentifier(Self.id)
    .refreshable {
      await model.pull(AppModel.LiveOwner.flow)
      await model.refreshFlow()
    }
    .task(id: model.connection.url) { await model.followFlow() }
    .onChange(of: places.symbolsTab, initial: true) { _, new in
      if let new { leaving = new }
    }
    .navigationDestination(item: $selected) { item in
      SymbolDetailScreen(line: line(item.id)).pushedScreen()
    }
  }

  /// "Mon Nov 16 · 10:48 ET": the day and the end of the latest discovery pass; the bot's cause
  /// when no pass is recorded.
  private var context: String {
    let day = DayText.day(model.shownDay)
    guard let symbols = model.symbols else {
      return [day, model.symbolsError.map { _ in String(localized: L10n.ReadFailed.symbols) }]
        .compactMap { $0 }.joined(separator: Format.separator)
    }
    guard let asOf = symbols.asOf?.date else {
      return [day, symbols.asOfCause].compactMap { $0 }.joined(separator: Format.separator)
    }
    return String(localized: L10n.Symbols.context(day, Format.time(asOf)))
  }

  private var searchField: some View {
    HStack(spacing: Tokens.Space.s) {
      Image(systemName: Self.searchSymbol)
        .foregroundStyle(Palette.textQuaternary)
        .accessibilityHidden(true)
      // The prompt is drawn under the field, so it wraps at the largest text sizes where a
      // field's own prompt would end in "…"; the label stays for VoiceOver.
      ZStack(alignment: .leading) {
        if search.isEmpty {
          Text(L10n.Symbols.search)
            .foregroundStyle(Palette.textQuaternary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityHidden(true)
        }
        TextField(text: $places.symbolsSearch, prompt: Text(verbatim: Self.noPrompt)) { Text(L10n.Symbols.search) }
          .focused($typing)
          .accessibilityLabel(Text(L10n.Symbols.search))
          .textInputAutocapitalization(.characters)
          .autocorrectionDisabled()
          // The bar tints its own items.
          .foregroundStyle(Palette.textPrimary)
      }
      .font(Tokens.Typography.calloutMono)
    }
    .padding(.horizontal, Tokens.Space.m)
    .frame(minHeight: Tokens.Size.touchTarget)
    .background(Palette.chipFill, in: Capsule())
    .overlay { Capsule().strokeBorder(Palette.separatorStrong, lineWidth: Tokens.Stroke.thin).allowsHitTesting(false) }
    // A plain field answers in its own line of text only: the whole capsule starts typing.
    .contentShape(Capsule())
    .onTapGesture { typing = true }
  }

  // MARK: tabs and controls

  /// The funnel's stages as an underlined strip that scrolls sideways, chevrons between them, and
  /// the Fast movers apart after a divider.
  private var tabs: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal) {
        HStack(spacing: 0) {
          ForEach(SymbolsTab.all) { item in
            if item == .fastMovers {
              Rectangle().fill(Palette.separatorStrong).frame(width: Tokens.Stroke.thin, height: Tokens.Space.l)
                .padding(.horizontal, Tokens.Space.s)
            }
            Button {
              withAnimation(Tokens.Motion.quick) {
                places.symbolsTab = item
                order = nil
                filter = .all
                proxy.scrollTo(TabButton(tab: item), anchor: .center)
              }
            } label: {
              UnderlineTab(item.title, count: count(item), selected: item == tab,
                systemImage: item == .fastMovers ? SymbolsTab.fastMoversSymbol : nil)
                .font(Tokens.Typography.body)
            }
            .buttonStyle(.plain)
            // Its own id: the ForEach element's id (item.id) also covers the divider drawn
            // before Fast movers, which scrollTo found first and centred instead of the tab.
            .id(TabButton(tab: item))
            if case .stage(let stage) = item, stage != SymbolStage.allCases.last {
              Image(systemName: Symbols.next)
                .font(Tokens.Typography.chevron)
                .foregroundStyle(Palette.separatorStrong)
                .accessibilityHidden(true)
            }
          }
        }
        .frame(height: UnderlineTab.phoneHeight)
      }
      .withoutScrollIndicators()
      .overlay(alignment: .bottom) { Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.thin) }
      .onAppear { proxy.scrollTo(TabButton(tab: tab), anchor: .center) }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text(L10n.Symbols.stages))
  }

  /// The scroll id of a tab's button in the strip.
  private struct TabButton: Hashable {
    let tab: SymbolsTab
  }

  private func count(_ item: SymbolsTab) -> String {
    SymbolsBoard.count(item, symbols: model.symbols, movers: model.movers).map(String.init) ?? Format.missing
  }

  /// The All / Passed / Dropped here switch with counts and the stage's caption under it (beside
  /// it on an iPhone's side), or the fast movers' caption with an "i" that opens their rule under it
  /// (mockup IOSSymbols); then the sort button, whose chips open under them.
  private var controls: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      HStack(alignment: .center, spacing: Tokens.Space.s) {
        if case .stage = tab {
          SegmentSwitch(options: SymbolsFilter.allCases.map { ($0, Text(SymbolsText.filterCount($0, filterCount($0)))) },
            selection: $filter)
            .accessibilityLabel(Text(L10n.Symbols.show))
            .frame(maxWidth: sideways ? Self.sideSwitch : nil)
          if sideways {
            sideCaption
            Spacer(minLength: 0)
          }
        } else {
          if sideways { sideCaption } else { caption }
          if fastRule != nil { ruleButton }
          Spacer(minLength: 0)
        }
        sortMenu
      }
      if case .stage = tab {
        if !sideways { caption }
      } else if showsRule, let fastRule {
        Text(verbatim: fastRule)
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
          .transition(.opacity)
      }
      if showsSort {
        sortChips
          .transition(.opacity)
      }
    }
  }

  /// What the tab lists, in one sentence.
  private var caption: some View {
    Text(verbatim: SymbolsBoard.caption(tab, symbols: model.symbols))
      .font(Tokens.Typography.annotation)
      .foregroundStyle(Palette.textTertiary)
      .fixedSize(horizontal: false, vertical: true)
  }

  /// On an iPhone's side: the caption, and under it the date where the bar does not show it. Beside the
  /// switch it moves nothing on the page when it comes and goes.
  private var sideCaption: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      caption
      SideContext(text: context)
    }
  }

  /// The "i" beside the fast movers' caption: shows or hides their rule.
  private var ruleButton: some View {
    Button {
      withAnimation(Tokens.Motion.quick) { showsRule.toggle() }
    } label: {
      Image(systemName: InfoCaption.infoSymbol)
        .font(Tokens.Typography.callout)
        .foregroundStyle(showsRule ? Palette.infoText : Palette.textTertiary)
        .frame(width: Tokens.Size.touchTarget, height: Tokens.Size.touchTarget)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(SymbolsText.fastRuleLabel))
    .accessibilityAddTraits(showsRule ? .isSelected : [])
  }

  /// The sort button: opens the row of sort chips under the controls, in place (p-nomenus).
  private var sortMenu: some View {
    Button {
      withAnimation(Tokens.Motion.quick) { showsSort.toggle() }
    } label: {
      Image(systemName: Self.sortSymbol)
        .font(Tokens.Typography.headerSymbol)
        .foregroundStyle(Palette.infoText)
        .frame(width: Tokens.Size.touchTarget, height: Tokens.Size.touchTarget)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(L10n.Symbols.sort))
    .accessibilityAddTraits(showsSort ? .isSelected : [])
  }

  /// The table's columns as chips: the sorted one chosen, with its direction; a tap on it turns
  /// the direction, a tap on another sorts by that one.
  private var sortChips: some View {
    ChipFlow(spacing: Tokens.Space.s) {
      ForEach(Self.sortColumns) { column in
        let sorted = column == shownOrder.column
        Button {
          order = shownOrder.clicked(column)
        } label: {
          HStack(spacing: Tokens.Space.xxs) {
            Text(column.title(fastMovers: tab == .fastMovers))
            if sorted {
              Image(systemName: shownOrder.ascending ? Self.ascendingSymbol : Self.descendingSymbol)
                .imageScale(.small)
                .accessibilityHidden(true)
            }
          }
        }
        .buttonStyle(.chip(selected: sorted))
        .accessibilityAddTraits(sorted ? .isSelected : [])
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Text(L10n.Symbols.sort))
  }

  private func filterCount(_ filter: SymbolsFilter) -> Int {
    guard case .stage(let stage) = tab else { return 0 }
    return SymbolsBoard.rows(model.symbols?.rows ?? [], stage: stage, filter: filter, sort: .symbol, search: search).count
  }

  /// The fast mover rule in one sentence, or why there is none; nil before the movers are read.
  private var fastRule: String? {
    guard let movers = model.movers else {
      return model.moversError.map { _ in String(localized: L10n.ReadFailed.movers) }
    }
    return movers.rules.map(SymbolsBoard.fastRule) ?? movers.rulesCauseText
  }

  // MARK: list

  private var positions: Set<String>? { SymbolsBoard.held(model.status, live: model.isLive) }

  private var lines: [SymbolsLine] {
    SymbolsBoard.lines(tab, symbols: model.symbols, movers: model.movers, positions: positions,
      query: SymbolsQuery(filter: filter, search: search, order: shownOrder, live: { model.livePrice($0) }))
  }

  /// The line of `symbol`, also when the search or the tab no longer lists it.
  private func line(_ symbol: String) -> SymbolsLine {
    lines.first { $0.symbol == symbol }
      ?? SymbolsLine(symbol: symbol, row: model.symbols?.rows.first { $0.symbol == symbol },
        mover: model.movers?.movers.first { $0.symbol == symbol }, positions: positions)
  }

  private var list: some View {
    let shown = lines
    let fastMovers = tab == .fastMovers
    return VStack(alignment: .leading, spacing: 0) {
      LazyVStack(alignment: .leading, spacing: 0) {
        if loading {
          // Rows in the rows' own columns, lines and padding (mockup v102); the rows take their
          // place at once (`loadsInPlace` below).
          Skeleton(L10n.Common.loading) {
            VStack(alignment: .leading, spacing: 0) {
              ForEach(0..<SymbolsSkeleton.rows, id: \.self) { index in
                SymbolsSkeleton.row(index, sideways: sideways)
              }
            }
          }
        }
        ForEach(shown) { line in
          Button {
            selected = SelectedSymbol(id: line.symbol)
          } label: {
            SymbolListRow(line: line, fastMovers: fastMovers, sideways: sideways)
          }
          .buttonStyle(.plain)
          .accessibilityHint(Text(L10n.Symbols.rowHint))
        }
        if shown.isEmpty && !loading {
          Text(verbatim: emptyText)
            .font(Tokens.Typography.callout)
            .foregroundStyle(Palette.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(Tokens.Space.l)
        }
      }
      // One list per tab: rows of one tab never stay on screen under another tab's layout.
      .id(tab)
      if !shown.isEmpty {
        Text(L10n.Symbols.showingAll(shown.count))
          .font(Tokens.Typography.captionMono)
          .foregroundStyle(Palette.textQuaternary)
          .padding(Tokens.Space.l)
          .frame(maxWidth: .infinity, alignment: .center)
          .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.thin) }
      }
    }
    .tickrCard()
    .loadsInPlace(!loading)
    .accessibilityElement(children: .contain)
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
}

/// The symbol a pushed detail shows, as `navigationDestination(item:)` needs it.
private struct SelectedSymbol: Identifiable, Hashable {
  let id: String
}

// MARK: - rows

/// The day and the time of the latest discovery pass, or why there is none; wraps, never cut.
private struct ContextLine: View {
  let text: String

  var body: some View {
    Text(verbatim: text)
      .font(Tokens.Typography.captionMono)
      .foregroundStyle(Palette.textQuaternary)
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// The same on an iPhone's side, only where the bar does not show it whole.
private struct SideContext: View {
  @Environment(\.subtitleInBar) private var inBar
  let text: String

  var body: some View {
    if !inBar { ContextLine(text: text) }
  }
}

/// One row (mockup IOSSymbols): the symbol, its badge, then the price, change and time on the
/// right; the stage track with the stage name in the outcome's colour and why in short; on the
/// Fast movers tab the bar's signals that fired. On an iPhone's side the track stands between the
/// symbol and the figures, all on one line where they fit. A chevron, as the row pushes the detail. Every text wraps; none is cut.
private struct SymbolListRow: View {
  @Environment(AppModel.self) private var model
  @Environment(\.dynamicTypeSize) private var typeSize
  let line: SymbolsLine
  let fastMovers: Bool
  let sideways: Bool

  /// The line's price and change: live where the bot's quotes hold the symbol.
  private var shown: SymbolsPrice { SymbolsBoard.shown(line, live: model.livePrice(line.symbol)) }

  /// Width of the change on the first line, in points (the design's).
  static let changeWidth: CGFloat = 66
  /// Least width of the symbol on a screen on its side, in points, so the tracks line up.
  static let sideName: CGFloat = 80
  /// The time is as wide as its clock ("09:32") in its font, on one line, never a set width.
  static let timeShapes = FigureShapes.shapes([ClockText.minutes(.distantPast)])

  var body: some View {
    let row = line.row
    HStack(spacing: Tokens.Space.s) {
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        if sideways {
          ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
              name.frame(minWidth: Self.sideName, alignment: .leading)
              if let row {
                track(row).fixedSize()
                why(row)
              }
              Spacer(minLength: 0)
              figures
            }
            twoLines(row)
          }
        } else {
          twoLines(row)
        }
        // On the Fast movers tab only the signals that fired (mockup IOSSymbols).
        if fastMovers, let mover = line.mover {
          ChipFlow(spacing: Tokens.Space.s) {
            ForEach(SymbolsBoard.firedSignals(mover), id: \.self) { signal in
              MoverFigure(text: signal, fired: true)
            }
          }
        }
      }
      Chevron()
    }
    .padding(.horizontal, Tokens.Space.l)
    .padding(.vertical, Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .overlay(alignment: .top) { Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.thin) }
    .contentShape(Rectangle())
    .accessibilityElement(children: .combine)
  }

  /// The symbol with its figures, then the track and why under them.
  private func twoLines(_ row: SymbolRowV1?) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      // The figures stay on the symbol's line while they fit; at the largest text sizes they
      // move under it, each whole (a price or a change never breaks inside its number).
      ViewThatFits(in: .horizontal) {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          name
          Spacer(minLength: 0)
          figures
        }
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
          name
          ChipFlow(spacing: Tokens.Space.s) { figureParts }
        }
      }
      if let row {
        // From XXL the why stands under the track: beside it, it was left a column a letter
        // wide ("watching for its setup" one letter per line).
        if typeSize.stacksRows {
          VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            // Its stage's name wraps here: at its own width a Spanish name ran the row,
            // chevron and all, past the card's edge.
            track(row).fixedSize(horizontal: false, vertical: true)
            why(row)
          }
        } else {
          HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
            track(row).fixedSize()
            why(row)
          }
        }
      }
    }
  }

  private func track(_ row: SymbolRowV1) -> some View {
    StageTrack(colors: row.trackColors, title: line.stageTitle ?? row.furthest.title, titleColor: SymbolsOutcome(row).color)
  }

  @ViewBuilder private func why(_ row: SymbolRowV1) -> some View {
    if let why = SymbolsBoard.shortWhy(row) {
      Text(verbatim: why)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textSecondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }

  /// The bar's time on the Fast movers tab, else when a screener first listed it.
  private var time: Date? { fastMovers ? line.mover?.at.date : line.row?.firstSeen?.date }

  private var name: some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
      SymbolText(line.symbol)
        .font(Tokens.Typography.chip)
        .foregroundStyle(Palette.textPrimary)
      SymbolTagBadge(line: line)
    }
    .fixedSize()
  }

  /// The price, the change (at least the design's width, so the column lines up) and the time.
  private var figures: some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) { figureParts }
  }

  /// The three figures, each whole; under the symbol they flow onto as many lines as they need.
  @ViewBuilder private var figureParts: some View {
    Text(verbatim: shown.price.map { Money.price($0) } ?? Format.missing)
      .font(Tokens.Typography.calloutMono)
      .foregroundStyle(Palette.textPrimary)
      .fixedSize()
    Text(verbatim: SymbolsBoard.tableChange(shown.changePct) ?? Format.missing)
      .font(Tokens.Typography.annotation)
      .foregroundStyle((shown.changePct ?? 0) < 0 ? Palette.droppedText : Palette.profitText)
      .fixedSize()
      .frame(minWidth: Self.changeWidth, alignment: .trailing)
    SteadyFigure(time.map(Format.time) ?? Format.missing, shapes: Self.timeShapes, alignment: .trailing)
      .font(Tokens.Typography.annotation)
      .monospacedDigit()
      .foregroundStyle(Palette.textQuaternary)
      .fixedSize()
  }
}

/// The Symbols list while its rows load (mockup v102): skeleton rows in `SymbolListRow`'s shape — the
/// symbol and its badge, the price, the change and the time in the row's own column widths; the stage
/// track, the stage and why under them; the chevron's room. On an iPhone's side one line, as the row:
/// the symbol, the track, the stage and why, then the figures.
@MainActor
private enum SymbolsSkeleton {
  /// Skeleton rows in the list, as the board's.
  static let rows = 9
  /// Widths that differ row to row, in points, repeating: the symbol, its badge, the price and
  /// why.
  static let symbols: [CGFloat] = [44, 38, 50, 42, 36]
  static let badges: [CGFloat] = [48, 56, 40, 60, 52]
  static let prices: [CGFloat] = [46, 40, 52, 44, 38]
  static let whys: [CGFloat] = [110, 84, 130, 96, 72]
  /// Fixed blocks of a row, in points: the symbol's and the price's heights, the change, the
  /// stage track (and its height) and the stage's name.
  static let symbolHeight: CGFloat = 14
  static let priceHeight: CGFloat = 12
  static let change: CGFloat = 38
  static let track: CGFloat = 57
  static let trackHeight: CGFloat = 10
  static let stage: CGFloat = 58

  static func row(_ index: Int, sideways: Bool) -> some View {
    let pick = { (widths: [CGFloat]) in widths[index % widths.count] }
    return HStack(spacing: Tokens.Space.s) {
      if sideways {
        SkeletonBlock(.block(height: symbolHeight), width: pick(symbols))
          .frame(minWidth: SymbolListRow.sideName, alignment: .leading)
        stageParts(why: pick(whys))
        Spacer(minLength: 0)
        figures(price: pick(prices))
      } else {
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
          HStack(spacing: Tokens.Space.s) {
            SkeletonBlock(.block(height: symbolHeight), width: pick(symbols))
            SkeletonBlock(.pill, width: pick(badges))
            Spacer(minLength: 0)
            figures(price: pick(prices))
          }
          HStack(spacing: Tokens.Space.s) { stageParts(why: pick(whys)) }
        }
      }
      Chevron().hidden()
    }
    .padding(.horizontal, Tokens.Space.l)
    .padding(.vertical, Tokens.Space.m)
    .frame(maxWidth: .infinity, alignment: .leading)
    .overlay(alignment: .top) { SkeletonGridLine() }
  }

  /// The price, the change and the time.
  @ViewBuilder private static func figures(price: CGFloat) -> some View {
    SkeletonBlock(.block(height: priceHeight), width: price)
    SkeletonBlock(.line, width: change).frame(width: SymbolListRow.changeWidth, alignment: .trailing)
    SteadyFigure("", shapes: SymbolListRow.timeShapes)
      .font(Tokens.Typography.annotation)
      .monospacedDigit()
      .hidden()
      .overlay { SkeletonBlock(.line) }
  }

  /// The stage track, the stage's name and why.
  @ViewBuilder private static func stageParts(why: CGFloat) -> some View {
    SkeletonBlock(.block(height: trackHeight), width: track)
    SkeletonBlock(.line, width: stage)
    SkeletonBlock(.line, width: why)
  }
}

/// The OPEN badge (teal) beside a symbol with an open position.
private struct SymbolTagBadge: View {
  let line: SymbolsLine

  var body: some View {
    if line.position {
      Badge(SymbolsText.position, color: Palette.accentText)
    }
  }
}

/// One fast mover on Home, as on the Mac Overview (mockup Main, IOSHome): the symbol, its one main
/// signal (`SymbolsBoard.mainReason`, the one furthest past its rule) and the bar's time. Texts
/// wrap, never cut; the three figures are on the Symbols screen's Fast movers tab. No badge: the
/// row says why it moved, nothing more.
struct FastMoverLine: View {
  @Environment(\.dynamicTypeSize) private var typeSize
  let mover: FastMoverV1
  let rules: FastMoverRulesV1?

  var body: some View {
    Group {
      // From XXL the reason takes the whole width under the symbol and its time: as a middle
      // column it left the time so narrow that the clock broke ("14:" over "38").
      if typeSize.stacksRows {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
          HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
            symbol
            Spacer(minLength: 0)
            time
          }
          reason
        }
      } else {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          symbol
          reason
          Spacer(minLength: 0)
          time
        }
      }
    }
    .accessibilityElement(children: .combine)
  }

  private var symbol: some View {
    SymbolText(mover.symbol)
      .font(Tokens.Typography.chip)
      .foregroundStyle(Palette.textPrimary)
  }

  private var reason: some View {
    Text(verbatim: SymbolsBoard.mainReason(mover, rules: rules))
      .font(Tokens.Typography.subheadline)
      .foregroundStyle(Palette.warningText)
      .fixedSize(horizontal: false, vertical: true)
  }

  /// When the bar moved; a clock never breaks inside itself.
  private var time: some View {
    Text(verbatim: Format.time(mover.at.date))
      .font(Tokens.Typography.annotation)
      .foregroundStyle(Palette.textQuaternary)
      .fixedSize()
  }
}

// MARK: - the Fast movers card on Home

/// The day's fast movers on Home (mockup IOSHome): the newest few rows, one main reason each,
/// then "Show all N ›" pushing the Symbols screen on its Fast movers tab. The rule that flags a
/// fast mover is behind the "i" beside the title, shown in place. A new mover rises in as it
/// arrives, a real event of the bot.
struct FastMoversCard: View {
  let movers: MoversV1?
  /// The strip of a failed read (board CardStale); nil while the reads answer.
  let stale: CardStale?
  @Environment(AppModel.self) private var model
  /// Home pushes the Symbols screen when a tab of it opens.
  @State private var places = Container.shared.openPlaces()
  /// The rule is shown under the title.
  @State private var showsRule = false

  /// Rows the card shows; the rest are on the Symbols screen.
  static let rowCap = 3

  /// The fast mover rule in one sentence, or why the bot sent none; nil before the movers are read.
  private var rule: String? {
    guard let movers else { return nil }
    return movers.rules.map(SymbolsBoard.fastRule) ?? movers.rulesCauseText
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      // Always there, dimmed until the movers load.
      CardTitleRow(L10n.FastMovers.title, reach: Tokens.Space.m) { ruleButton }
      if showsRule, let rule {
        Text(verbatim: rule)
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textSecondary)
          .fixedSize(horizontal: false, vertical: true)
          .transition(.opacity)
      }
      if let movers {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          if movers.movers.isEmpty {
            Text(verbatim: movers.rulesCauseText ?? String(localized: L10n.FastMovers.none))
              .font(Tokens.Typography.callout)
              .foregroundStyle(Palette.textTertiary)
              .fixedSize(horizontal: false, vertical: true)
          }
          let shown = Array(movers.movers.prefix(Self.rowCap))
          ForEach(Array(shown.enumerated()), id: \.element.symbol) { index, mover in
            FastMoverLine(mover: mover, rules: movers.rules).rise(step: index)
          }
          .animation(Tokens.Motion.standard, value: shown.map(\.symbol))
        }
        .staleDimmed(stale)
      } else if stale == nil {
        Skeleton(L10n.Common.loading) { SkeletonRows(Tokens.Loading.fewRows) }
      }
      if let movers, !movers.movers.isEmpty {
        CardFooterLink(L10n.FastMovers.showAll, count: movers.movers.count) { places.symbolsTab = .fastMovers }
      }
      CardStaleStrip(stale) { [model] in await model.retry(.movers) }
    }
    .loadsInPlace(movers != nil || stale != nil)
    .padding(Tokens.Space.l)
    .frame(maxWidth: .infinity, alignment: .leading)
    .tickrCard()
  }

  /// The "i" beside the title: shows or hides the rule, as on the Symbols screen.
  private var ruleButton: some View {
    Button {
      withAnimation(Tokens.Motion.quick) { showsRule.toggle() }
    } label: {
      Image(systemName: InfoCaption.infoSymbol)
        .font(Tokens.Typography.callout)
        .foregroundStyle(showsRule ? Palette.infoText : Palette.textTertiary)
        // Laid out at the glyph's size on the card's trailing inset, as the footer's chevron; the
        // tap area reaches a touch target.
        .touchReach()
    }
    .buttonStyle(.plain)
    .disabled(rule == nil)
    .accessibilityLabel(Text(SymbolsText.fastRuleLabel))
    .accessibilityAddTraits(showsRule ? .isSelected : [])
  }
}

// MARK: - detail

/// A symbol's detail, pushed from the list (mockup IOSSymbols): the symbol, when it was first seen,
/// its price and change and today's line, then what happened in one word and one caption with
/// its fast bar's signals, its steps today behind its footer link, and the chart link.
private struct SymbolDetailScreen: View {
  @Environment(AppModel.self) private var model
  /// Today's price line, kept while the same symbol's line is read again.
  @State private var dayLine: SymbolDayLine?
  /// The symbol whose line was read last, with a line or without; nil while another's is read.
  @State private var shownLineSymbol: String?
  let line: SymbolsLine

  /// The line's price and change: live where the bot's quotes hold the symbol.
  private var shown: SymbolsPrice { SymbolsBoard.shown(line, live: model.livePrice(line.symbol)) }

  /// SF Symbols of the chart link, the fast mover's bolt and the path steps.
  static let chartSymbol = "chart.xyaxis.line"
  static let fastSymbol = "bolt.fill"
  static let passedSymbol = "checkmark"
  static let droppedSymbol = "xmark"
  static let waitingSymbol = "clock"
  static let aheadSymbol = "minus"

  var body: some View {
    let row = line.row
    // The title is the ticker itself, data that no catalog translates.
    Screen(LocalizedStringResource(stringLiteral: line.symbol), back: L10n.Symbols.title) {
      VStack(alignment: .leading, spacing: Tokens.Space.xs) {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
          SymbolTagBadge(line: line)
          Spacer(minLength: Tokens.Space.s)
          if let seen = row?.firstSeen?.date {
            Text(SymbolsText.seen(Format.time(seen)))
              .font(Tokens.Typography.annotation)
              .foregroundStyle(Palette.textQuaternary)
          }
        }
        // The price with its change and the shown day on one line while they fit, else the day
        // under them (the largest text sizes); a number never breaks inside itself.
        ViewThatFits(in: .horizontal) {
          HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
            priceAndChange
            Spacer(minLength: Tokens.Space.s)
            shownDay
          }
          VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            ChipFlow(spacing: Tokens.Space.s) { priceAndChangeParts }
            shownDay
          }
        }
        .task(id: line) { await readDayLine() }
        let plotted = dayLine?.plotted
        DayLinePlace(closes: plotted?.closes, previousClose: plotted?.previousClose, loading: shownLineSymbol != line.symbol)
      }
      if row != nil || line.mover != nil {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          if let row {
            let headline = SymbolsBoard.headline(row, stops: model.flow?.stops ?? [], sold: line.sold)
            SymbolHeadline(headline.title, caption: headline.caption, color: SymbolsOutcome(row).headlineColor)
          }
          if let mover = line.mover {
            Label {
              Text(verbatim: SymbolsBoard.fastNote(mover, time: Format.time(mover.at.date)))
                .fixedSize(horizontal: false, vertical: true)
            } icon: {
              Image(systemName: Self.fastSymbol)
            }
            .font(Tokens.Typography.annotation)
            .foregroundStyle(Palette.warningText)
          }
          if let row {
            FooterDetail(SymbolsText.stepsToday,
              summary: String(localized: SymbolsText.stepsPassed(SymbolsBoard.stepsPassed(row), SymbolStage.allCases.count))) {
              VStack(alignment: .leading, spacing: 0) {
                ForEach(SymbolsBoard.path(row)) { step in pathStep(step, row: row) }
              }
            }
          }
        }
        .detailCard()
      }
      ChipFlow(spacing: Tokens.Space.s) {
        HeaderLink(L10n.Symbols.openChart, systemImage: Self.chartSymbol) {
          model.selectedSymbol = line.symbol
          model.selectedTab = .chart
        }
      }
    }
  }

  private var priceAndChange: some View {
    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) { priceAndChangeParts }
  }

  /// The price and its change, each whole; at the largest sizes the change flows under the price.
  @ViewBuilder private var priceAndChangeParts: some View {
    Text(verbatim: shown.price.map { Money.price($0) } ?? Format.missing)
      .font(Tokens.Typography.metric)
      .foregroundStyle(Palette.textPrimary)
      .fixedSize()
    if let change = SymbolsBoard.tableChange(shown.changePct) {
      Text(verbatim: change)
        .font(Tokens.Typography.calloutMono)
        .fontWeight(.semibold)
        .foregroundStyle((shown.changePct ?? 0) < 0 ? Palette.droppedText : Palette.profitText)
        .fixedSize()
    }
  }

  /// The shown day: "today", or the recorded day the line is of.
  private var shownDay: some View {
    Group {
      if model.isLive { Text(SymbolsText.today) } else { Text(verbatim: DayText.day(model.shownDay)) }
    }
    .font(Tokens.Typography.annotation)
    .foregroundStyle(Palette.textQuaternary)
    .fixedSize(horizontal: false, vertical: true)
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
      time: step.mark == .ahead ? Format.missing : reachedAt.map(Format.time) ?? Format.missing, detail: detail,
      detailColor: detailColor, reached: step.mark != .ahead)
  }
}

private extension View {
  /// A section of the detail in a card.
  func detailCard() -> some View {
    padding(Tokens.Space.l).frame(maxWidth: .infinity, alignment: .leading).tickrCard()
  }
}

// MARK: - colours and glyphs

extension SymbolRowV1 {
  /// One segment per stage (mockup IOSSymbols): passed teal, where it stands blue when waiting,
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
  /// ENTERED green, WAITING blue; SKIPPED, DROPPED and NOT REACHED neutral (mockup IOSSymbols).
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

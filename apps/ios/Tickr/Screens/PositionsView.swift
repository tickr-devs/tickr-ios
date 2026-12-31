import SwiftUI
import TickrDesign
import TickrKit

/// Open positions (IOS2Position board): one picker chip per position where there are several, then
/// the selected one with its result big, its price against entry and stop, its protection (the
/// broker stop, three figures, the steps behind "How it was protected ›") and its Close card. Close
/// all, which is about no single position, stands in the title row beside the count.
/// Prices come from the captured bars (`PositionsModel`), for display only.
struct PositionsView: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(AppModel.self) private var model
  @State private var prices = Container.shared.positionsModel()
  @State private var watching = Container.shared.watchingModel()
  /// The screen's width, and how much of it the title row needs with Close all in it (`PositionsBarRoom`).
  @State private var width: CGFloat?
  @State private var barNeeds: CGFloat?
  @Environment(\.windowButtons) private var windowButtons

  var body: some View {
    Screen(L10n.App.positions, tab: .positions) {
      // The slots in use, mono and dim at the end of the title row, as on the design.
      if model.isLive, let status = model.status, let limit = model.settings?.risk.maxOpenPositions {
        let slots = Slots.withPending(String(localized: L10n.Positions.slots(Slots.used(status), limit)), status)
        // Beside Close all the count alone, so the row keeps room for the title once it scrolls up.
        Text(verbatim: barCloseAll ? barCount : slots)
          .font(Tokens.Typography.annotation)
          .foregroundStyle(Palette.textQuaternary)
          .contentTransition(.numericText())
          // Beside Close all the bar offers it almost no width, and it broke into a column of words.
          .fixedSize(horizontal: barCloseAll, vertical: false)
      }
      if barCloseAll {
        // A bar item is offered almost no width: its own size, so its words never wrap there.
        closeAll(compact: true).fixedSize().padding(.leading, Tokens.Space.xs)
      }
    } content: {
      if closeAllShown {
        // Where the title row has no room for it (large text, a longer language) the full card opens
        // the page; that one says itself why a press was not carried out.
        if barCloseAll { CommandNoteLine(.command(PositionsCloseAll.command)) } else { closeAll(compact: false) }
      }
      if !model.isLive {
        // A recorded day has no open positions: they are today's, live. What it watched follows.
        Text(L10n.Home.pastDayNote(DayText.day(model.shownDay.noonInNewYork)))
          .font(Tokens.Typography.subheadline)
          .foregroundStyle(Palette.textTertiary)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(Tokens.Space.l)
          .tickrCard()
          .rise()
        // Of a finished day only what it recorded: with nothing recorded, no card about waiting "now".
        if watching.watching.map({ !$0.rows.isEmpty }) ?? true {
          WatchingCard(watching: watching.watching, stale: watching.stale) { [watching] in await watching.retry() }
            .rise(step: PositionDetail.Order.watching.rawValue)
        }
      } else if let status = model.status {
        let positions = Board.positions(status)
        if positions.isEmpty {
          ContentUnavailableView {
            Label { Text(L10n.Positions.none) } icon: { Image(systemName: EmptyState.nothingSymbol) }
          } description: {
            if model.restsBySchedule || !model.isFresh {
              // Off by its schedule, or silent: what the last status says is history and would
              // contradict Home; say what Home's headline says ("Bot is off until …").
              Text(verbatim: model.headline.text)
            } else if let block = status.entryBlock {
              Text(verbatim: ApiText.entryBlock(block))
            } else {
              Text(L10n.Positions.watching)
            }
          }
          // Without positions the Close tip lights what says so.
          .tourTarget(.position)
          .rise()
        } else {
          // One position needs no choice: its chip would repeat the card's own title. The free slots
          // beside it go too; the title row says how many are used.
          if positions.count > 1 {
            PositionChips(positions: positions, status: status, marks: prices.marks.filter { model.isCurrent($0.value) })
              .rise(step: PositionDetail.Order.chips.rawValue)
          }
          if let position = positions.first(where: { $0.symbol == model.selectedSymbol }) ?? positions.first {
            PositionDetail(position: position, status: status, marks: prices.marks[position.symbol])
              .id(position.symbol)
              .transition(.asymmetric(insertion: .moving(from: .trailing, reduceMotion: reduceMotion), removal: .opacity))
            PositionCloseCard(position: position)
              // With one position open this card is what the tour's Close tip lights.
              .background { if !closeAllShown { Color.clear.tourTarget(.closePositions) } }
              .rise(step: PositionDetail.Order.close.rawValue)
          }
          // Why the close cards rest. While the link is down the connection line at the top says it.
          if model.response?.silent == true, model.fetchError == nil {
            Text(CommandCardText.offWhileUntrusted)
              .font(Tokens.Typography.footnote)
              .foregroundStyle(Palette.lossText)
              .fixedSize(horizontal: false, vertical: true)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
        WatchingCard(watching: watching.watching, stale: watching.stale) { [watching] in await watching.retry() }
          .rise(step: PositionDetail.Order.watching.rawValue)
      } else {
        NoStatusCard(title: L10n.App.positions) {
          VStack(alignment: .leading, spacing: Tokens.Space.l) {
            SkeletonTiles(Tokens.Loading.tiles)
            SkeletonLines(Tokens.Loading.lines, leadingValue: true)
          }
        }
      }
    }
    .background(alignment: .top) {
      PositionsBarRoom(title: String(localized: L10n.App.positions), count: barCount,
        closeAll: String(localized: CommandCardText.closeAllShort),
        done: String(localized: CommandCardText.closeAllDone), demo: model.connection.showsDemo)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { barNeeds = $0 }
        .frame(width: 0, height: 0)
    }
    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    // The first status takes the skeleton's place without rising (design-system "Loading").
    .loadsInPlace(!model.isLive || model.firstReadDone)
    .animation(Tokens.Motion.standard, value: model.selectedSymbol)
    .refreshable {
      await model.pull(AppModel.LiveOwner.status, AppModel.LiveOwner.quotes, AppModel.LiveOwner.account)
      await model.refresh()
      if let url = model.connection.url, let status = model.status { await prices.load(url, status: status) }
      if let url = model.connection.url { await watching.load(url, day: model.shownDay) }
    }
    .task(id: model.connection.url) { await model.followAccount() }
    .task(id: WatchKey(url: model.connection.url, day: model.shownDay)) {
      guard let url = model.connection.url else { return }
      await watching.follow(url, day: model.shownDay)
    }
    .task(id: PriceFollowKey(model)) {
      guard let url = model.connection.url, model.status?.positions.isEmpty == false else { return }
      await prices.follow(url)
    }
  }

  /// Close all has its place: positions are open now, and it sells more than the one shown.
  private var closeAllShown: Bool {
    model.isLive && model.status?.positions.isEmpty == false && model.closeAllStands
  }
  private var barCloseAll: Bool {
    closeAllShown && PositionsBarRoom.fits(barNeeds, in: width, besides: windowButtons.width, at: typeSize)
  }

  /// "3 of 20"; empty while the limit is not known.
  private var barCount: String {
    guard let status = model.status, let limit = model.settings?.risk.maxOpenPositions else { return "" }
    return String(localized: L10n.Positions.count(Slots.used(status), limit))
  }

  private func closeAll(compact: Bool) -> some View {
    PositionsCloseAll(positions: model.status.map { Board.positions($0) } ?? [],
      marks: prices.marks.filter { model.isCurrent($0.value) }, compact: compact)
      .tourTarget(.closePositions)
  }

  private struct WatchKey: Hashable {
    let url: URL?
    let day: WireDate
  }
}

/// The title row with Close all in it, laid out and not drawn: its width says whether the row fits the
/// screen with its title whole.
struct PositionsBarRoom: View {
  let title: String
  /// The slots in use, "3 of 20".
  let count: String
  let closeAll: String
  /// Close all's title once every position is sold.
  let done: String
  /// The demo day's badge stands in the row too.
  let demo: Bool

  /// Whether a row that needs `needs` points has them on a screen `width` wide, `buttons` points of
  /// which an iPad window's own buttons take; nil: not measured yet. At
  /// the accessibility sizes the small card stacks its words and is taller than a bar.
  static func fits(_ needs: CGFloat?, in width: CGFloat?, besides buttons: CGFloat = 0, at size: DynamicTypeSize) -> Bool {
    guard !size.isAccessibilitySize else { return false }
    guard let needs, let width else { return true }
    return needs <= width - buttons
  }

  var body: some View {
    HStack(spacing: Tokens.Space.xs) {
      // The system keeps a bar's title at its default size.
      Text(verbatim: title).font(Tokens.Typography.headline).dynamicTypeSize(.large)
        .padding(.trailing, Tokens.Space.s)
      if demo { EnvironmentBadge.demoDay }
      Text(verbatim: count).font(Tokens.Typography.annotation)
      CompactCardRoom(Text(verbatim: closeAll), done: Text(verbatim: done)).padding(.leading, Tokens.Space.xs)
    }
    .padding(.horizontal, Tokens.Space.l)
    .fixedSize()
    .hidden()
  }
}

/// Close all (button library: a destructive card held 2 s), small in the title row or full on the page: POST
/// /commands/emergency, which cancels the bot's working entry orders and closes every position it
/// holds at market. The hold is the confirmation; VoiceOver's question also says how many they are
/// and about what they are worth.
struct PositionsCloseAll: View {
  @Environment(AppModel.self) private var model
  let positions: [Position]
  /// Current marks by symbol; a position without one counts at its entry price.
  let marks: [String: PositionMarks]
  /// The small card of the title row.
  let compact: Bool

  /// The command Close all sends: the existing emergency (docs/api.md), never a new one.
  static let command = OperatorCommand.emergency

  /// About what the positions are worth: quantity times the current mark, else the entry price.
  static func worth(_ positions: [Position], marks: [String: PositionMarks]) -> Decimal {
    positions.reduce(0) { sum, position in
      sum + position.quantity.value * (marks[position.symbol]?.last ?? position.entryPrice.value)
    }
  }

  var body: some View {
    let phase = model.phase(Self.command)
    let count = positions.count
    let sent = CommandPress.command(Self.command)
    FollowedCard(sent) {
      ActionCard(Text(CommandCardText.closeAllTitle(count)), done: Text(CommandCardText.closeAllDone),
        consequence: Text(CommandCardText.closeAllLine(Money.usd(Self.worth(positions, marks: marks)))),
        symbol: BotControl.flattenSymbol, tone: .loss, press: .hold(seconds: Tokens.Hold.closeAllSeconds),
        phase: phase, busy: Text(sent.busyTitle), busyLine: Text(model.desk.line(sent)),
        compact: compact ? Text(CommandCardText.closeAllShort) : nil) {
        Task { await BotControl.send(Self.command, model: model) }
      }
      // It stays where it is while the bot already sells every position, and rests: a second close
      // of them all would only be refused.
      .commandOff(phase == .ready && (!model.canCommand || model.closeAllRests),
        model.linkRest ?? (model.closeAllRests ? model.closeAllRest : nil))
    }
  }
}

private struct PositionChips: View {
  @Environment(AppModel.self) private var model
  let positions: [Position]
  /// The status `positions` were read from, as for the card under the chips (`PositionDetail`).
  let status: StatusV1
  let marks: [String: PositionMarks]

  /// Slots the bot may still fill, from max_open_positions in its settings; none while unknown.
  private var freeSlots: Int {
    guard let limit = model.settings?.risk.maxOpenPositions else { return 0 }
    return Slots.free(status, limit: limit)
  }

  /// Least columns of the chip row. Positions and free slots share the row equally and empty
  /// columns fill the rest, so two chips without a free slot take two thirds of it, never all.
  static let columns = 3
  /// Least height of a chip, in points.
  static let chipHeight: CGFloat = 40

  var body: some View {
    // A tab never wraps or cuts its symbol or result: the equal row when every tab fits whole,
    // else the tabs at their own width in a sideways scroll.
    ViewThatFits(in: .horizontal) {
      row(stretch: true)
      ScrollView(.horizontal) { row(stretch: false) }
        .withoutScrollIndicators()
    }
    .animation(Tokens.Motion.standard, value: positions.map(\.symbol))
  }

  @ViewBuilder
  private func row(stretch: Bool) -> some View {
    let selected = model.selectedSymbol ?? positions.first?.symbol
    let empty = stretch ? max(0, Self.columns - positions.count - freeSlots) : 0
    HStack(spacing: Tokens.Space.s) {
      ForEach(positions, id: \.symbol) { position in
        let isSelected = position.symbol == selected
        Button {
          model.selectedSymbol = position.symbol
        } label: {
          VStack(spacing: Tokens.Space.xxs) {
            HStack(spacing: Tokens.Space.xs) {
              // Every tab carries its stop's dot, as on the Mac and the Main board: green verified,
              // amber pending, red missing (`StopState.tone`); the words are the tab's accessibility value.
              StopDot(status.coverState(position))
              SymbolText(position.symbol)
            }
            .font(Tokens.Typography.footnoteMonoBold)
            .fixedSize()
            if let unrealized = marks[position.symbol]?.unrealized {
              Text(verbatim: Money.signedUSD(unrealized))
                .font(Tokens.Typography.annotationBold)
                .foregroundStyle(Palette.result(unrealized))
                .contentTransition(.numericText())
                .fixedSize()
            }
          }
          .padding(.horizontal, Tokens.Space.s)
          .frame(maxWidth: stretch ? .infinity : nil, minHeight: Self.chipHeight)
          .foregroundStyle(Palette.textPrimary)
          .background(
            RoundedRectangle(cornerRadius: Tokens.Radius.large, style: .continuous)
              .fill(isSelected ? Palette.info.opacity(Tokens.Opacity.wash) : Palette.surface))
          .overlay(
            RoundedRectangle(cornerRadius: Tokens.Radius.large, style: .continuous)
              .strokeBorder(isSelected ? Palette.info : Palette.separatorStrong))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityValue(Text(verbatim: status.coverTitle(position)))
        .transition(.scale(scale: Tokens.Motion.enterScale).combined(with: .opacity))
      }
      ForEach(0..<freeSlots, id: \.self) { _ in
        // Plain text beside the chips, not a chip (IOS2Position): a hollow dot, where a position's
        // tab has its stop's dot, and "Free". A free slot does nothing when tapped.
        HStack(spacing: Tokens.Space.xs) {
          Circle()
            .strokeBorder(Palette.textQuaternary, lineWidth: Tokens.Stroke.regular)
            .frame(width: Tokens.Size.dotSmall, height: Tokens.Size.dotSmall)
          Text(L10n.Positions.freeSlot)
        }
        .font(Tokens.Typography.footnote)
        .fixedSize()
        .padding(.horizontal, Tokens.Space.s)
        .frame(maxWidth: stretch ? .infinity : nil, minHeight: Self.chipHeight)
        .foregroundStyle(Palette.textQuaternary)
        .accessibilityElement(children: .combine)
      }
      ForEach(0..<empty, id: \.self) { _ in
        Color.clear.frame(maxWidth: .infinity).accessibilityHidden(true)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
  }
}

private struct PositionDetail: View {
  /// Order in which the blocks rise in (`rise(step:)`).
  enum Order: Int { case chips = 1, title, levels, protection, close, watching }

  @Environment(AppModel.self) private var model
  @Environment(\.dynamicTypeSize) private var typeSize
  let position: Position
  /// The status `position` was read from, never the model's latest: a sold position's card fades out
  /// with its old position, whose stop is off, and the next status no longer has its close, so the
  /// two together would flash a missing stop.
  let status: StatusV1
  let marks: PositionMarks?
  /// Whether this position's question was answered "I did not sell it" (kept by the model, so it
  /// outlives this detail; `HandSaleAnswers`).
  private var keptOpen: Binding<Bool> {
    let symbol = position.symbol
    return Binding { model.handSale.isKept(symbol) } set: { model.handSale.set(symbol, kept: $0) }
  }

  var body: some View {
    let entry = position.entryPrice.value
    let stop = position.stop.price?.value
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      // As on the design: the symbol with its shares, entry and fill time under it; the open result
      // with the last price and R at the right. At large text sizes the result goes under.
      RowStack(alignment: .bottom, spacing: Tokens.Space.s) {
        VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
          SymbolText(position.symbol)
            .font(Tokens.Typography.hero)
            .fixedSize()
          PartsText(L10n.Positions.shares(position.quantity.grouped, Money.price(position.entryPrice.value),
            Format.clock(position.openedAt.date)))
            .font(Tokens.Typography.annotation)
            .foregroundStyle(Palette.textTertiary)
            // Wraps beside the result rather than being cut.
            .fixedSize(horizontal: false, vertical: true)
        }
        .layoutPriority(1)
        Spacer(minLength: 0)
        if let marks {
          // An old last bar (capture stopped, a past session) is shown as history: muted and
          // dated, never as a live result.
          let current = model.isCurrent(marks)
          VStack(alignment: typeSize.stacksRows ? .leading : .trailing, spacing: Tokens.Space.xxs) {
            result(marks.unrealized)
              .foregroundStyle(current ? Palette.result(marks.unrealized) : Palette.textQuaternary)
              .contentTransition(.numericText())
            Text(marks.resultR.map { (marks.isLive ? L10n.Positions.bidAndR : L10n.Positions.lastAndR)(
              Money.price(marks.last), Risk.text($0)) } ?? marks.priceText)
              .font(Tokens.Typography.annotation)
              .foregroundStyle(Palette.textTertiary)
            if !current {
              Text(L10n.Positions.asOf(Format.clock(marks.lastAt.addingTimeInterval(PositionMarks.barSeconds))))
                .font(Tokens.Typography.annotationBold)
                .foregroundStyle(Palette.warningText)
            }
          }
          .accessibilityElement(children: .combine)
        }
      }
      .rise(step: Order.title.rawValue)

      // A tap on the drawing opens the Chart tab on this symbol.
      Button {
        model.selectedSymbol = position.symbol
        model.selectedTab = .chart
      } label: {
        LevelsCard(entry: entry, stop: stop, watched: position.stop.state == .watched, marks: marks,
          current: marks.map(model.isCurrent) ?? false)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityHint(Text(L10n.Flow.openOnChart))
      .rise(step: Order.levels.rawValue)
      let closing = status.closeSteps(position)
      let cover = (state: status.coverState(position), title: status.coverTitle(position))
      let soldElsewhere = status.mismatch(of: position.symbol).flatMap { $0.brokerHoldsNone ? $0 : nil }
      let answering = model.phase(.soldByHand(position.symbol)) != .ready
      ProtectionCard(position: position, marks: marks, brokerReadAt: status.freshness.lastBrokerReadAt?.date,
        reconciled: model.isFresh && model.account?.stale == false, closing: closing,
        waiting: status.awaitsItsStop(position), cover: cover, soldElsewhere: soldElsewhere,
        kept: keptOpen, answering: answering)
        .rise(step: Order.protection.rawValue)
    }
  }

  /// The open result, always whole on one line: beside the entry facts they wrap for it; under them,
  /// at the largest text sizes, a long one ("+$233,331.84") takes the first size that fits.
  @ViewBuilder
  private func result(_ unrealized: Decimal) -> some View {
    let figure = Text(verbatim: Money.signedUSD(unrealized))
    if typeSize.stacksRows {
      ViewThatFits(in: .horizontal) {
        figure.font(Tokens.Typography.metric)
        figure.font(Tokens.Typography.calloutMono.bold())
        figure.font(Tokens.Typography.captionMono.bold())
      }
    } else {
      figure.font(Tokens.Typography.metric).fixedSize()
    }
  }
}

/// The design's risk band: entry and stop as two dashed levels, with the price since the
/// fill as a line over a soft area, all on one price scale measured in R (entry to stop) so the
/// entry sits near the middle and the stop near the bottom with room under it. Without bars only
/// the levels show, with a note that the price line waits for them.
private struct LevelsCard: View {
  /// Height of the band drawing, in points.
  static let height: CGFloat = 112
  /// Width of the price line, in points.
  static let priceLine: CGFloat = 2.4
  /// Largest text size of the level labels: they sit on their lines in a drawing of fixed height,
  /// so larger text would cover the other level. The levels are also in the drawing's VoiceOver label.
  static let largestLabelSize = DynamicTypeSize.xxLarge

  @State private var drawn = false
  let entry: Decimal
  let stop: Decimal?
  /// Whether the stop is the bot's own, outside the broker's stop hours; its line names the bot.
  let watched: Bool
  let marks: PositionMarks?
  /// Whether the marks are current; an old last close does not pulse.
  let current: Bool

  private var scale: RiskBandScale {
    RiskBandScale(entry: entry, stop: stop, high: marks?.high, low: marks?.low)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
      // No label (the board's chart speaks for itself); a note while the price line waits for bars.
      if marks?.closes.isEmpty ?? true {
        HStack {
          Spacer(minLength: 0)
          Text(L10n.Positions.waitingForBars)
            .font(Tokens.Typography.annotation)
            .foregroundStyle(Palette.textQuaternary)
            .fixedSize(horizontal: false, vertical: true)
        }
      }
      GeometryReader { geometry in
        let height = geometry.size.height
        let width = geometry.size.width
        ZStack(alignment: .topLeading) {
          if let marks, !marks.closes.isEmpty {
            price(marks, width: width, height: height)
          }
          line(L10n.Positions.entryLevel(Money.price(entry)), color: Palette.textQuaternary,
            textColor: Palette.textTertiary, y: scale.y(of: entry, height: height), width: width,
            below: !scale.entryIsUpper)
          if let stop {
            // The upper level's label stands on its line and the lower one's hangs under its own, so
            // the two labels never meet, however close the levels are.
            let label = watched ? L10n.Home.stopWatched(Money.price(stop)) : L10n.Positions.stopLevel(Money.price(stop))
            line(label, color: Palette.loss, textColor: Palette.lossText,
              y: scale.y(of: stop, height: height), width: width, below: scale.entryIsUpper)
          }
        }
      }
      .frame(height: Self.height)
      .dynamicTypeSize(...Self.largestLabelSize)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Text(L10n.Positions.levels(Money.price(entry),
        stop.map { Money.price($0) } ?? String(localized: L10n.Common.unknown))))
    }
    .padding(Tokens.Space.m)
    .tickrCard()
    .onAppear {
      withAnimation(Tokens.Motion.draw.delay(Tokens.Motion.stagger * Double(PositionDetail.Order.levels.rawValue))) {
        drawn = true
      }
    }
  }

  /// The closes since the fill across the width, drawn in, over a soft area down to the bottom.
  private func price(_ marks: PositionMarks, width: CGFloat, height: CGFloat) -> some View {
    let points = marks.closes.enumerated().map { index, close in
      CGPoint(x: marks.closes.count > 1 ? width * CGFloat(index) / CGFloat(marks.closes.count - 1) : width,
        y: scale.y(of: close, height: height))
    }
    let color = current ? Palette.accent : Palette.textQuaternary
    return ZStack(alignment: .topLeading) {
      if let first = points.first, let last = points.last {
        Path { path in
          path.move(to: CGPoint(x: first.x, y: height))
          for point in points { path.addLine(to: point) }
          path.addLine(to: CGPoint(x: last.x, y: height))
          path.closeSubpath()
        }
        .fill(color.opacity(Tokens.Opacity.wash))
        .opacity(drawn ? 1 : 0)
      }
      Path { path in path.addLines(points) }
        .trim(from: 0, to: drawn ? 1 : 0)
        .stroke(color, style: StrokeStyle(lineWidth: Self.priceLine, lineCap: .round, lineJoin: .round))
    }
    .frame(width: width, height: height)
  }

  /// A dashed level across the width with its label just above it, or just under it when `below`.
  private func line(
    _ text: LocalizedStringResource, color: Color, textColor: Color, y: CGFloat, width: CGFloat, below: Bool = false
  ) -> some View {
    Path { path in
      path.move(to: .zero)
      path.addLine(to: CGPoint(x: width, y: 0))
    }
    .stroke(color, style: StrokeStyle(lineWidth: Tokens.Stroke.thin, dash: Tokens.Stroke.dash))
    .frame(height: Tokens.Stroke.thin)
    .clipped()
    // Over the line, not stacked with it: a label takes no room, so the line stays at its price.
    .overlay(alignment: .leading) {
      Text(text)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(textColor)
        .fixedSize()
        .alignmentGuide(VerticalAlignment.center) { $0[below ? .top : .bottom] }
        .offset(x: Tokens.Space.xs, y: below ? Tokens.Space.xxs : -Tokens.Space.xxs)
    }
    .offset(y: y)
  }
}

/// The board's Protection card: the broker stop as the headline in its state's colour (`StopState`),
/// three figures (the planned loss, the distance to the stop, the worst and best excursion), and
/// "How it was protected ›" opening the steps the bot proved in a sheet, with when it last read the
/// broker.
private struct ProtectionCard: View {
  /// Digits after the point of the distance to the stop, in percent.
  static let percentDigits = 1

  @Environment(\.dynamicTypeSize) private var typeSize
  let position: Position
  let marks: PositionMarks?
  /// When the bot last read the broker, and whether that read is current (`ProtectionSteps`).
  let brokerReadAt: Date?
  let reconciled: Bool
  /// The close of this position under way or stuck; its steps stand in place of the stop's line.
  let closing: PositionCloseV1?
  /// The broker still has to confirm the stop, as after every entry (`awaitsItsStop`).
  let waiting: Bool
  /// Its stop's state and name for the steps of "How it was protected": pending and "closing" while
  /// the bot sells the position.
  let cover: (state: StopState, title: String)
  /// The broker holds none of the position: the question whether it was sold by hand stands in
  /// place of the stop's line and figures (`HandSaleQuestion`).
  let soldElsewhere: PositionMismatchV1?
  @Binding var kept: Bool
  /// The held answer "I sold it" is on its way or done (`HandSaleQuestion`).
  let answering: Bool

  /// "−0.6 / +1.2 R", or in dollars while R is undefined; a dash without bars (a live bid alone
  /// cannot say how far the price went).
  private var excursion: String {
    guard let adverse = marks?.adverse, let favorable = marks?.favorable else { return Format.missing }
    if let adverseR = marks?.adverseR, let favorableR = marks?.favorableR {
      return Money.signed(adverseR, fractionDigits: 1) + Format.slash + Risk.text(favorableR)
    }
    return Money.signedUSD(adverse) + Format.slash + Money.signedUSD(favorable)
  }

  var body: some View {
    let entry = position.entryPrice.value
    let stop = position.stop.price?.value
    let state = position.stop.state
    let price = stop.map { Money.price($0) } ?? Format.missing
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      CardLabel(L10n.Positions.protection)
      if let closing {
        // A close released the stop on purpose: its steps, never a red "missing".
        CloseProgress(closing, quantity: position.quantity.value)
          .transition(.opacity)
      } else if let soldElsewhere {
        HandSaleQuestion(soldElsewhere, kept: $kept, answering: answering)
          .transition(.opacity)
      } else {
        Label {
          Text(state == .verified ? L10n.Positions.stopAtBroker(price)
            : L10n.Positions.stopState(price, Board.stopStateTitle(state)))
            .fixedSize(horizontal: false, vertical: true)
        } icon: {
          Image(systemName: state.symbol).foregroundStyle(state.tone.text)
        }
        .font(Tokens.Typography.headline)
        .foregroundStyle(state == .verified ? Palette.textPrimary : state.tone.text)
      }
      // Three figures in a row; one under another at large text sizes, so labels and figures stay
      // whole. They measure the stop, so they go while the broker holds none of the position.
      if soldElsewhere == nil {
        RowStack(alignment: .top, spacing: Tokens.Space.s) {
          figure(L10n.Positions.maxLoss,
            Risk.plannedLoss(entry: entry, stop: stop, quantity: position.quantity.value).map(Money.usd) ?? Format.missing)
          figure(L10n.Positions.toStop, Risk.toStop(last: marks?.last, stop: stop).map {
            Percent.signed(fraction: $0, fractionDigits: Self.percentDigits)
          } ?? Format.missing)
          figure(L10n.Positions.excursion, excursion)
        }
      }
      // When the bot last read the broker; amber while that read is not current.
      FooterDetail(L10n.Positions.howProtected,
        summary: String(localized: L10n.Positions.checkedAt(brokerReadAt.map(Format.clock) ?? Format.missing)),
        summaryColor: reconciled && brokerReadAt != nil ? Palette.textQuaternary : Palette.warningText) {
        ProtectionSteps(position: position, stop: cover.state, stopTitle: cover.title, brokerReadAt: brokerReadAt,
          reconciled: reconciled)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.top, Tokens.Space.m)
    // The bottom inset the card's last link reaches across to its edge.
    .padding([.horizontal, .bottom], Tokens.Space.l)
    .tickrCard(tint: tint)
    .animation(Tokens.Motion.standard, value: closing)
    .animation(Tokens.Motion.standard, value: soldElsewhere)
  }

  /// The card's tint: amber while a close or a new stop is on its way or the broker holds none of the
  /// position, red once a close is stuck or the stop is not working.
  private var tint: Color? {
    if let closing { return closing.step == .refused || closing.step == .notFilled ? Palette.loss : Palette.warning }
    if soldElsewhere != nil || waiting { return Palette.warning }
    return position.stop.state.isProtected ? nil : Palette.loss
  }

  /// One of the three figures: its name over a bold mono value, as on the board. In a row the value
  /// stays on one line; stacked at large text sizes it wraps, since a long one ("−0.6 / +1.2 R") is
  /// wider than the screen there and pushed the whole tab off its left edge.
  private func figure(_ label: LocalizedStringResource, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: Tokens.Space.xxs) {
      Text(label)
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textTertiary)
      Text(verbatim: value)
        .font(Tokens.Typography.subheadlineMonoBold)
        .foregroundStyle(Palette.textPrimary)
        .contentTransition(.numericText())
        .fixedSize(horizontal: !typeSize.stacksRows, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }
}

/// What the bot proved about this position, step by step, drawn top to bottom.
struct ProtectionSteps: View {
  /// Side of a step's dot, in points.
  static let dotSide: CGFloat = 14
  /// Glow around a step's dot, in points.
  static let glowRadius: CGFloat = 5

  @State private var progress: CGFloat = 0
  /// Once the chain has assembled, a dot that changes pops at once instead of in its turn.
  @State private var assembled = false
  let position: Position
  /// Its stop's state and its name; pending and "closing" while the bot sells the position.
  let stop: StopState
  let stopTitle: String
  /// When the bot last read the broker's positions and orders, and whether that read is current:
  /// the status is current and GET /account says the read is within account_stale_seconds. A
  /// failing reconciliation stops the read while the status keeps updating, so the status alone
  /// proves nothing.
  let brokerReadAt: Date?
  let reconciled: Bool

  var body: some View {
    let steps = self.steps
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      ZStack(alignment: .topLeading) {
        GeometryReader { geometry in
          Capsule().fill(Palette.separator).frame(width: Tokens.Stroke.bold)
          Capsule().fill(Palette.profit).frame(width: Tokens.Stroke.bold, height: geometry.size.height * progress)
        }
        .frame(width: Tokens.Stroke.bold)
        .padding(.leading, (Self.dotSide - Tokens.Stroke.bold) / 2)
        .padding(.vertical, Self.dotSide / 2)
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
          ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
            HStack(spacing: Tokens.Space.m) {
              Circle()
                .fill(step.tone.fill)
                .frame(width: Self.dotSide, height: Self.dotSide)
                .shadow(color: step.tone.fill.opacity(Tokens.Opacity.medium),
                  radius: Self.glowRadius)
                // As on the board: the dots pop in one after another as the line comes down, and
                // a step pops again when the bot proves it (or loses it): one pop per real change.
                .popIn(delay: assembled ? 0 : Self.firstDelay + Double(index) * Tokens.Motion.popStagger)
                .id(step.tone)
              Text(step.label).font(Tokens.Typography.footnote)
              Spacer()
              if step.badge {
                // The stop's state as a tag, as on the design: green VERIFIED, amber while it is on
                // its way or the bot sells the position, red otherwise (`StopState.tone`).
                Badge(verbatim: step.detail, color: step.tone.text)
              } else {
                Text(verbatim: step.detail)
                  .font(Tokens.Typography.annotation)
                  .foregroundStyle(Palette.textQuaternary)
              }
            }
            // The dot's colour says it to the eye; VoiceOver hears it.
            .accessibilityElement(children: .combine)
            .accessibilityValue(Text(step.ok ? L10n.Access.proven : L10n.Access.notProven))
          }
        }
      }
    }
    .padding(.vertical, Tokens.Space.xs)
    .onAppear {
      withAnimation(Tokens.Motion.fill.delay(Self.firstDelay)) { progress = 1 }
    }
    .task {
      // Later changes pop at once; the first assembly keeps its rhythm.
      try? await Task.sleep(for: .seconds(Self.firstDelay + Double(steps.count) * Tokens.Motion.popStagger))
      assembled = true
    }
  }

  /// When the line starts down and the first dot pops: one beat after the disclosure opens.
  private static var firstDelay: Double { Tokens.Motion.stagger }

  /// The entry order went out exactly once and the broker took it: acknowledged, or filled.
  private var entryProven: Bool {
    let entry = position.entry
    return entry.sends == 1 && (entry.latestOutcome == .acknowledged || entry.filledAt != nil)
  }

  /// When the entry was sent; an alarm when it went out other than once; an unknown outcome the
  /// broker later confirmed says so; the bot's cause when it has no record.
  private var entryDetail: String {
    let entry = position.entry
    if entry.sentOtherThanOnce, let sends = entry.sends {
      return String(localized: L10n.Positions.entrySends(sends))
    }
    if entry.sendOutcome == .unknown, entry.latestOutcome == .acknowledged {
      return String(localized: L10n.Positions.entryConfirmedLater)
    }
    return entry.sentAt.map { Format.clock($0.date) }
      ?? ApiText.prose(position.entryCauseCodes, text: position.entryCause) ?? Format.missing
  }

  /// One step of the chain: its line, the detail on the right (a time, or the stop's state as a
  /// tag), and whether it is proven.
  private struct Step {
    let label: LocalizedStringResource
    let detail: String
    var badge = false
    let ok: Bool
    /// The colour of its dot and tag; nil for the plain one (green proven, red not).
    var stateTone: Tone?
    var tone: Tone { stateTone ?? (ok ? .profit : .loss) }
  }

  /// The colour of the last read's dot, as its time on the card: green while the read is current, amber
  /// once it is an old one (a silent bot), red when the broker was never read.
  static func brokerTone(readAt: Date?, current: Bool) -> Tone {
    guard readAt != nil else { return .loss }
    return current ? .profit : .warning
  }

  private var steps: [Step] {
    [
      Step(label: L10n.Positions.entrySent, detail: entryDetail, ok: entryProven),
      Step(label: L10n.Positions.filled(position.quantity.grouped, Money.price(position.entryPrice.value)),
        detail: Format.clock((position.entry.filledAt ?? position.openedAt).date), ok: true),
      // No time: the status does not say when the stop was sent, and its order id means nothing here.
      Step(label: L10n.Positions.stopSent(position.stop.price.map { Money.price($0.value) } ?? Format.missing),
        detail: "", ok: stop == .pending || stop == .verified),
      Step(label: L10n.Positions.stopWorking, detail: stopTitle, badge: true, ok: stop.isProtected,
        stateTone: stop.tone),
      Step(label: L10n.Positions.reconciled, detail: brokerReadAt.map(Format.clock) ?? Format.missing,
        ok: brokerReadAt != nil && reconciled,
        stateTone: Self.brokerTone(readAt: brokerReadAt, current: reconciled)),
    ]
  }
}

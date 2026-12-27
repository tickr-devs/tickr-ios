import SwiftUI
import TickrDesign
import TickrKit

// The macOS app's building blocks. Every size, colour and curve comes from the design system
// (docs/design-system.md); screens compose these and do not restyle them.

#if os(macOS)
extension Severity {
  /// SF Symbols of the menu-bar extra when the bot needs a look; calm shows the brand glyph.
  static let attentionSymbol = "pause.circle"
  static let alarmSymbol = "exclamationmark.triangle.fill"

  /// The menu-bar extra's image: the brand glyph while all is calm, else the severity's symbol.
  @MainActor var menuBarImage: Image {
    switch self {
    case .ok: return Image(nsImage: MenuBarMark.image)
    case .attention: return Image(systemName: Self.attentionSymbol)
    case .alarm: return Image(systemName: Self.alarmSymbol)
    }
  }
}

/// The brand glyph as a template image, so the menu bar tints it like the system's own items.
/// Drawn on demand, so it is sharp at every display's scale.
@MainActor
enum MenuBarMark {
  static let image: NSImage = {
    let side = BrandGlyph.menuBarSide
    let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { rect in
      guard let context = NSGraphicsContext.current?.cgContext else { return false }
      BrandGlyph.draw(in: context, rect: rect)
      return true
    }
    image.isTemplate = true
    return image
  }()
}
#endif

/// A money value whose digits roll when it changes, always in dollars ("+$12.40", "$292.00").
struct MoneyText: View {
  let value: Decimal
  var font: Font = Tokens.Typography.bodyMono
  var colored = true
  /// A result carries its sign ("+$12.40"); an amount such as the room left does not ("$292.00").
  var signed = true
  /// Greyed: a figure as of an older moment, not the current one.
  var muted = false
  /// A colour for an uncoloured figure (the risk room's room left in the accent), instead of the
  /// primary text colour.
  var tint: Color?

  var body: some View {
    Text(verbatim: text)
      .font(font)
      .foregroundStyle(muted ? Palette.textQuaternary : colored ? Palette.result(value) : tint ?? Palette.textPrimary)
      .contentTransition(.numericText(value: NSDecimalNumber(decimal: value).doubleValue))
      .animation(Tokens.Motion.quick, value: value)
  }

  private var text: String {
    signed ? Money.signedUSD(value) : Money.usd(value)
  }
}

/// "label ........ value" on one line. The label is a localization key; the value is data (a
/// number, a price) or an already localized word.
struct StatLine: View {
  let label: Text
  let value: String
  var color: Color = Palette.textPrimary
  var symbol: String?

  init(_ label: LocalizedStringResource, value: String, color: Color = Palette.textPrimary, symbol: String? = nil) {
    self.label = Text(label)
    self.value = value
    self.color = color
    self.symbol = symbol
  }

  init(label: Text, value: String, color: Color = Palette.textPrimary, symbol: String? = nil) {
    self.label = label
    self.value = value
    self.color = color
    self.symbol = symbol
  }

  var body: some View {
    ValueRow(label, systemImage: symbol) {
      Text(verbatim: value).foregroundStyle(color)
    }
  }
}

extension EnvironmentValues {
  /// Whether cards grow to the height they are offered (cards sharing a grid row), instead of
  /// hugging their content.
  @Entry var cardFills = false
  /// Whether a card's header leads with the glowing tone tick (the Overview board); the other
  /// screens' designs label their cards plainly.
  @Entry var cardTicks = true
  /// Whether a card keeps its content while nothing was ever read from the bot: true only for a
  /// card that shows nothing read from the bot (a clock, a field to type in, a note).
  @Entry var cardKeepsContentOffline = false
}

extension View {
  /// Cards in this view grow to the height they are offered, so a grid row's cards line up.
  func filling() -> some View {
    environment(\.cardFills, true)
  }

  /// Cards in this view label themselves plainly, without the tone tick.
  func plainCardLabels() -> some View {
    environment(\.cardTicks, false)
  }

  /// Cards in this view show nothing read from the bot, so they keep their content while the
  /// link is down and nothing was ever read (every other card shows its quiet outline).
  func keepsContentOffline() -> some View {
    environment(\.cardKeepsContentOffline, true)
  }
}

extension View {
  /// A cell of a screen's card grid: grows with the window but asks for only a column's least
  /// width, so a long line (a journal entry) cannot make the grid look too wide to fit.
  func gridColumn() -> some View {
    frame(minWidth: Tokens.Size.gridColumnMin, idealWidth: Tokens.Size.gridColumnMin, maxWidth: .infinity,
      maxHeight: .infinity, alignment: .top)
  }
}

/// A card: a section header (glowing tick in the card's tone, label, accessory), then the content.
struct Card<Trailing: View, Content: View>: View {
  @Environment(\.cardFills) private var fills
  @Environment(\.cardTicks) private var ticks
  @Environment(\.cardKeepsContentOffline) private var keepsContent
  @Environment(\.readFailureContext) private var readContext
  let title: Text
  var tint: Color?
  var tone: Tone
  /// The card's fill (`CardStyle.fill`).
  var fill: Color
  let trailing: Trailing
  let content: Content

  init(
    _ title: LocalizedStringResource, tint: Color? = nil, tone: Tone = .accent, fill: Color = Palette.surface,
    @ViewBuilder trailing: () -> Trailing, @ViewBuilder content: () -> Content
  ) {
    self.title = Text(title)
    self.tint = tint
    self.tone = tone
    self.fill = fill
    self.trailing = trailing()
    self.content = content()
  }

  /// Nothing was ever read and the link is down: the header stays, the content and the
  /// header's accessory give way to the quiet outline (mockup "no connection" v2).
  private var outlined: Bool { readContext?.noData == true && !keepsContent }

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.m) {
      if outlined {
        SectionHeader(title, tone: .neutral) { EmptyView() }
        OfflineOutline()
      } else if ticks {
        SectionHeader(title, tone: tone) { trailing }
      } else {
        CardHeaderLayout(reach: Tokens.Space.m) {
          title
            .textCase(.uppercase)
            .font(Tokens.Typography.label)
            .tracking(Tokens.Typography.labelTracking)
            .foregroundStyle(Palette.textQuaternary)
            .accessibilityAddTraits(.isHeader)
          trailing
        }
      }
      // A card sharing a row of a set height scrolls under its header when its content is taller.
      Group {
        if outlined {
          EmptyView()
        } else if fills {
          ScrollsWhenTall(inset: Tokens.Space.l) {
            VStack(alignment: .leading, spacing: Tokens.Space.m) { content }
          }
        } else {
          content
        }
      }
    }
    .padding(Tokens.Space.l)
    .frame(maxWidth: .infinity, maxHeight: fills ? .infinity : nil, alignment: .topLeading)
    .tickrCard(tint: tint, fill: fill)
  }
}

extension Card where Trailing == EmptyView {
  init(_ title: LocalizedStringResource, tint: Color? = nil, tone: Tone = .accent, @ViewBuilder content: () -> Content) {
    self.init(title, tint: tint, tone: tone, trailing: { EmptyView() }, content: content)
  }
}

/// Content at its own height when the space offered holds it, else in a scroll view of that
/// height: a card in a row of a fixed height (the Overview's middle row) scrolls inside instead
/// of growing the row. `inset`: the padding around it, which the scroll view reaches over at the
/// sides and the bottom, so a footer link in the content keeps the card's edges instead of being
/// cut at the text.
struct ScrollsWhenTall<Content: View>: View {
  let inset: CGFloat
  let content: Content

  init(inset: CGFloat = 0, @ViewBuilder content: () -> Content) {
    self.inset = inset
    self.content = content()
  }

  var body: some View {
    ViewThatFits(in: .vertical) {
      content
      ScrollView(.vertical) { content.padding([.horizontal, .bottom], inset) }
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdgeHints()
        .padding([.horizontal, .bottom], -inset)
    }
  }
}

/// A row, chip or tile that opens another screen: a plain button that outlines under the pointer,
/// so whatever looks clickable on a board is. `hint` says where it leads, for VoiceOver.
struct LinkTile<Label: View>: View {
  let hint: Text
  var radius: CGFloat = Tokens.Radius.medium
  let action: () -> Void
  let label: Label
  @State private var hovered = false

  init(
    _ hint: LocalizedStringResource, radius: CGFloat = Tokens.Radius.medium, action: @escaping () -> Void,
    @ViewBuilder label: () -> Label
  ) {
    self.hint = Text(hint)
    self.radius = radius
    self.action = action
    self.label = label()
  }

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: radius)
    Button(action: action) {
      label.contentShape(shape)
    }
    .buttonStyle(.plain)
    .overlay {
      shape.strokeBorder(Palette.info, lineWidth: Tokens.Stroke.thin)
        .opacity(hovered ? 1 : 0)
        .allowsHitTesting(false)
    }
    .onHover { hovered = $0 }
    .animation(Tokens.Motion.quick, value: hovered)
    .accessibilityHint(hint)
  }
}

/// A row or chip that opens the Chart on its symbol (the shown day stays).
struct ChartLink<Label: View>: View {
  @Environment(AppModel.self) private var model
  @AppStorage(ChartView.Keys.symbol) private var chartSymbol = ""
  let symbol: String
  let label: Label

  init(_ symbol: String, @ViewBuilder label: () -> Label) {
    self.symbol = symbol
    self.label = label()
  }

  var body: some View {
    LinkTile(L10n.Common.openOnChart(symbol)) {
      chartSymbol = symbol
      model.section = .chart
    } label: {
      label
    }
  }
}

/// A short caption under a card's content (where a value comes from, why a control is off).
struct Footnote: View {
  let text: Text
  var color: Color = Palette.textQuaternary

  init(_ text: LocalizedStringResource, color: Color = Palette.textQuaternary) {
    self.text = Text(text)
    self.color = color
  }

  /// A message that is already localized (an error from the API client).
  init(verbatim text: String, color: Color = Palette.textQuaternary) {
    self.text = Text(verbatim: text)
    self.color = color
  }

  var body: some View {
    Label {
      text.foregroundStyle(color)
    } icon: {
      Image(systemName: InfoCaption.infoSymbol).foregroundStyle(color.opacity(Tokens.Opacity.overlay))
    }
    .labelStyle(ControlLabelStyle())
    .font(Tokens.Typography.caption)
  }
}

/// Dates, times and numbers as the app shows them. Times are market time (New York); words come
/// from the String Catalog.
enum Format {
  /// Market time zone: every time the app shows is New York time.
  static let newYork = TimeZone(identifier: "America/New_York") ?? .current
  /// Placeholder for a value the app does not have.
  static let missing = ApiText.missing
  /// Joins the items of a list ("Gainers, Most active") and the lines of a tooltip.
  static let listSeparator = ", "
  static let lineSeparator = "\n"
  /// Joins the parts of a one-line summary ("1 min +0.06 · 5 min +0.14").
  static let itemSeparator = " · "

  /// "14:42:08" in New York time (market time), 24-hour whatever the Mac's clock setting.
  /// The shared clock (TickrKit `ClockText`).
  static func marketTime(_ date: Date?) -> String {
    date.map(ClockText.seconds) ?? missing
  }

  /// "14:42" in New York time, 24-hour: the shared clock (TickrKit `ClockText`).
  static func marketMinute(_ date: Date) -> String { ClockText.minutes(date) }

  /// Date styles of a chart over several sessions or months, in New York time and the person's
  /// language.
  private static func chartStyle(_ style: Date.FormatStyle) -> Date.FormatStyle {
    var style = style.locale(.app)
    style.timeZone = newYork
    return style
  }

  /// "Fri 13": the session a five-day axis label starts.
  static func chartSessionDay(_ date: Date) -> String {
    date.formatted(chartStyle(Date.FormatStyle().weekday(.abbreviated).day()))
  }

  /// "Fri 13 14:30": a candle of a five-day chart.
  static func chartSessionMinute(_ date: Date) -> String {
    "\(chartSessionDay(date)) \(marketMinute(date))"
  }

  /// "Fri Nov 13": a daily candle.
  static func chartDay(_ date: Date) -> String {
    date.formatted(chartStyle(Date.FormatStyle().weekday(.abbreviated).month(.abbreviated).day()))
  }

  /// "Nov 9": a weekly candle (its Monday), or the week a one-month axis label starts.
  static func chartMonthDay(_ date: Date) -> String {
    date.formatted(chartStyle(Date.FormatStyle().month(.abbreviated).day()))
  }

  /// "Nov 2026": a monthly candle.
  static func chartMonthYear(_ date: Date) -> String {
    date.formatted(chartStyle(Date.FormatStyle().month(.abbreviated).year()))
  }

  /// "Nov" on a long axis; "2026" where a year begins.
  static func chartMonth(_ date: Date) -> String {
    let january = WireDate.newYork.component(.month, from: date) == 1
    return date.formatted(chartStyle(january ? Date.FormatStyle().year() : Date.FormatStyle().month(.abbreviated)))
  }

  /// "3 s ago", "2 min ago", "2 d ago".
  static func age(since date: Date?, now: Date) -> String {
    guard let date else { return String(localized: L10n.Format.never) }
    return String(localized: L10n.Format.ago(Elapsed.text(since: date, now: now)))
  }

  /// A price at its tick (`Money.price`: four decimals below a dollar), or the missing mark.
  static func price(_ value: Decimal?) -> String {
    guard let value else { return missing }
    return Money.price(value)
  }

  /// "5 s": a duration from the bot's settings.
  static func seconds(_ value: Decimal) -> String {
    String(localized: L10n.Format.seconds(secondsNumber(value)))
  }

  /// "5" for 5.00, "0.5" for 0.50: a setting in seconds without trailing zeros (`DurationText`,
  /// shared with the live flow's stage details).
  static func secondsNumber(_ value: Decimal) -> String {
    DurationText.number(value)
  }

  /// "4 s": an age or duration in whole seconds, rounded.
  static func wholeSeconds(_ value: Decimal) -> String {
    Money.plain(value, fractionDigits: 0)
  }

  /// "Price action · v3.2": a strategy's readable name (TickrKit `StrategyName`) and its version.
  static func strategy(_ strategy: StrategyId) -> String {
    String(localized: L10n.Common.strategyVersion(StrategyName.title(strategy.name),
      StrategyName.version(strategy.name, strategy.version)))
  }

  /// "Momentum v3 · code 6c4eec8b": the running bot's strategy and code version (short commit);
  /// the strategy alone when the run did not record a code version.
  static func strategy(_ status: StatusV1) -> String {
    guard let code = status.codeVersion else { return strategy(status.strategy) }
    return String(localized: L10n.Common.strategyCode(StrategyName.title(status.strategy.name),
      StrategyName.version(status.strategy.name, status.strategy.version),
      CodeVersion.short(code)))
  }

  /// A share count, exact, with thousands grouped ("1,250"), as the phone shows it.
  static func quantity(_ value: Decimal) -> String { ShareCount.text(value) }
}

extension StreamHealth {
  /// The quote stream's state in the person's language.
  var title: String {
    switch self {
    case .fresh: return String(localized: L10n.Stream.fresh)
    case .quiet: return String(localized: L10n.Stream.quiet)
    case .lost: return String(localized: L10n.Stream.lost)
    case .off: return String(localized: L10n.Stream.off)
    }
  }
}

extension BotState {
  /// The bot's state in the person's language.
  var title: String {
    switch self {
    case .starting: return String(localized: L10n.BotState.starting)
    case .running: return String(localized: L10n.BotState.running)
    case .stopping: return String(localized: L10n.BotState.stopping)
    case .stopped: return String(localized: L10n.BotState.stopped)
    case .other: return String(localized: BotState.otherTitle)
    }
  }
}

/// Plane geometry the drawings share.
enum Geometry {
  /// One full turn, in radians.
  static let fullTurn = Double.pi * 2
}

extension AppModel {
  /// Id of the ticker's placeholder item when nothing happened yet.
  static let quietTickerID = "quiet"

  /// The event ticker's entries: the live day's events, newest first, or the recorded day's
  /// closed trades. Shared by Overview's live flow and the strip on top of the other screens.
  var tickerItems: [TickerItem] {
    guard let status, isLive else {
      return shownTrades.map {
        TickerItem(id: $0.tradeId, tag: Board.exitReasonTitle($0.exitReason).uppercased(),
          text: "\($0.symbol) \(Money.signedUSD($0.resultUsd.value))",
          tone: Board.exitTone($0.exitReason, result: $0.resultUsd.value).tickerTone)
      }
    }
    let events = Board.events(status)
    // While the bot rests by its schedule the last session's events are not news (a stale
    // "shutting down" from the previous session would read as current): the quiet item.
    if events.isEmpty || botRun?.calm == true {
      return [TickerItem(id: Self.quietTickerID, tag: String(localized: L10n.Flow.quietTag),
        text: String(localized: L10n.Flow.nothingYet), tone: .muted)]
    }
    return events.map { TickerItem(id: $0.id, tag: $0.tag, text: $0.text, tone: $0.tone.tickerTone) }
  }

  /// Whether the strip has something to carry: not on a recorded day known to have no closed
  /// trade. While that day still loads the strip keeps its place, so the screen never jumps.
  var hasEventStrip: Bool { isLive || dayDocument?.trades.isEmpty != true }

  /// Whether a click on the strip's items can open anything: not on the quiet item alone.
  static func tickerOpens(_ items: [TickerItem]) -> Bool {
    items.contains { $0.id != quietTickerID }
  }

  /// A click on the event strip: the Overview opens with the event's journal line marked (a
  /// recorded day's trade: the line of its close). The quiet item opens nothing.
  func showInJournal(_ id: String) {
    let event: Board.Event?
    if let status, isLive {
      event = Board.events(status).first { $0.id == id }
    } else {
      event = shownTrades.first { $0.tradeId == id }.map {
        Board.Event(id: $0.tradeId, time: $0.closedAt.date, tag: Board.exitReasonTitle($0.exitReason),
          text: $0.symbol, tone: Board.exitTone($0.exitReason, result: $0.resultUsd.value))
      }
    }
    guard let event else { return }
    section = .overview
    symbolsTab = nil
    journalFocus = event
    journalReveal = true
  }

  /// "22 blocked by 5 rules": the Lab opens on the same day at the count of those refusals.
  func showRefusals() {
    section = .lab
    refusalsReveal = true
  }
}

/// The design's event strip under the title bar: the ticker across the screen's whole width on a
/// sunken bar with a hairline below. Every section but Overview, whose live flow carries it.
struct EventStrip: View {
  @Environment(AppModel.self) private var model
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Height of the strip, in points: the ticker and its padding (the hairline lies over it).
  static let height: CGFloat = Tokens.Size.ticker + Tokens.Space.xs * 2

  var body: some View {
    // Scrolls only while the bot is at work (OrnamentGate); still on a recorded day, stopped or stale.
    // A click on an event opens the Overview's journal at it; the quiet item opens nothing, so
    // it offers no action and no link pointer.
    let items = model.tickerItems
    let opens = AppModel.tickerOpens(items)
    Ticker(items, moving: model.ornamentsMove(reduceMotion: reduceMotion),
      open: opens ? { model.showInJournal($0) } : nil)
      .linkPointer(opens)
      .frame(height: Tokens.Size.ticker)
      .padding(.horizontal, Tokens.Space.l)
      .padding(.vertical, Tokens.Space.xs)
      .background(Palette.surfaceSunken)
      .overlay(alignment: .bottom) {
        Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.thin)
      }
  }
}

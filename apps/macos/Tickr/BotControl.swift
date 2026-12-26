import SwiftUI
import TickrDesign
import TickrKit

/// An operator action as the app offers it. Each maps to one local-API command.
enum BotAction: Identifiable, Equatable {
  case pauseEntries, resumeEntries, flatten(symbol: String), closeAll, stopBot
  /// Cancel one working entry order (mockup v160): the row it was pressed on.
  case cancelEntry(EntryRow)
  /// The broker holds none of the position: it was sold by hand, and the bot closes its trade
  /// from the broker's fills (`HandSaleQuestion`).
  case soldByHand(symbol: String)

  /// Ids of the actions (SwiftUI identity only); a flatten action's id ends with its symbol.
  static let pauseID = "pause"
  static let resumeID = "resume"
  static let flattenPrefix = "flatten-"
  static let closeAllID = "close-all"
  static let stopID = "stop"
  static let cancelEntryPrefix = "cancel-entry-"
  static let soldByHandPrefix = "sold-by-hand-"

  var id: String {
    switch self {
    case .pauseEntries: return Self.pauseID
    case .resumeEntries: return Self.resumeID
    case .flatten(let symbol): return Self.flattenPrefix + symbol
    case .closeAll: return Self.closeAllID
    case .stopBot: return Self.stopID
    case .cancelEntry(let row): return Self.cancelEntryPrefix + row.symbol
    case .soldByHand(let symbol): return Self.soldByHandPrefix + symbol
    }
  }

  /// The API command the action sends. Close all is the API's emergency command: the bot's
  /// working entry orders cancelled, every own position closed (docs/api.md). Entries go on.
  var command: OperatorCommand {
    switch self {
    case .pauseEntries: return .entryStop(on: true)
    case .resumeEntries: return .entryStop(on: false)
    case .flatten(let symbol): return .flattenSymbol(symbol)
    case .closeAll: return .emergency
    case .stopBot: return .stopBot
    case .cancelEntry(let row): return .cancelEntry(row.symbol)
    case .soldByHand(let symbol): return .soldByHand(symbol)
    }
  }

  /// The action's name, as its button shows it (in the view's language).
  var label: LocalizedStringResource {
    switch self {
    case .pauseEntries: return L10n.Bot.pauseEntries
    case .resumeEntries: return L10n.Bot.resumeEntries
    case .flatten(let symbol): return L10n.Bot.flatten(symbol)
    case .closeAll: return L10n.Bot.flattenAll
    case .stopBot: return L10n.Bot.stopBot
    case .cancelEntry: return EntryText.cancel
    case .soldByHand: return HandSaleText.yes
    }
  }

  var title: String { String(localized: label) }

  /// Whether `command` is this action's send: Stop bot's also with a mode.
  func sends(_ command: OperatorCommand) -> Bool {
    command == self.command || (self == .stopBot && command.kind == .stopBot)
  }

  /// What the button says while the command is on its way: Close all is closing the positions
  /// (its cancel comes first and is quick), the rest as the command says it.
  var inFlightTitle: LocalizedStringResource {
    switch self {
    case .closeAll: return OperatorCommand.flatten.inFlightTitle
    default: return command.inFlightTitle
    }
  }

  /// SF Symbols of the actions (Pause draws `Symbols.pause`).
  static let resumeSymbol = "play.fill"
  static let flattenSymbol = "rectangle.portrait.and.arrow.right"
  static let stopSymbol = "stop.circle"

  var symbol: String {
    switch self {
    case .pauseEntries: return Symbols.pause
    case .resumeEntries: return Self.resumeSymbol
    case .flatten, .closeAll: return Self.flattenSymbol
    case .stopBot: return Self.stopSymbol
    case .cancelEntry: return EntryLook.cancelSymbol
    case .soldByHand: return HandSaleQuestion.answerSymbol
    }
  }

  /// The action's look among the commands: pausing and resuming are secondary, their glyph in the
  /// action's tone (amber pause, teal resume); so is the answer "I sold it" (amber), as it sells
  /// nothing: the bot only records the owner's own sale at the broker. The rest close or stop and
  /// are destructive.
  var tier: CommandButtonStyle.Tier {
    switch self {
    case .resumeEntries: return .secondary(.accent)
    case .pauseEntries, .soldByHand: return .secondary(.warning)
    case .flatten, .closeAll, .stopBot, .cancelEntry: return .destructive
    }
  }

  var isDestructive: Bool {
    switch self {
    case .flatten, .closeAll, .stopBot, .cancelEntry, .soldByHand: return true
    case .pauseEntries, .resumeEntries: return false
    }
  }

  /// Pausing and resuming are reversible and act at once; the rest ask first, unless pressed
  /// on their action card (`AppModel.press(_:in:held:)`).
  var needsConfirmation: Bool { isDestructive }

  /// How the action's card is pressed (button library): protective actions on a tap, the rest
  /// held for as long as they risk.
  var press: ActionCard.Press {
    switch self {
    case .pauseEntries, .cancelEntry: return .tap
    case .resumeEntries: return .hold(seconds: Tokens.Hold.startSeconds)
    case .stopBot: return .hold(seconds: Tokens.Hold.stopSeconds)
    case .flatten, .soldByHand: return .hold(seconds: Tokens.Hold.closeSeconds)
    case .closeAll: return .hold(seconds: Tokens.Hold.closeAllSeconds)
    }
  }

  /// The card's tone: amber pauses, teal resumes, red cannot be undone. The answer "I sold it" is
  /// amber: it cannot be undone either, but it sells nothing, it records a sale already made.
  var tone: Tone {
    switch self {
    case .pauseEntries, .soldByHand: return .warning
    case .resumeEntries: return .accent
    case .flatten, .closeAll, .stopBot, .cancelEntry: return .loss
    }
  }

  var question: String {
    switch self {
    case .pauseEntries: return String(localized: L10n.Bot.pauseQuestion)
    case .resumeEntries: return String(localized: L10n.Bot.resumeQuestion)
    case .flatten(let symbol): return String(localized: L10n.Bot.flattenQuestion(symbol))
    case .closeAll: return String(localized: L10n.Bot.flattenAllQuestion)
    case .stopBot: return String(localized: L10n.Bot.stopQuestion)
    case .cancelEntry(let row): return String(localized: EntryText.question(row.symbol))
    case .soldByHand: return String(localized: HandSaleText.question)
    }
  }

  /// What the command does, in its question and its hint. `stop`: the stop of the position it closes
  /// (`AppModel.explanation(of:)`); a close names the stop only where it cancels one.
  func explanation(stop: StopState? = nil) -> String {
    switch self {
    case .pauseEntries:
      return String(localized: L10n.Bot.pauseExplanation)
    case .resumeEntries:
      return String(localized: L10n.Bot.resumeExplanation)
    case .flatten:
      let words = stop?.isAtBroker == true ? L10n.Bot.flattenExplanation : L10n.Bot.flattenExplanationNoStop
      return String(localized: words) + " " + String(localized: L10n.Common.tradesAndDaysHint)
    case .closeAll:
      return String(localized: L10n.Bot.closeAllExplanation)
    case .stopBot:
      return String(localized: L10n.Bot.stopExplanation)
    case .cancelEntry(let row):
      return String(localized: EntryText.explanation(Shares.text(row.quantity), Money.price(row.limitPrice)))
    case .soldByHand:
      return String(localized: HandSaleText.yesLine)
    }
  }

  /// The question's answer that sends nothing: Keep for a working entry (mockup v160), Cancel
  /// for the rest.
  var keepLabel: LocalizedStringResource {
    if case .cancelEntry = self { return EntryText.keep }
    return L10n.Common.cancel
  }
}

extension AppModel {
  /// What `action` does now: a close's words follow its position's stop.
  func explanation(of action: BotAction) -> String {
    guard case .flatten(let symbol) = action else { return action.explanation() }
    return action.explanation(stop: positions.first { $0.position.symbol == symbol }?.position.stop.state)
  }
}

/// Where a bot command was pressed: the main window or the menu-bar panel. Each presents only
/// its own questions, so one press never asks twice.
enum CommandPlace: Sendable, Hashable {
  case window, settings, menuBar
}

/// A bot command waiting for the operator's yes (`AppModel.confirming`). A press while its own
/// question stands leaves that one open; once it is closed, the next press is a new question.
struct PendingConfirmation: Identifiable, Equatable {
  let id = UUID()
  let action: BotAction
  let place: CommandPlace
  /// Stop bot with positions open asks to choose (Close and stop, Leave open); every other
  /// question is a plain yes.
  var stop: StopQuestion = .confirm
}

/// The Safety card's two commands side by side, as the design draws them: Pause entries (Resume
/// entries while paused) and Stop bot, or Start the bot once it is stopped. Closing positions lives on the Positions card (each
/// position's Close and Close all in its header). A press that asks first opens its question in
/// the model (`AppModel.press`); the window around them shows it (`botCommandQuestions(in:)`). No
/// title is ever cut: the two go one under the other when their titles do not fit side by side,
/// and a title wraps as a last resort.
struct BotControls: View {
  @Environment(AppModel.self) private var model
  /// Whose window asks Stop's question with positions open.
  var place = CommandPlace.window

  /// Columns of the row, as in the design.
  static let columns = 2

  var body: some View {
    VStack(alignment: .leading, spacing: Tokens.Space.s) {
      if Self.sharesLine(model.botCards, entries: model.shownPauseAction, model.status) {
        SharedLineCards(CommandCardText.stopLine) { cards }
      } else {
        cards
      }
      LeftNotes(besides: shown)
    }
  }

  /// Whether one line stands for both cards: with no position open Pause and Stop leave the stops at
  /// the broker alike. Read from the status, as Stop's own line is, so a recorded day says the same.
  static func sharesLine(_ cards: CommandDesk.Cards, entries: BotAction, _ status: StatusV1?) -> Bool {
    cards == .entriesAndStop && entries == .pauseEntries && status?.botState == .running
      && status?.positions.isEmpty == true
  }

  private var stopped: Bool { model.isLive && model.status?.botState == .stopped }

  /// The presses of the cards shown: with none to choose from, Start or the dimmed two stay.
  private var shown: [CommandPress] {
    guard model.botCards == .none else { return model.shownPresses }
    if stopped { return [.start] }
    let pause = CommandPress.command(model.shownPauseAction.command)
    return model.status?.botState == .running ? [pause, model.stopCard.press] : [pause]
  }

  private var cards: some View {
    CommandColumns(columns: Self.columns) {
      // A stopped bot has nothing to pause: Start stands there. A recorded day keeps the two
      // cards, off.
      switch model.botCards {
      case .start: start
      case .stop: BotCommandCard(action: .stopBot, place: place)
      // Stopped, and the link is down: Start waits for it, off.
      case .none where stopped: start
      case .entriesAndStop, .none:
        BotCommandCard(action: model.shownPauseAction, place: place)
        if model.status?.botState == .running { BotCommandCard(action: .stopBot, place: place) }
      }
    }
  }

  /// Start the bot; on Overview not while the panel of the open positions beside it has it.
  @ViewBuilder private var start: some View {
    if place != .window || !model.startStandsOnPanel { OverviewStartButton() }
  }

  /// A confirmation's message: what the command does, and that it goes to the bot. On the demo
  /// day the header's DEMO badge already says where it goes: the explanation alone.
  static func confirmation(_ explanation: String, demo: Bool) -> String {
    demo ? explanation : String(localized: L10n.Bot.confirmToBot(explanation))
  }
}

/// Cancel entry (mockup v160) in the Positions card's header: a tap sends cancel-own-orders
/// for the entry's symbol at once (button library: cancelling lowers the risk and leaves every
/// stop alone). Off while its cancel is on its way.
struct CancelEntryButton: View {
  let row: EntryRow

  var body: some View {
    BotCommandButton(action: .cancelEntry(row), place: .window, size: .small, held: true)
      .disabled(row.phase != .working)
  }
}

/// One bot command as the button library's action card. Its hold, or its tap for the protective ones, is the confirmation
/// (`AppModel.press(_:in:held:)`); Stop the bot with positions open then asks what happens to
/// them. The card follows the command until the bot answers (`CommandDesk`).
struct BotCommandCard: View {
  @Environment(AppModel.self) private var model
  let action: BotAction
  let place: CommandPlace
  /// Accessibility id in place of the action's, for a second control of the same command.
  var identifier: String?
  /// Where a position's close card stands (`CommandDesk.close`); nil for every other command.
  var close: CommandDesk.CloseCard?
  /// The short title of a small card in a header; nil for a full one.
  var compact: LocalizedStringResource?

  var body: some View {
    let words = words
    let stop = action == .stopBot ? model.stopCard : nil
    let sent = stop?.press ?? .command(action.command)
    let phase = stop?.phase ?? close?.phase ?? model.phase(action)
    FollowedCard(sent) {
      ActionCard(Text(words.title), done: Text(words.done), consequence: line, symbol: action.symbol,
        tone: action.tone, press: action.press, phase: phase,
        doneLine: doneLine.map { Text($0) }, busy: Text(sent.busyTitle),
        busyLine: Text(stop?.line ?? close?.line ?? model.desk.line(sent)), compact: compact.map { Text($0) }) {
        model.press(action, in: place, held: true)
      }
      .commandOff(phase == .ready && (!model.commandsEnabled || rests), model.linkRest ?? (rests ? rest : nil))
      .accessibilityIdentifier(identifier ?? action.id)
    }
  }

  /// The line under the done title, where the ready card's would no longer be true.
  private var doneLine: LocalizedStringResource? {
    switch action {
    case .stopBot: CommandCardText.stopDoneLine
    case .flatten: CommandCardText.closeDoneLine
    default: nil
    }
  }

  /// A bot told to stop takes no pause or resume, and a close under way or stuck no second one.
  private var rests: Bool {
    switch action {
    case .pauseEntries, .resumeEntries: model.stopCard.phase != .ready
    case .flatten: close?.rests ?? false
    case .closeAll: model.closeAllRests
    default: false
    }
  }

  /// Why it rests (`rests`).
  private var rest: CommandRest? {
    switch action {
    case .pauseEntries, .resumeEntries: model.stopCard.phase == .loading ? .stopping : nil
    case .closeAll: model.closeAllRest
    default: .closing
    }
  }

  /// The card's title, its title once done, and its consequence line.
  private var words: (title: LocalizedStringResource, done: LocalizedStringResource, line: LocalizedStringResource) {
    switch action {
    case .pauseEntries:
      return (CommandCardText.pauseTitle, CommandCardText.pauseDone, CommandCardText.pauseLine)
    case .resumeEntries:
      return (CommandCardText.resumeTitle, CommandCardText.resumeDone, CommandCardText.resumeLine)
    case .stopBot:
      return (CommandCardText.stopTitle, CommandCardText.stopDone,
        CommandCardText.stopLine(open: model.status?.positions.count ?? 0))
    case .flatten(let symbol):
      let position = model.positions.first { $0.position.symbol == symbol }?.position
      return (CommandCardText.closeTitle(symbol), CommandCardText.closeDone(symbol),
        CommandCardText.closeLine(position?.quantity.grouped ?? Format.missing, stop: position?.stop.state))
    case .closeAll:
      let rows = model.positions
      return (CommandCardText.closeAllTitle(rows.count), CommandCardText.closeAllDone,
        CommandCardText.closeAllLine(Money.usd(Self.worth(rows))))
    case .cancelEntry(let row):
      return (CommandCardText.cancelTitle(row.symbol), CommandCardText.cancelDone, CommandCardText.cancelLine)
    case .soldByHand:
      return (HandSaleText.yes, HandSaleText.yesDone, HandSaleText.yesLine)
    }
  }

  /// The consequence line as shown: Resume says why the bot stopped buying and what is asked after the hold.
  private var line: Text {
    guard action == .resumeEntries else { return Text(words.line) }
    let line = model.status?.resumeLine ?? String(localized: CommandCardText.resumeLine)
    return Text(model.cardLine(line, for: action.command))
  }

  /// About what the positions are worth: quantity times the current price, else the entry price.
  static func worth(_ rows: [PositionRow]) -> Decimal {
    rows.reduce(0) { $0 + $1.quantity * ($1.price ?? $1.entry) }
  }
}

/// One bot command in its tier. A close command is off without an open position, and says so. Every press goes through
/// `AppModel.press`, so each asks first exactly as the others do.
struct BotCommandButton: View {
  @Environment(AppModel.self) private var model
  let action: BotAction
  let place: CommandPlace
  let size: CommandButtonStyle.Size
  /// A shorter title in place of the action's own (the position panel's "Close ABCD").
  var title: LocalizedStringResource?
  /// Accessibility id in place of the action's, for a second button of the same command.
  var identifier: String?
  /// The press is the confirmation (Cancel entry's tap): nothing is asked first.
  var held = false

  var body: some View {
    Button(role: action.isDestructive ? .destructive : nil) {
      model.press(action, in: place, held: held)
    } label: {
      Label { Text(title ?? action.label) } icon: { Image(systemName: action.symbol) }
    }
    .buttonStyle(.command(action.tier, size: size))
    .disabled(!model.commandsEnabled || !applicable)
    .inFlight(inFlightTitle.map { Text($0) })
    // An off close command says why; the rest say what they do.
    .hint(verbatim: applicable ? model.explanation(of: action) : String(localized: L10n.Bot.noPositions))
    .accessibilityIdentifier(identifier ?? action.id)
  }

  /// What the button says while its command is on its way: Stop bot says its mode's words.
  private var inFlightTitle: LocalizedStringResource? {
    guard let command = model.inFlight, action.sends(command) else { return nil }
    return action == .stopBot ? command.inFlightTitle : action.inFlightTitle
  }

  private var applicable: Bool {
    switch action {
    case .flatten, .closeAll: return !model.positions.isEmpty
    default: return true
    }
  }
}

/// Shows the bot command questions asked in `place` (`AppModel.confirming`) as standard alerts, and
/// what happens to the open positions as a sheet of action cards (`StopChoiceSheet`).
/// Put on a view that lives as long as its window, never on the buttons: SwiftUI rebuilds the
/// buttons' cards as the layout changes, and a question attached to them closed with them.
private struct BotCommandQuestions: ViewModifier {
  @Environment(AppModel.self) private var model
  let place: CommandPlace

  func body(content: Content) -> some View {
    let question = model.confirming.flatMap { $0.place == place && $0.stop == .confirm ? $0 : nil }
    let choice = model.confirming.flatMap { $0.place == place && $0.stop != .confirm ? $0 : nil }
    content
      // The alert closes its binding around its buttons' actions, in an order SwiftUI does not
      // promise; the question is closed by its buttons instead (Escape is the cancel button), so
      // the yes is always read against the question still open.
      .alert(Text(verbatim: question?.action.question ?? ""), isPresented: Binding(get: { question != nil },
        set: { _ in }), presenting: question) { asked in
        Button(role: asked.action.isDestructive ? .destructive : nil) {
          model.accept(asked)
        } label: { Text(asked.action.label) }
        Button(role: .cancel) { model.withdraw(asked) } label: { Text(asked.action.keepLabel) }
      } message: { asked in
        // Where the command goes, named in every confirmation: a demo switch left on must never
        // swallow a real command unnoticed.
        Text(BotControls.confirmation(model.explanation(of: asked.action), demo: model.demoDay))
      }
      // Closed by its answers and Cancel; a sheet swiped away (iPad) is a Cancel too.
      .sheet(item: Binding(get: { choice }, set: { if $0 == nil, let choice { model.withdraw(choice) } })) { asked in
        StopChoiceSheet(question: asked)
      }
      // A question lives only while its window or panel does: closed, or opened anew, it holds no
      // question from before (a question never reappears without a new press).
      .onAppear { model.withdrawQuestion(in: place) }
      .onDisappear { model.withdrawQuestion(in: place) }
  }
}

extension View {
  /// Shows the bot command questions asked in `place` (`BotCommandQuestions`).
  func botCommandQuestions(in place: CommandPlace) -> some View {
    modifier(BotCommandQuestions(place: place))
  }
}

extension AppModel {
  /// Pause entries, or Resume entries while they are paused or the bot stopped buying after
  /// refused stops: the one pause command of the Safety card and the menu bar.
  var pauseAction: BotAction { Self.pauseAction(status) }

  static func pauseAction(_ status: StatusV1?) -> BotAction {
    status?.entriesHold == nil ? .pauseEntries : .resumeEntries
  }

  /// The pause card's command (Safety card, Settings' Bot card): Pause while entries run, Resume
  /// while they are paused; the one just pressed stays until its card showed done.
  var shownPauseAction: BotAction {
    if phase(.pauseEntries) != .ready { return .pauseEntries }
    if phase(.resumeEntries) != .ready { return .resumeEntries }
    return pauseAction
  }

  /// Why no command can be sent now; nil while one can, or for the moment another is being sent.
  var linkRest: CommandRest? {
    isLive ? CommandRest.link(response, failed: linkLost, offBySchedule: restsBySchedule) : .pastDay
  }

  /// The presses of `botCards`.
  var shownPresses: [CommandPress] { botCards.presses(entries: shownPauseAction.command, stop: stopCard.press) }

  /// The bot's working entries on the live day, with where each one's cancel stands, and those
  /// just cancelled (`EntryCancelWatch`).
  var entryRows: [EntryRow] { isLive ? entryWatch.rows(status, inFlight: inFlight) : [] }

  /// The slots in use of `limit`, a working entry holding one as the engine counts it, with how
  /// many are pending: "2 of 3 · 1 pending".
  func slotsText(_ limit: Int) -> String {
    guard dayKnown else { return Format.missing }
    guard isLive, let status else { return String(localized: L10n.Common.countOf(positions.count, limit)) }
    return Slots.withPending(String(localized: L10n.Common.countOf(Slots.used(status), limit)), status)
  }
}

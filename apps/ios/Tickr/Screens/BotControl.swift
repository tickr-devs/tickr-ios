import SwiftUI
import TickrDesign
import TickrKit

/// The bot actions behind the power button, in a sheet with a clear Cancel, as the button
/// library's action cards: Pause entries (a tap), or Resume entries (held 1 s), and Stop the bot
/// (held 1.5 s), or Start the bot (held 1 s) once it is stopped. Each follows its command until
/// the bot answers (`CommandDesk`). Stop with positions open asks next whether to keep them with their stops or
/// close them all. The hold is the confirmation; only what lets the bot trade real money again
/// (resuming entries while live) asks for Face ID after it (`needsOwner`).
struct BotControl: ViewModifier {
  @Environment(AppModel.self) private var model
  @Binding var isPresented: Bool
  /// Stop the bot held with positions open: the sheet asks Close and stop or Leave open.
  @State private var choosing = false

  func body(content: Content) -> some View {
    content
      // A sheet, not a confirmation dialog: on iOS 26 a dialog turns into a popover without its
      // Cancel button, pointing away from the power button.
      .sheet(isPresented: $isPresented, onDismiss: {
        choosing = false
      }, content: {
        // As tall as the state, the actions and Cancel: nothing waits below the fold, and only at
        // accessibility text sizes, taller than the screen, does it scroll.
        sheet
          .sheetFitsContent()
          .presentationCornerRadius(Self.sheetRadius)
      })
      // A command from the sheet the bot carried out: its card showed done, then the sheet goes,
      // unless another one is already on its way.
      .onChange(of: model.desk.done) { old, new in
        guard isPresented, new == nil, !onItsWay, case .command(let command)? = old,
          Self.sheetCommands.contains(command) else { return }
        isPresented = false
      }
  }

  /// The bot's state, one line on what the actions do to broker stops, the actions and Cancel.
  private var sheet: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Tokens.Space.m) {
        if let rows = model.stopSteps {
          StopStepsPane(rows: rows) { isPresented = false }
        } else if choosing, case .choose(let symbols) = StopQuestion.asked(positions: model.status?.positions ?? []) {
          StopChoicePane(symbols: symbols) { command in
            run(command)
          } cancel: {
            isPresented = false
          }
        } else {
          controls
        }
      }
      .padding(Tokens.Space.l)
    }
    .scrollEdgeHints()
    .background(Palette.background)
  }

  /// The bot's state, one line on broker stops where no card says it, Pause (or Resume) and Stop
  /// the bot, then Cancel.
  @ViewBuilder private var controls: some View {
    let heading = BotSheetHeading.of(model.status, run: model.botRun, fresh: model.isFresh)
    HStack(spacing: Tokens.Space.s) {
      StateGlyph(heading.symbol, tone: heading.tone, label: heading.title, live: heading.live,
        event: model.status?.botState, style: .round)
      Text(heading.title)
        .font(Tokens.Typography.headline)
        .foregroundStyle(Palette.textPrimary)
    }
    if model.botCards.keepsStops {
      Label { Text(L10n.Control.stopsStay) } icon: { Image(systemName: StopState.levelSymbol) }
        .font(Tokens.Typography.footnote)
        .foregroundStyle(Palette.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
    }
    if let refusal = model.stopRefusal {
      // A refused close-and-stop: its cause, and the controls are back.
      Text(verbatim: refusal)
        .font(Tokens.Typography.footnote)
        .foregroundStyle(Palette.lossText)
        .fixedSize(horizontal: false, vertical: true)
    }
    // As on the board: pausing (or resuming) entries, then stopping the bot, or starting it.
    // Closing positions lives on the Positions tab (Close, Close all).
    VStack(spacing: Tokens.Space.s) {
      switch model.botCards {
      case .start: StartBotCard()
      case .stop: StopBotCard(press: pressStop)
      case .entriesAndStop:
        if model.entriesCommand == .entryStop(on: true), model.status?.positions.isEmpty == true {
          // With none open both leave the stops at the broker: one line says it for both.
          SharedLineCards(CommandCardText.stopLine) {
            VStack(spacing: Tokens.Space.s) {
              EntriesCard()
              StopBotCard(press: pressStop)
            }
          }
        } else {
          if model.status != nil { EntriesCard() }
          StopBotCard(press: pressStop)
        }
      case .none: EmptyView()
      }
      LeftNotes(besides: model.shownPresses)
    }
    Button(role: .cancel) { isPresented = false } label: {
      // A command on its way goes on whatever the sheet does: "Cancel" would promise otherwise.
      Text(onItsWay ? L10n.Control.done : L10n.Common.cancel)
        .frame(maxWidth: .infinity)
    }
    .buttonStyle(.action(.secondary, size: .large))
    .accessibilityIdentifier(AccessibilityID.botControlCancel)
  }

  /// A command sent from this app has no final answer yet.
  private var onItsWay: Bool { model.sending || model.desk.busy }

  /// Corner radius of the sheet, in points (the design's bottom sheet).
  static let sheetRadius: CGFloat = 28

  /// Symbols of the actions and of the bot's state (Pause draws `Symbols.pause`); `flattenSymbol`
  /// is the Positions tab's Close position and Close all. `BotSheetHeading`, which is no view, reads
  /// those that are `nonisolated`.
  nonisolated static let resumeSymbol = "play.fill"
  static let flattenSymbol = "rectangle.portrait.and.arrow.right"
  static let stopSymbol = "stop.circle"
  nonisolated static let unknownSymbol = "questionmark"
  nonisolated static let stoppedSymbol = "stop.fill"

  /// The commands this sheet sends that it closes after, once done; a close-and-stop keeps it
  /// open for its steps (`StopStepsPane`).
  static let sheetCommands: [OperatorCommand] = [
    .entryStop(on: true), .entryStop(on: false), .stopBot, .stopBotMode(.leaveOpen),
  ]

  /// Stop the bot was held: with positions open the sheet asks what happens to them first.
  private func pressStop() {
    if model.status?.positions.isEmpty ?? true { run(.stopBot) } else { choosing = true }
  }

  private func run(_ command: OperatorCommand) {
    Task { await Self.send(command, model: model) }
  }

  /// Sends a held or tapped command once, asking for Face ID first only when `needsOwner` says
  /// so. The model checks freshness before and after Face ID.
  static func send(_ command: OperatorCommand, model: AppModel) async {
    let reason = String(localized: L10n.Control.reason(Board.commandTitle(for: command)))
    if needsOwner(command, live: model.tradesLive) {
      await model.send(command, confirmOwner: { await Biometrics.confirm(reason) })
    } else {
      await model.send(command)
    }
  }

  /// Whether `command` needs the owner's Face ID or passcode after its hold: only resuming
  /// entries while the bot trades real money (`live`), which lets it open live trades again.
  /// Stopping, closing (also closing a trade sold by hand) and cancelling lower the risk, and
  /// their hold already confirms them.
  static func needsOwner(_ command: OperatorCommand, live: Bool) -> Bool {
    switch command {
    case .entryStop(let on): return !on && live
    case .cancelOwnOrders, .cancelEntry, .flatten, .flattenSymbol, .stopBot, .stopBotMode, .emergency, .soldByHand,
      .chooseAccount:
      return false
    }
  }

  /// Whether Start the bot needs Face ID after its hold: while the bot trades real money.
  static func needsOwnerToStart(live: Bool) -> Bool { live }

  /// Whether `command` (nil: Start) would go out without the owner's Face ID it now needs: the
  /// status read right before the send says the bot trades live (`live`), and the press was
  /// decided by an older status that did not, so nothing asked (`asked` false).
  static func unasked(_ command: OperatorCommand?, asked: Bool, live: Bool) -> Bool {
    guard !asked else { return false }
    guard let command else { return needsOwnerToStart(live: live) }
    return needsOwner(command, live: live)
  }
}

/// The bot's state at the top of its sheet. It agrees with the bot's row behind the sheet
/// (`BotStateSaid`): a bot nobody hears from now is not called running on its last word.
struct BotSheetHeading: Equatable {
  let title: LocalizedStringResource
  let symbol: String
  let tone: Tone
  /// The bot runs and is heard: the glyph is alive.
  var live = false

  static func of(_ status: StatusV1?, run: BotRun?, fresh: Bool) -> BotSheetHeading {
    guard let status else {
      return BotSheetHeading(title: L10n.Control.unknown, symbol: BotControl.unknownSymbol, tone: .neutral)
    }
    if let unheard = BotStateSaid.unheard(status, run: run, fresh: fresh) {
      // A start's own words name the bot, as the heading already does: its state word stands there.
      let starting = if case .starting = run { true } else { false }
      let said = starting ? String(localized: BotState.starting.title) : unheard.title
      return BotSheetHeading(title: L10n.Control.state(said), symbol: BotControl.unknownSymbol, tone: unheard.tone)
    }
    let state = String(localized: status.botState.title)
    let live = status.botState == .running
    switch status.entriesHold {
    case .paused:
      return BotSheetHeading(title: L10n.Control.statePaused(state), symbol: Symbols.pause, tone: .warning, live: live)
    case .stopsRefused:
      return BotSheetHeading(title: L10n.Control.stateBlocked(state), symbol: EntriesGlyph.entriesBlockedSymbol,
        tone: .warning, live: live)
    case nil:
      return BotSheetHeading(title: L10n.Control.state(state),
        symbol: live ? BotControl.resumeSymbol : BotControl.stoppedSymbol, tone: live ? .accent : .neutral,
        live: live)
    }
  }
}

extension CommandDesk.Cards {
  /// Whether broker stops stay in place whatever these cards do. Stop the bot says itself what
  /// becomes of the positions, and with some open it also offers to sell them.
  var keepsStops: Bool { self == .start || self == .none }
}

extension AppModel {
  /// The entries card's command: Pause while entries run, Resume while they are paused or the bot
  /// stopped buying after refused stops; the one just pressed stays until its card showed done.
  var entriesCommand: OperatorCommand {
    for on in [true, false] where phase(.entryStop(on: on)) != .ready { return .entryStop(on: on) }
    return Self.entriesCommand(status)
  }

  /// Why no command can be sent now; nil while one can, or for the moment another is being sent.
  var linkRest: CommandRest? {
    CommandRest.link(response, failed: linkLost, offBySchedule: restsBySchedule)
  }

  /// The same for the commands a stopping bot no longer takes.
  var commandRest: CommandRest? { linkRest ?? (stopCard.phase == .loading ? .stopping : nil) }

  static func entriesCommand(_ status: StatusV1?) -> OperatorCommand { .entryStop(on: status?.entriesHold == nil) }

  /// The presses of `botCards`.
  var shownPresses: [CommandPress] { botCards.presses(entries: entriesCommand, stop: stopCard.press) }
}

extension View {
  func botControl(isPresented: Binding<Bool>) -> some View {
    modifier(BotControl(isPresented: isPresented))
  }
}

/// Pause new entries (a tap) while entries run, or Resume entries (held 1 s) while they are paused,
/// as the button library's action card: the one entries card of bot control and of Settings' Bot
/// card (board PCalSettings). Resuming while the bot trades real money asks for Face ID after the
/// hold (`BotControl.needsOwner`). The card just pressed stays until the bot answered and it showed
/// done.
struct EntriesCard: View {
  @Environment(AppModel.self) private var model

  var body: some View {
    let command = model.entriesCommand
    let pausing = command == .entryStop(on: true)
    let phase = model.phase(command)
    let asks = BotControl.needsOwner(command, live: model.tradesLive)
    let resume = model.status?.resumeLine ?? String(localized: CommandCardText.resumeLine)
    let line = pausing ? String(localized: CommandCardText.pauseLine) : resume
    FollowedCard(.command(command)) {
      ActionCard(Text(pausing ? CommandCardText.pauseTitle : CommandCardText.resumeTitle),
        done: Text(pausing ? CommandCardText.pauseDone : CommandCardText.resumeDone),
        consequence: asks ? Text(CommandCardText.thenBiometry(line, Biometrics.name)) : Text(line),
        symbol: pausing ? Symbols.pause : BotControl.resumeSymbol, tone: pausing ? .warning : .accent,
        press: pausing ? .tap : .hold(seconds: Tokens.Hold.startSeconds), phase: phase,
        busy: Text(command.inFlightTitle), busyLine: Text(model.desk.line(.command(command)))) {
        Task { await BotControl.send(command, model: model) }
      }
      // A bot told to stop takes no other command.
      .commandOff(phase == .ready && (!model.canCommand || model.stopCard.phase != .ready), model.commandRest)
      .accessibilityIdentifier(AccessibilityID.entriesCard)
    }
    // Pause turns into Resume (and back) at once: a crossfade laid the two cards over each other
    // while the row changed height.
    .id(pausing)
    .transition(.identity)
  }
}

/// Stop the bot as the library's action card, held 1.5 s, then the stop's progress until the bot
/// stopped: in bot control, and in Settings while a stop is on its way.
struct StopBotCard: View {
  @Environment(AppModel.self) private var model
  /// What the hold does (bot control asks about open positions first).
  let press: () -> Void

  var body: some View {
    let card = model.stopCard
    FollowedCard(card.press) {
      ActionCard(Text(CommandCardText.stopTitle), done: Text(CommandCardText.stopDone),
        consequence: Text(CommandCardText.stopLine(open: model.status?.positions.count ?? 0)),
        symbol: BotControl.stopSymbol, tone: .loss,
        press: .hold(seconds: Tokens.Hold.stopSeconds), phase: card.phase, doneLine: Text(CommandCardText.stopDoneLine),
        busy: Text(card.press.busyTitle), busyLine: Text(card.line), action: press)
        .commandOff(card.phase == .ready && !model.canCommand, model.linkRest)
        .accessibilityIdentifier(AccessibilityID.botControlStop)
    }
  }
}

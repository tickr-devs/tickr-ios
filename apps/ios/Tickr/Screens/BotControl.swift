import SwiftUI
import TickrDesign
import TickrKit

/// The bot actions behind the power button, in a sheet with a clear Cancel, as the button
/// library's action cards: Pause entries (a tap), or Resume entries (held 1 s), and Stop the bot
/// (held 1.5 s). Stop with positions open asks next whether to keep them with their stops or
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
      // A command from the sheet the bot accepted: its card showed done, then the sheet goes.
      .onChange(of: model.doneCommand) { old, new in
        guard isPresented, new == nil, let old, Self.sheetCommands.contains(old) else { return }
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

  /// The bot's state, one line on broker stops, Pause (or Resume) and Stop the bot, then Cancel.
  @ViewBuilder private var controls: some View {
    HStack(spacing: Tokens.Space.s) {
      StateGlyph(stateSymbol, tone: stateTone, label: title, live: model.status?.botState == .running,
        event: model.status?.botState, style: .round)
      Text(title)
        .font(Tokens.Typography.headline)
        .foregroundStyle(Palette.textPrimary)
    }
    Label { Text(L10n.Control.stopsStay) } icon: { Image(systemName: StopState.levelSymbol) }
      .font(Tokens.Typography.footnote)
      .foregroundStyle(Palette.textTertiary)
      .fixedSize(horizontal: false, vertical: true)
    if let refusal = model.stopRefusal {
      // A refused close-and-stop: its cause, and the controls are back.
      Text(verbatim: refusal)
        .font(Tokens.Typography.footnote)
        .foregroundStyle(Palette.lossText)
        .fixedSize(horizontal: false, vertical: true)
    }
    if let status = model.status {
      // As on the board: pausing (or resuming) entries, then stopping the bot. Closing
      // positions lives on the Positions tab (Close, Close all). A card that was pressed stays
      // until it showed done, even once the status has turned.
      VStack(spacing: Tokens.Space.s) {
        EntriesCard(status: status)
        if status.botState == .running || model.phase(.stopBot) != .ready {
          card(.stopBot, title: CommandCardText.stopTitle, done: CommandCardText.stopDone,
            line: CommandCardText.stopLine, symbol: Self.stopSymbol, tone: .loss,
            press: .hold(seconds: Tokens.Hold.stopSeconds))
            .accessibilityIdentifier(AccessibilityID.botControlStop)
        }
      }
    }
    Button(role: .cancel) { isPresented = false } label: {
      Text(L10n.Common.cancel)
        .frame(maxWidth: .infinity)
    }
    .buttonStyle(.action(.secondary, size: .large))
    .accessibilityIdentifier(AccessibilityID.botControlCancel)
  }

  /// One command's action card across the sheet. Stop the bot with positions open asks what
  /// happens to them before anything is sent.
  private func card(
    _ command: OperatorCommand, title: LocalizedStringResource, done: LocalizedStringResource,
    line: LocalizedStringResource, symbol: String, tone: Tone, press: ActionCard.Press
  ) -> some View {
    let phase = model.phase(command)
    let asks = Self.needsOwner(command, live: model.tradesLive)
    return ActionCard(Text(title), done: Text(done),
      consequence: Text(asks ? CommandCardText.thenBiometry(String(localized: line), Biometrics.name) : line),
      symbol: symbol, tone: tone, press: press, phase: phase) {
      if command == .stopBot, !(model.status?.positions.isEmpty ?? true) {
        choosing = true
      } else {
        run(command)
      }
    }
    .disabled(phase == .ready && !model.canCommand)
  }

  /// Corner radius of the sheet, in points (the design's bottom sheet).
  static let sheetRadius: CGFloat = 28

  /// Symbols of the actions and of the bot's state (Pause draws `Symbols.pause`); `flattenSymbol`
  /// is the Positions tab's Close position and Close all.
  static let resumeSymbol = "play.fill"
  static let flattenSymbol = "rectangle.portrait.and.arrow.right"
  static let stopSymbol = "stop.circle"
  static let unknownSymbol = "questionmark"
  static let stoppedSymbol = "stop.fill"

  private var stateSymbol: String {
    guard let status = model.status else { return Self.unknownSymbol }
    if status.entryStop { return Symbols.pause }
    return status.botState == .running ? Self.resumeSymbol : Self.stoppedSymbol
  }

  private var stateTone: Tone {
    guard let status = model.status else { return .neutral }
    if status.entryStop { return .warning }
    return status.botState == .running ? .accent : .neutral
  }

  private var title: LocalizedStringResource {
    guard let status = model.status else { return L10n.Control.unknown }
    let state = String(localized: status.botState.title)
    return status.entryStop ? L10n.Control.statePaused(state) : L10n.Control.state(state)
  }

  /// The commands this sheet sends that it closes after, once done; a close-and-stop keeps it
  /// open for its steps (`StopStepsPane`).
  static let sheetCommands: [OperatorCommand] = [
    .entryStop(on: true), .entryStop(on: false), .stopBot, .stopBotMode(.leaveOpen),
  ]

  private func run(_ command: OperatorCommand) {
    Task { await Self.send(command, model: model) }
  }

  /// Sends a held or tapped command once, asking for Face ID first only when `needsOwner` says
  /// so. The model checks freshness before and after Face ID.
  static func send(_ command: OperatorCommand, model: AppModel) async {
    let reason = String(localized: L10n.Control.reason(Board.commandTitle(command.kind)))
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

extension View {
  func botControl(isPresented: Binding<Bool>) -> some View {
    modifier(BotControl(isPresented: isPresented))
  }
}

/// Pause new entries (a tap) while entries run, or Resume entries (held 1 s) while they are paused,
/// as the button library's action card: the one entries card of bot control and of Settings' Bot
/// card (board PCalSettings). Resuming while the bot trades real money asks for Face ID after the
/// hold (`BotControl.needsOwner`). The card just pressed stays until it showed done.
struct EntriesCard: View {
  @Environment(AppModel.self) private var model
  let status: StatusV1

  var body: some View {
    let command = OperatorCommand.entryStop(on: pausing)
    let phase = model.phase(command)
    let asks = BotControl.needsOwner(command, live: model.tradesLive)
    let line = pausing ? CommandCardText.pauseLine : CommandCardText.resumeLine
    ActionCard(Text(pausing ? CommandCardText.pauseTitle : CommandCardText.resumeTitle),
      done: Text(pausing ? CommandCardText.pauseDone : CommandCardText.resumeDone),
      consequence: Text(asks ? CommandCardText.thenBiometry(String(localized: line), Biometrics.name) : line),
      symbol: pausing ? Symbols.pause : BotControl.resumeSymbol, tone: pausing ? .warning : .accent,
      press: pausing ? .tap : .hold(seconds: Tokens.Hold.startSeconds), phase: phase) {
      Task { await BotControl.send(command, model: model) }
    }
    .disabled(phase == .ready && !model.canCommand)
    .accessibilityIdentifier(AccessibilityID.entriesCard)
    // Pause turns into Resume (and back) at once: a crossfade laid the two cards over each other
    // while the row changed height.
    .id(pausing)
    .transition(.identity)
  }

  /// Pause shows while entries run, Resume while they are paused; the one just pressed stays.
  private var pausing: Bool {
    if model.phase(.entryStop(on: true)) != .ready { return true }
    if model.phase(.entryStop(on: false)) != .ready { return false }
    return !status.entryStop
  }
}

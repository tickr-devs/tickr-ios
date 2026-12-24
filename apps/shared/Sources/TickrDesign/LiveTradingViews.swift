import LocalAuthentication
import SwiftUI
import TickrKit

// Turning live trading on and off as both apps' Settings draw it: a part of the trading mode card
// (`TradingModePanel`) and the two questions it opens. The state is the bot's (`LiveCard`); what the
// owner confirms is the bot's text for the limits shown (`LiveSwitch`).

/// What the trading mode card needs of live trading, from the app's model.
public struct LiveControl {
  public let card: LiveCard
  let live: LiveSwitch
  /// The running bot's daily loss limit in dollars; nil before its settings are read.
  let limit: Decimal?
  /// The trades still open.
  let open: Int
  /// Face ID or Touch ID, then the confirmation; whether the bot took it.
  let confirm: @MainActor () async -> Bool
  let turnOff: @MainActor () async -> Bool
  /// Signs this device out, so the person signs in again and Apple confirms its new key.
  let signInAgain: @MainActor () async -> Void
  /// What this device is called in the card's words.
  let device: ConnectionDevice

  public init(
    _ card: LiveCard, live: LiveSwitch, limit: Decimal?, open: Int, device: ConnectionDevice,
    confirm: @escaping @MainActor () async -> Bool, turnOff: @escaping @MainActor () async -> Bool,
    signInAgain: @escaping @MainActor () async -> Void
  ) {
    self.card = card
    self.live = live
    self.limit = limit
    self.open = open
    self.confirm = confirm
    self.turnOff = turnOff
    self.signInAgain = signInAgain
    self.device = device
  }

  /// "Margin ···3307".
  var account: String { card.account ?? ApiText.missing }

  /// Whether the card shows the state itself in place of the checks.
  var showsState: Bool { card.state != .locked && card.state != .ready }

  /// What stands on the button after a press that was not carried out.
  @MainActor var note: String? {
    switch live.failure {
    case nil: nil
    case .changed: String(localized: LiveText.limitsChanged)
    case .signInAgain: String(localized: LiveText.signInAgain)
    case .text(let text): text
    }
  }
}

extension LiveLimitChange {
  /// The changed limit as money ("$4,000"); nil when none is named.
  var amount: String? { dollars.map(Money.limit) }
}

extension LiveText {
  /// What Face ID or Touch ID says it is asked for: turning live trading on, or the changed limit.
  public static func reason(_ offer: LiveIntentV1?) -> String {
    guard let offer, offer.confirms != .liveOn else { return String(localized: turnOn) }
    let change = LiveLimitChange(offer)
    return String(localized: confirm(change, amount: change.amount))
  }
}

/// The trading mode's badge: "Turning on" until the bot has moved to live trading, "Turning off"
/// while the last live trades end, else the environment.
public struct TradingModeBadge: View {
  let raw: String
  let card: LiveCard?

  /// `raw`: the bot's environment, as its status names it.
  public init(_ raw: String, card: LiveCard?) {
    self.raw = raw
    self.card = card
  }

  public var body: some View {
    switch card?.state {
    case .starting: Badge(LiveText.turningOn, tone: .warning)
    case .turningOff: Badge(LiveText.turningOff, tone: .warning)
    default: EnvironmentBadge(ApiText.environment(raw), raw: raw, accessibilityLabel: ApiText.environmentLabel(raw))
    }
  }
}

/// The card's content once live trading was turned on: that real money trades, on which account and
/// under which limit, what turning on or off still waits for, or a changed limit with the button that
/// confirms it; and the row that turns it off.
struct LiveStateRows: View {
  /// Accessibility id of the row that turns live trading off, for the UI tests.
  static let turnOffID = "settings-live-turn-off"
  /// Symbol of that row.
  static let powerSymbol = "power"
  /// Symbol of a state that waits for open trades.
  static let waitingSymbol = "clock.fill"
  /// Symbol of buying that waits for the owner's confirmation.
  static let lockSymbol = "lock.fill"
  /// Accessibility id of the button that confirms a changed limit, for the UI tests.
  static let confirmID = "settings-live-confirm-limits"

  let control: LiveControl
  let ask: (LiveQuestion) -> Void

  var body: some View {
    switch control.card.state {
    case .on:
      TitledNotice(LiveText.onTitle,
        line: LiveText.onLine(control.account, limit: control.limit.map(Money.limit) ?? ApiText.missing),
        systemImage: Symbols.failure, tone: .loss)
      if control.card.limitsToConfirm, let offer = control.live.offer, offer.confirms == .nextLimits {
        let start = offer.nextFrom?.date
        let now = control.live.now
        TitledNotice(LiveText.nextTitle(start, now: now),
          line: LiveText.nextLine(change, amount: change.amount, day: LiveText.nextDay(start, now: now)),
          systemImage: Self.waitingSymbol, tone: .warning)
        confirmLimits
      } else if control.card.limitsToConfirm, control.live.failure == .signInAgain {
        confirmLimits
      }
    case .starting:
      TitledNotice(LiveText.turningOnTitle(control.open), line: LiveText.turningOnLine(control.open),
        systemImage: Self.waitingSymbol, tone: .warning)
    case .limitsChanged:
      TitledNotice(LiveText.limitsTitle, line: LiveText.limitsLine(change, amount: change.amount),
        systemImage: Self.lockSymbol, tone: .warning)
      confirmLimits
    case .turningOff:
      TitledNotice(LiveText.turningOffTitle(control.open), line: LiveText.turningOffLine,
        systemImage: Self.waitingSymbol, tone: .warning)
    case .other, .locked, .ready:
      EmptyView()
    }
    if control.card.state == .starting {
      Button { Task { await control.turnOff() } } label: {
        SystemRow(LiveText.stay, symbol: Self.powerSymbol, health: .unknown, tone: .neutral,
          note: Text(verbatim: control.note ?? String(localized: LiveText.stayLine))) { EmptyView() }
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .disabled(control.live.busy)
      .accessibilityIdentifier(Self.turnOffID)
    } else if control.card.canTurnOff {
      Button { ask(.off) } label: {
        SystemRow(LiveText.turnOff, symbol: Self.powerSymbol, health: .unknown, tone: .neutral,
          note: Text(LiveText.offLine)) {
          Image(systemName: Symbols.next).foregroundStyle(Palette.textQuaternary)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityIdentifier(Self.turnOffID)
    }
  }

  private var change: LiveLimitChange { LiveLimitChange(control.live.offer) }

  /// Why the last press confirmed nothing; a missing sign-in has its own sheet.
  private var confirmNote: String? {
    switch control.live.failure {
    case .signInAgain: nil
    case .changed: String(localized: LiveText.confirmAgain)
    case nil, .text: control.note
    }
  }

  /// One press, then Face ID or Touch ID; on a device Apple has not confirmed it says what to do first.
  private var confirmLimits: some View {
    let title = Text(LiveText.confirm(change, amount: change.amount))
    let check = LiveQuestionSheet.checkName
    return ActionCard(title, done: title, consequence: Text(LiveText.confirms(check)),
      symbol: LiveQuestionSheet.checkSymbol, tone: .accent, phase: control.live.busy ? .loading : .ready,
      busyLine: Text(ButtonText.confirming)) {
      guard control.live.failure != .signInAgain else { return ask(.device) }
      Task {
        if await !control.confirm(), control.live.failure == .signInAgain { ask(.device) }
      }
    }
    .environment(\.commandNote, confirmNote)
    // Nothing is confirmed before it was read.
    .disabled(control.live.offer == nil && control.live.failure != .signInAgain)
    .accessibilityIdentifier(Self.confirmID)
  }
}

/// What the trading mode card asks in a sheet.
enum LiveQuestion: String, Identifiable {
  case on, off
  /// This device needs a new sign-in before it can confirm anything.
  case device
  var id: String { rawValue }
}

/// "Turn on live trading?" with the account and the most a day can lose, or "Turn off live
/// trading?" with what happens to the open trades; each with its hold. Closes once the bot took it.
/// On a device Apple has not confirmed, turning on says so and offers the sign-in instead.
struct LiveQuestionSheet: View {
  /// Accessibility id of either hold, for the UI tests.
  static let holdID = "settings-live-hold"
  /// Accessibility id of "Sign in again", for the UI tests.
  static let signInID = "settings-live-sign-in"
  /// Symbol of "Sign in again".
  static let signInSymbol = "person.badge.key.fill"

  let question: LiveQuestion
  let control: LiveControl
  let close: @MainActor @Sendable () -> Void
  /// Why the last hold on "Turn off live trading" did not count.
  @State private var missed: MissedPress?

  var body: some View {
    Group {
      switch question {
      case .on where control.live.failure == .signInAgain: confirmDevice
      case .on: turnOn
      case .off: turnOff
      case .device: confirmDevice
      }
    }
    .environment(\.commandNote, control.note)
    // The answer of a sent request belongs on this sheet.
    .interactiveDismissDisabled(control.live.busy)
  }

  private var turnOn: some View {
    let limit = control.live.offer.map { Money.limit($0.limits.maxDailyLossUsd.value) }
    return sized(CardSheet(title: LiveText.onQuestion, subtitle: LiveText.onAccount(control.account), close: close) {
      TitledNotice(LiveText.lossTitle(limit ?? ApiText.missing), line: LiveText.lossLine, systemImage: Symbols.failure,
        tone: .loss)
        .padding(.bottom, Tokens.Space.s)
      ActionCard(Text(LiveText.turnOn), done: Text(LiveText.turnOn), consequence: Text(Self.checkLine),
        symbol: Self.checkSymbol, tone: .loss, press: .hold(seconds: Tokens.Hold.liveOnSeconds), phase: phase,
        busy: Text(LiveText.busyOn), busyLine: Text(ButtonText.confirming)) {
        send(control.confirm)
      }
      // Nothing is confirmed before its limit was read.
      .disabled(control.live.offer?.confirms != .liveOn)
      .accessibilityIdentifier(Self.holdID)
    })
  }

  private var turnOff: some View {
    sized(CardSheet(title: LiveText.offQuestion, subtitle: LiveText.offExplained(control.open), close: close) {
      VStack(spacing: Tokens.Buttons.lineGap) {
        ActionCard(Text(LiveText.turnOff), done: Text(LiveText.turnOff), consequence: Text(LiveText.offLine),
          symbol: LiveStateRows.powerSymbol, tone: .warning, press: .hold(seconds: Tokens.Hold.liveOffSeconds),
          phase: phase, busy: Text(LiveText.busyOff)) {
          send(control.turnOff)
        }
        .environment(\.commandLineShared, true)
        .environment(\.sharedMiss, $missed)
        .accessibilityIdentifier(Self.holdID)
        // The sheet's own line says what it does; this one only why a hold did not count.
        CommandLine(text: Text(verbatim: ""), misses: [.movedHold], missed: $missed)
      }
    })
  }

  /// "Confirm this iPhone first" with the sign-in; on a Mac that Apple cannot confirm, where to do it.
  @ViewBuilder private var confirmDevice: some View {
    if control.live.signInHelps {
      sized(CardSheet(title: LiveText.deviceTitle(control.device), subtitle: LiveText.deviceLine(control.device),
        close: close) {
        ActionCard(Text(LiveText.signIn), done: Text(LiveText.signIn), consequence: Text(LiveText.signInLine),
          symbol: Self.signInSymbol, tone: .accent) {
          close()
          Task { await control.signInAgain() }
        }
        .environment(\.commandNote, nil)
        .accessibilityIdentifier(Self.signInID)
      })
    } else {
      sized(CardSheet(title: LiveText.elsewhereTitle, subtitle: LiveText.elsewhereLine, close: close) { EmptyView() })
    }
  }

  private var phase: ActionCard.Phase { control.live.busy ? .loading : .ready }

  private func send(_ work: @escaping @MainActor () async -> Bool) {
    Task { if await work() { close() } }
  }

  /// On the Mac a sheet as large as its rows: a popover would close under the Touch ID question.
  private func sized<Rows: View>(_ sheet: CardSheet<Rows>) -> some View {
    #if os(macOS)
    sheet.inPopover().presentationSurface()
    #else
    sheet
    #endif
  }

  /// The kind of check this device's chip makes, enrolled or not.
  private static var biometry: LABiometryType {
    let context = LAContext()
    _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    return context.biometryType
  }

  /// Symbols of the two checks.
  static let faceSymbol = "faceid"
  static let touchSymbol = "touchid"

  static var checkSymbol: String { biometry == .faceID ? faceSymbol : touchSymbol }

  /// "Face ID" or "Touch ID".
  static var checkName: String {
    String(localized: biometry == .faceID ? CommandCardText.faceID : CommandCardText.touchID)
  }

  /// "Face ID confirms. The passcode can't."
  private static var checkLine: LocalizedStringResource {
    let check = checkName
    #if os(macOS)
    return LiveText.passwordCannot(check)
    #else
    return LiveText.passcodeCannot(check)
    #endif
  }
}

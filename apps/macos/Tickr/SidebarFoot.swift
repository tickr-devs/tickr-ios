import SwiftUI
import TickrDesign
import TickrKit

/// The foot of the sidebar as one card: the bot's state with how long it has been up, and under a
/// hairline the account (opens its page) beside the gear (opens Settings).
struct SidebarFoot: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openAppSettings) private var openAppSettings
  @State private var signIn = Container.shared.signInState()

  /// Least heights of the state's line and of the account's row, and the avatar's side, in points.
  static let stateHeight: CGFloat = 36
  static let rowHeight: CGFloat = 44
  static let avatar: CGFloat = 28

  var body: some View {
    VStack(spacing: 0) {
      state
      if let openAppSettings {
        Rectangle().fill(Palette.separator).frame(height: Tokens.Stroke.thin)
        HStack(spacing: 0) {
          Button { openAppSettings(.account) } label: {
            HStack(spacing: Tokens.Space.s) {
              AccountAvatar(email: model.signedInAccount(signIn), side: Self.avatar,
                needsYou: model.headline.choosesAccount)
              Text(L10n.Account.title)
                .font(Tokens.Typography.body.weight(.semibold))
                .foregroundStyle(Palette.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Tokens.Space.s)
            .padding(.vertical, Tokens.Space.xs)
            .frame(minHeight: Self.rowHeight, maxHeight: .infinity)
          }
          .accessibilityValue(model.headline.choosesAccount ? Text(L10n.Account.chooseBroker) : Text(verbatim: String()))
          .accessibilityIdentifier(FootID.account)
          Rectangle().fill(Palette.separator).frame(width: Tokens.Stroke.thin)
          Button { openAppSettings(.status) } label: {
            SettingsGear().frame(width: Self.rowHeight).frame(maxHeight: .infinity)
          }
          .tip(Text(L10n.Toolbar.settings))
          .accessibilityLabel(Text(L10n.Toolbar.settings))
          .accessibilityIdentifier(FootID.settings)
        }
        // As tall as the account's name needs at the largest text sizes; the gear fills it.
        .fixedSize(horizontal: false, vertical: true)
        .buttonStyle(.selectionRow())
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: Tokens.Radius.large, style: .continuous))
    .tickrCard(radius: Tokens.Radius.large)
    // The start time changes only with a new run: read it once per run.
    .task(id: model.status?.runId) { await model.refreshJobs() }
  }

  private var state: some View {
    HStack(spacing: Tokens.Space.s) {
      PulseDot(BotStateText.color(model), pulsing: model.isLive, event: model.status?.botState)
      Text(verbatim: BotStateText.words(model))
        .font(Tokens.Typography.body.weight(.semibold))
        .foregroundStyle(Palette.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
      if let started = startedAt {
        TimelineView(.periodic(from: .now, by: Tokens.Motion.clockTickSeconds)) { context in
          let time = BotStateText.uptime(since: started, now: model.botTime(context.date))
          Text(verbatim: time)
            .accessibilityLabel(Text(L10n.Root.uptime(time)))
        }
        .font(Tokens.Typography.annotation)
        .foregroundStyle(Palette.textQuaternary)
        .fixedSize()
      }
    }
    .padding(.horizontal, Tokens.Space.m)
    .padding(.vertical, Tokens.Space.xs)
    .frame(minHeight: Self.stateHeight)
    // The run's id is a code for the logs, not for reading here: it stays on hover only.
    .plainTip(model.status?.runId.map { String(localized: L10n.Root.run($0)) } ?? String())
  }

  /// When the running bot started; nil while it is not running, is not known to run now, or the
  /// time is unknown.
  private var startedAt: Date? {
    guard let response = model.response, let status = response.status, !response.stale, !model.botUnheard,
      status.botState == .running else { return nil }
    return model.jobs?.botStartedAt?.date
  }
}

/// The icon rail's foot: the bot's state as a dot, then the gear and the account.
struct SidebarRailFoot: View {
  @Environment(AppModel.self) private var model
  @Environment(\.openAppSettings) private var openAppSettings
  @State private var signIn = Container.shared.signInState()
  /// Side of a square button, in points.
  let side: CGFloat

  var body: some View {
    VStack(spacing: Tokens.Space.xs) {
      PulseDot(BotStateText.color(model), pulsing: model.isLive, event: model.status?.botState)
        .plainTip(BotStateText.words(model))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: BotStateText.words(model)))
        .padding(.bottom, Tokens.Space.xs)
      if let openAppSettings {
        Group {
          Button { openAppSettings(.status) } label: { SettingsGear().frame(width: side, height: side) }
            .tip(Text(L10n.Toolbar.settings))
            .accessibilityLabel(Text(L10n.Toolbar.settings))
            .accessibilityIdentifier(FootID.settings)
          Button { openAppSettings(.account) } label: {
            AccountAvatar(email: model.signedInAccount(signIn), side: SidebarFoot.avatar,
              needsYou: model.headline.choosesAccount)
              .frame(width: side, height: side)
          }
          .tip(Text(L10n.Account.title))
          .accessibilityLabel(Text(L10n.Account.title))
          .accessibilityValue(model.headline.choosesAccount ? Text(L10n.Account.chooseBroker) : Text(verbatim: String()))
          .accessibilityIdentifier(FootID.account)
        }
        .buttonStyle(.selectionRow(radius: Tokens.Radius.medium))
      }
    }
  }
}

/// The foot's two buttons for the UI tests, named the same in the sidebar and the rail.
private enum FootID {
  /// Accessibility id of the account's button.
  static let account = "sidebar-account"
  /// Accessibility id of the gear.
  static let settings = "sidebar-settings"
}

/// The design's gear in the sidebar's icon size.
private struct SettingsGear: View {
  var body: some View {
    DesignGlyphView(.settings, side: Tokens.Size.rowSymbol)
      .foregroundStyle(Palette.textTertiary)
      .accessibilityHidden(true)
  }
}

/// The bot's state in words and in its dot's colour, as the sidebar's foot and the rail say it.
@MainActor
enum BotStateText {
  /// "15h 54m" in the person's language: hours and minutes, never a clock reading ("15:54:21").
  static func uptime(since start: Date, now: Date) -> String {
    let seconds = max(0, Int(now.timeIntervalSince(start)))
    return Duration.seconds(seconds).formatted(.units(allowed: [.days, .hours, .minutes], width: .narrow).locale(.app))
  }

  /// The bot's state in words, as the card and the rail's dot say it.
  static func words(_ model: AppModel) -> String {
    if model.fetchError != nil { return String(localized: L10n.Root.apiUnreachable) }
    guard let response = model.response else { return String(localized: L10n.Root.connecting) }
    guard let status = response.status else { return String(localized: L10n.Common.unavailable) }
    // Off by the schedule (mockup v190, page p-off): "Off · until Mon 04:00", in grey.
    if model.isLive, let calm = model.botRun?.shortText { return calm }
    if response.silent { return String(localized: L10n.Root.stale(status.botState.title)) }
    return switch status.entriesHold {
    case .paused: String(localized: L10n.Root.statePaused(status.botState.title))
    case .stopsRefused: String(localized: L10n.Root.stateBlocked(status.botState.title))
    case nil: status.botState.title
    }
  }

  /// The colour of the bot's state dot.
  static func color(_ model: AppModel) -> Color {
    // No connection says nothing about the bot: a quiet grey, never the red of danger.
    guard model.fetchError == nil else { return Palette.textQuaternary }
    if model.isLive, model.botRun?.calm == true { return Palette.textQuaternary }
    guard let response = model.response, let status = response.status, !response.silent else { return Palette.loss }
    switch status.botState {
    case .running: return status.entriesHold == nil ? Palette.profit : Palette.warning
    // A state newer than the app is never read as calm or running.
    case .starting, .stopping, .other: return Palette.warning
    case .stopped: return Palette.textQuaternary
    }
  }
}

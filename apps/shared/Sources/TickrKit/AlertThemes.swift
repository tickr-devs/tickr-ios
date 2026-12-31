import Foundation

// The always-on alerts sorted by what they are about, for the Urgent card's "See all" list on both
// apps. The bot sends no theme, so the apps sort its kinds; a kind they do not sort (a new one
// from a newer bot) goes to "Other", never dropped and never shown as its code.

/// What an always-on alert is about.
public enum AlertTheme: CaseIterable, Sendable, Hashable {
  case positions, orders, bot, watchdog, security, other

  /// The theme of an alert kind; one not listed here is `.other`.
  public static func of(_ kind: String) -> AlertTheme {
    guard let code = AlertKindCode(rawValue: kind) else { return .other }
    switch code {
    case .unprotectedPosition, .stopRejected, .exitRefused, .exitNotFilled, .flattenAfterClose,
      .notFlatAfterFlatten, .streamLostWithPosition, .foreignExposure:
      return .positions
    case .unknownOrderStatus, .brokerReadsFailing, .tokenNeedsConfirmation:
      return .orders
    case .botCrashed, .botDidNotStart, .botDidNotStop, .botDown, .botDownWithOpenTrade, .preflightFailed,
      .strategyNotLoaded, .protectionChangeIgnored, .marketFeedDown:
      return .bot
    case .watchdogNotFlat, .watchdogCannotCheck, .watchdogRestartedBot, .watchdogRestartRefused,
      .watchdogRestartFailed:
      return .watchdog
    case .apiCredentialsUnexpected, .remoteAuthBlocked, .riskCommandUsed, .deviceSession,
      .authAuthority, .accountRecovery:
      return .security
    case .dailyCeilingReached, .observersStopped, .diskLow, .feesUnknown, .feesCorrected,
      .operatorHold:
      return .other
    }
  }
}

extension AlertsV1 {
  /// The always-on kinds by theme, in the themes' order and each theme's kinds in the bot's
  /// order; a theme with no kind is left out.
  public var lockedThemes: [(theme: AlertTheme, kinds: [AlertKindV1])] {
    let locked = lockedKinds
    return AlertTheme.allCases.compactMap { theme in
      let found = locked.filter { AlertTheme.of($0.kind) == theme }
      return found.isEmpty ? nil : (theme, found)
    }
  }

  /// Whether every channel the bot routes to passed its latest morning check.
  public var allChannelsWork: Bool { !channels.isEmpty && channels.allSatisfy(\.configured) }
}

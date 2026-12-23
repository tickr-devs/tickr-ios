import SwiftUI
import TickrKit

// How the notification settings name and colour what the bot answers (GET /alerts): the channels,
// the groups and a channel's state after the morning check, shared by the screen's views.

extension AlertChannel {
  /// The channel's full name, its note and its symbol.
  public var title: LocalizedStringResource {
    switch self {
    case .telegram: AlertText.telegramChannel
    case .push: AlertText.pushChannel
    }
  }

  var note: LocalizedStringResource {
    switch self {
    case .telegram: AlertText.telegramNote
    case .push: AlertText.pushNote
    }
  }

  var symbol: String {
    switch self {
    case .telegram: NotificationSymbol.telegram
    case .push: NotificationSymbol.push
    }
  }
}

extension AlertGroup {
  var title: LocalizedStringResource {
    switch self {
    case .critical: AlertText.critical
    case .trading: AlertText.trading
    case .day: AlertText.day
    case .lab: AlertText.lab
    }
  }
}

extension AlertChannelV1 {
  /// How the channel's row reads: green when the morning check proved it, amber when it failed
  /// there, grey when nothing says yet or it does not exist yet.
  var health: SystemCard.Health {
    if configured { return .good }
    switch cause {
    case .checkFailed: return .attention
    case .preflightUnreadable, .other: return .unknown
    case .noPreflight, .notConfigured, .notBuilt, nil: return .idle
    }
  }

  var state: LocalizedStringResource {
    if configured { return AlertText.works }
    switch cause {
    case .noPreflight: return AlertText.noPreflight
    case .preflightUnreadable: return AlertText.preflightUnreadable
    case .checkFailed: return AlertText.checkFailed
    case .notConfigured: return AlertText.notConfigured
    case .notBuilt, nil: return AlertText.notBuilt
    case .other: return AlertChannelCause.otherTitle
    }
  }
}

/// The notification settings before their first read: their rows' outline, never an empty screen.
public struct NotificationSettingsLoading: View {
  /// Rows of the outline.
  static let rows = 6

  public init() {}

  public var body: some View { Skeleton(nil) { SkeletonRows(Self.rows) } }
}

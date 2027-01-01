import Foundation
import Testing
@testable import TickrKit

/// The Urgent card's themes: every always-on kind lands in exactly one theme, in the bot's order,
/// and a kind the app does not sort goes to "Other" rather than being dropped.
@Suite struct AlertThemesTests {
  private func alerts() throws -> AlertsV1 {
    try Wire.decoder().decode(AlertsV1.self, from: fixture("alerts-v1.json"))
  }

  @Test func everyLockedKindIsInOneTheme() throws {
    let alerts = try alerts()
    let sorted = alerts.lockedThemes.flatMap(\.kinds).map(\.kind)
    #expect(sorted.count == alerts.lockedKinds.count)
    #expect(Set(sorted) == Set(alerts.lockedKinds.map(\.kind)))
    let themes = alerts.lockedThemes.map(\.theme)
    #expect(themes == AlertTheme.allCases.filter { themes.contains($0) })
    for section in alerts.lockedThemes {
      let order = alerts.lockedKinds.map(\.kind).filter { AlertTheme.of($0) == section.theme }
      #expect(section.kinds.map(\.kind) == order)
    }
  }

  @Test func knownKindsHaveTheirTheme() {
    #expect(AlertTheme.of(AlertKindCode.unprotectedPosition.rawValue) == .positions)
    #expect(AlertTheme.of(AlertKindCode.tokenNeedsConfirmation.rawValue) == .orders)
    #expect(AlertTheme.of(AlertKindCode.botDownWithOpenTrade.rawValue) == .bot)
    #expect(AlertTheme.of(AlertKindCode.watchdogRestartFailed.rawValue) == .watchdog)
    #expect(AlertTheme.of(AlertKindCode.deviceSession.rawValue) == .security)
    #expect(AlertTheme.of(AlertKindCode.authAuthority.rawValue) == .security)
    #expect(AlertTheme.of(AlertKindCode.operatorHold.rawValue) == .other)
    #expect(AlertTheme.of(AlertKindCode.accountRecovery.rawValue) == .security)
  }

  @Test func anUnknownKindIsOther() {
    #expect(AlertTheme.of("a-kind-from-a-newer-bot") == .other)
  }

  @Test func channelsWorkOnlyWhenEachPassed() throws {
    let alerts = try alerts()
    // The fixture's push channel is not set up.
    #expect(!alerts.allChannelsWork)
  }
}

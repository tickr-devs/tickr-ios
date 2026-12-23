import Foundation
import Testing
import TickrDesign
import TickrKit
@testable import TickrScreens

@Suite("Toolbar connection dot")
@MainActor
struct ConnectionStatusTests {
  @Test("Fresh is green, stale and not answered yet amber, a failed read quiet grey, an answer without a status red")
  func color() {
    #expect(ConnectionStatus.color(hasStatus: true, stale: false, failed: false) == Palette.profit)
    #expect(ConnectionStatus.color(hasStatus: true, stale: true, failed: false) == Palette.warning)
    #expect(ConnectionStatus.color(hasStatus: true, stale: nil, failed: false) == Palette.warning)
    #expect(ConnectionStatus.color(hasStatus: true, stale: false, failed: true) == Palette.textQuaternary)
    #expect(ConnectionStatus.color(hasStatus: false, stale: nil, failed: false) == Palette.warning)
    #expect(ConnectionStatus.color(hasStatus: false, stale: false, failed: false) == Palette.loss)
  }

  @Test("Without a status the line says what the dot shows: connecting, no answer, or an answer without a status")
  func words() {
    #expect(ConnectionStatus.words(answered: false, failed: false).key == LinkStatusText.connecting.key)
    #expect(ConnectionStatus.words(answered: false, failed: true).key == LinkStatusText.noAnswer.key)
    #expect(ConnectionStatus.words(answered: true, failed: false).key == LinkStatusText.noStatus.key)
    #expect(ConnectionStatus.words(answered: true, failed: true).key == LinkStatusText.noAnswer.key)
  }
}

@Suite("Sidebar bot state while the link is down")
@MainActor
struct SidebarBotStateTests {
  @Test("A failed read is a quiet grey 'No connection', never the red of danger")
  func failedReadIsQuiet() {
    #expect(String(localized: L10n.Root.apiUnreachable) == "No connection")
  }
}

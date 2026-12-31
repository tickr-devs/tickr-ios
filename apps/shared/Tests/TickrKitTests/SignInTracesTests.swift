import FactoryTesting
import Foundation
import Testing
@testable import TickrKit

/// What the app left outside itself for the account is cleared once with each end of a sign-in.
@MainActor
@Suite(.container) struct SignInTracesTests {
  /// How many times the traces were cleared.
  private final class Clears {
    var times = 0
  }

  private func state(signedIn: Bool, _ clears: Clears) throws -> SignInState {
    let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
    let state = SignInState(signedIn: signedIn, defaults: defaults)
    state.clearsTraces { clears.times += 1 }
    return state
  }

  @Test("Signing out clears them")
  func signedOut() throws {
    let clears = Clears()
    let state = try state(signedIn: true, clears)
    #expect(clears.times == 0)
    state.signedOut()
    #expect(clears.times == 1)
  }

  @Test("A sign-in the bot ended clears them once")
  func ended() throws {
    let clears = Clears()
    let state = try state(signedIn: true, clears)
    state.end(.expired)
    state.end(.expired)
    #expect(clears.times == 1)
  }
}

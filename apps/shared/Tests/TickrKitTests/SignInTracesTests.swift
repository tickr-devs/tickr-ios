import FactoryTesting
import Foundation
import Security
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

  @Test("The account is gone only without a sign-in, on an address that needs one")
  func accountGone() throws {
    let clears = Clears()
    let state = try state(signedIn: true, clears)
    #expect(!state.accountGone)
    state.signedOut()
    #expect(state.accountGone)
    state.accountNeeded = false
    #expect(!state.accountGone)
  }

  @Test("A kept sign-in that cannot be read yet is not gone, until it is signed out")
  func hidden() throws {
    let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
    let keychain = Keychain(items: LockedItems())
    #expect(keychain.readToken() == nil && keychain.hidesToken())
    #expect(!Keychain(items: MemoryKeychain()).hidesToken())
    let state = SignInState(signedIn: false, hidden: keychain.hidesToken(), defaults: defaults)
    #expect(!state.accountGone)
    state.signedOut()
    #expect(state.accountGone)
  }

  /// A Keychain before the phone's first unlock: the item is there and cannot be read.
  private struct LockedItems: KeychainItems {
    func copy(_ query: [String: Any]) -> Data? { nil }
    func holds(_ query: [String: Any]) -> Bool { true }
    func update(_ query: [String: Any], _ attributes: [String: Any]) -> OSStatus { errSecInteractionNotAllowed }
    func add(_ item: [String: Any]) -> OSStatus { errSecInteractionNotAllowed }
    func delete(_ query: [String: Any]) -> OSStatus { errSecInteractionNotAllowed }
  }
}

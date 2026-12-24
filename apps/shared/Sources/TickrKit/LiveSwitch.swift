import Foundation
import Observation

/// Turning live trading on and off from this device: what the owner reads, Face ID or Touch ID,
/// then the signed confirmation. The state itself is the bot's (GET /broker, `LiveState`); this
/// holds only what this device is doing about it.
@MainActor
@Observable
public final class LiveSwitch {
  public enum Failure: Equatable, Sendable {
    /// The limits or the purpose changed since they were shown: read them again, then confirm.
    case changed
    /// Only a new sign-in on this device lets it confirm (`APIClient.stepUpNeeded`).
    case signInAgain
    /// The bot's refusal or the link's failure, in the person's language.
    case text(String)
  }

  /// What the bot asks to confirm, as last read: the limits the card shows before the press.
  public private(set) var offer: LiveIntentV1?
  public private(set) var failure: Failure?
  /// A confirmation or a turn-off is under way: the card takes no other press.
  public private(set) var busy = false
  /// Counts the reads and resets, so an answer to an older one changes nothing.
  @ObservationIgnored private var asked = 0

  @ObservationIgnored @Injected(\.stepUpKeys) private var keys
  @ObservationIgnored @Injected(\.botSession) private var session
  @ObservationIgnored @Injected(\.deviceAttester) private var attester

  @ObservationIgnored @Injected(\.now) private var clock

  /// The time the card counts the next trading day from.
  public var now: Date { clock() }

  /// Whether signing in again gives this device a key Apple confirms: a Mac before macOS 27 has no way to.
  public var signInHelps: Bool { attester.isSupported }

  public init() {}

  /// Forgets what was read (signed out, or another address).
  public func reset() {
    asked += 1
    offer = nil
    failure = nil
  }

  /// Reads what there is to confirm in `environment`, so the card can show it. Shows a failure
  /// only when this device cannot confirm at all: the press reports the rest.
  public func look(environment: String, client: APIClient) async {
    guard !busy else { return }
    asked += 1
    let mine = asked
    guard await session.stepUpKey() != nil else {
      if mine == asked { (offer, failure) = (nil, .signInAgain) }
      return
    }
    do {
      let read = try await client.liveIntent(environment: environment)
      guard mine == asked else { return }
      offer = read
      if failure == .signInAgain { failure = nil }
    } catch {
      guard mine == asked else { return }
      offer = nil
      failure = Self.needsSignIn(error) ? .signInAgain : nil
    }
  }

  /// Confirms what `offer` shows. The bot is asked again first, because its text lives a short
  /// while: anything else than what the owner read is shown, not signed. Returns the bot's new
  /// broker document, or nil when nothing is known to have changed (`failure`, or the owner
  /// cancelled); after a lost answer the caller's next read of GET /broker tells.
  public func confirm(client: APIClient, reason: String) async -> BrokerV1? {
    guard !busy, let shown = offer else { return nil }
    return await run {
      guard let key = await self.session.stepUpKey() else { throw StepUpError.unusable }
      let fresh = try await client.liveIntent(environment: shown.environment)
      self.offer = fresh
      guard fresh.confirms != .other, fresh.asksTheSame(as: shown) else {
        self.failure = .changed
        return nil
      }
      let signature = try await self.keys.signature(of: Data(fresh.message.utf8), by: key.stored, reason: reason)
      return try await client.confirmLive(fresh, signature: signature)
    }
  }

  /// Turns live trading off in `environment`: asks nothing first, from any device.
  public func turnOff(environment: String, client: APIClient) async -> BrokerV1? {
    guard !busy else { return nil }
    return await run { try await client.turnLiveOff(environment: environment) }
  }

  private func run(_ work: () async throws -> BrokerV1?) async -> BrokerV1? {
    asked += 1
    busy = true
    failure = nil
    defer { busy = false }
    do {
      return try await work()
    } catch StepUpError.declined {
      return nil
    } catch StepUpError.unavailable {
      failure = .text(String(localized: LiveText.checkUnavailable))
      return nil
    } catch {
      failure = Self.needsSignIn(error) ? .signInAgain : .text(ErrorText.cause(error))
      return nil
    }
  }

  /// Whether only a new sign-in here helps.
  private static func needsSignIn(_ error: any Error) -> Bool {
    if error as? StepUpError == .unusable { return true }
    guard case .refused(_, APIClient.stepUpNeeded, _) = error as? APIError else { return false }
    return true
  }
}

import Foundation
import Observation

/// The broker keys as the bot tells them (GET /broker): the same in both apps' models. Read while a
/// screen that shows them is open.
@MainActor
@Observable
public final class BrokerDesk {
  /// This read's name among the live socket's followers.
  static let owner = "broker"
  /// Seconds between two reads without a live socket: the bot changes the state by itself (the last
  /// trade closed, the restart ended).
  static let pollSeconds = 5.0

  public private(set) var document: BrokerV1?
  /// Why it could not be read, if it could not; nil also from a bot without the route.
  public private(set) var error: String?
  /// Counts the reads and resets, so an answer to an older one changes nothing.
  @ObservationIgnored private var asked = 0

  public init() {}

  /// Forgets what was read (signed out, or another address).
  public func reset() {
    asked += 1
    document = nil
    error = nil
  }

  /// One read; a failed one clears the document, so an old "Working" never reads as current.
  public func refresh(client: APIClient) async {
    asked += 1
    let mine = asked
    do {
      let read = try await client.broker()
      guard mine == asked else { return }
      document = read
      error = nil
    } catch is CancellationError {
      return
    } catch {
      guard mine == asked else { return }
      document = nil
      self.error = BrokerKeyCard.notServed(error) ? nil : ErrorText.cause(error)
    }
  }

  /// Reads whenever the bot's answer changes, until cancelled; every few seconds without a live
  /// socket.
  public func follow(client: APIClient) async {
    if let socket = client.liveSocket {
      await socket.follow(Self.owner, { [client.brokerWatch] }, read: { [weak self] in
        await self?.refresh(client: client)
      })
      return
    }
    while !Task.isCancelled {
      await refresh(client: client)
      try? await Task.sleep(for: .seconds(Self.pollSeconds))
    }
  }
}

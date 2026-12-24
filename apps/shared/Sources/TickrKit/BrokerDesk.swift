import Foundation
import Observation

/// The broker keys and live trading as the bot tells them (GET /broker), with what this device does
/// about live trading (`LiveSwitch`): the same in both apps' models. Read while a screen that shows
/// it is open.
@MainActor
@Observable
public final class BrokerDesk {
  /// This read's name among the live socket's followers.
  static let owner = "broker"
  /// Seconds between two reads without a live socket: the bot changes the state by itself (the last
  /// trade closed, the restart ended).
  /// Also between two tries to read what there is to confirm.
  static let pollSeconds = 5.0

  public private(set) var document: BrokerV1?
  /// Why it could not be read, if it could not; nil also from a bot without the route.
  public private(set) var error: String?
  public let live = LiveSwitch()
  /// Counts the reads, changes and resets, so an answer to an older one changes nothing.
  @ObservationIgnored private var asked = 0
  /// The card whose confirmation was last asked for.
  @ObservationIgnored private var offered: LiveCard?

  public init() {}

  /// What the trading mode card shows of live trading; nil from a bot that cannot switch it.
  public var card: LiveCard? { document.flatMap(LiveCard.init) }

  /// Forgets what was read (signed out, or another address).
  public func reset() {
    asked += 1
    document = nil
    error = nil
    offered = nil
    live.reset()
  }

  /// One read; a failed one clears the document, so an old "Working" or "on" never reads as current.
  /// Only a read that fails under a press leaves it: that press ends with its answer or a new read (`took`).
  public func refresh(client: APIClient) async {
    asked += 1
    let mine = asked
    do {
      let read = try await client.broker()
      guard mine == asked else { return }
      show(read)
    } catch is CancellationError {
      return
    } catch {
      guard mine == asked, !live.busy else { return }
      show(nil, error: BrokerKeyCard.notServed(error) ? nil : ErrorText.cause(error))
    }
  }

  /// Once the card says something else, what it said of an earlier press goes.
  private func show(_ read: BrokerV1?, error: String? = nil) {
    let before = card
    document = read
    self.error = error
    if card != before { live.dropNotes() }
  }

  /// Reads whenever the bot's answer changes, until cancelled; every few seconds without a live
  /// socket.
  public func follow(client: APIClient) async {
    async let offers: Void = retryOffer(client: client)
    if let socket = client.liveSocket {
      await socket.follow(Self.owner, { [client.brokerWatch] }, read: { [weak self] in
        await self?.refresh(client: client)
        await self?.lookAtOffer(client: client)
      })
    } else {
      while !Task.isCancelled {
        await refresh(client: client)
        await lookAtOffer(client: client)
        try? await Task.sleep(for: .seconds(Self.pollSeconds))
      }
    }
    await offers
  }

  /// Asks the bot what there is to confirm when that may have changed, or while it is not known.
  func lookAtOffer(client: APIClient) async {
    let card = card
    let changed = card != offered
    offered = card
    guard let card, card.asksToConfirm, changed || live.offer == nil else { return }
    await live.look(environment: card.environment, client: client)
  }

  /// A failed look is tried again: the bot's answer may not change for hours.
  private func retryOffer(client: APIClient) async {
    while !Task.isCancelled {
      try? await Task.sleep(for: .seconds(Self.pollSeconds))
      if !Task.isCancelled { await lookAtOffer(client: client) }
    }
  }

  /// Confirms what the card shows with Face ID or Touch ID; whether the bot took it.
  public func confirm(client: APIClient, reason: String) async -> Bool {
    let answer = await live.confirm(client: client, reason: reason)
    return await took(answer, client: client)
  }

  /// Turns live trading off; whether the bot took it.
  public func turnOff(client: APIClient) async -> Bool {
    guard let card else { return false }
    let answer = await live.turnOff(environment: card.environment, client: client)
    return await took(answer, client: client)
  }

  /// Shows the bot's answer. Without one, a cancelled Face ID included, it asks how things stand: a
  /// lost answer may have been carried out, and a read that failed under the press was left out.
  private func took(_ answer: BrokerV1?, client: APIClient) async -> Bool {
    guard let answer else {
      await refresh(client: client)
      return false
    }
    asked += 1
    show(answer)
    return true
  }
}

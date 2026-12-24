import Foundation
import Observation
import TickrKit

/// The devices signed in to the account, as one screen reads them (GET /devices), and signing the
/// others out. Each sign-out is sent once, never again by itself; whatever the answer, the list is
/// read again and says who is still signed in.
@MainActor
@Observable
public final class SignedInDevices {
  /// What a sign-out ends.
  enum Target: Hashable {
    case device(String)
    case others
  }

  /// Seconds between reads of the list while it shows.
  static let readSeconds = 30.0

  /// The sign-ins, this device's apart; nil until the first read answers.
  private(set) var this: DeviceCard?
  private(set) var others: [DeviceCard]?
  /// When the list was read: the ages on the rows are as of then.
  private(set) var readAt: Date?
  /// Why the last read failed, if it did; the list before it stays.
  private(set) var error: String?
  /// The sign-out under way, and the last one the bot did not confirm.
  private(set) var signingOut: Target?
  private(set) var failed: Target?

  /// The bot answered that it has no such list: an older one, one with the list off, the demo day.
  private(set) var notServed = false

  /// Whose list is held: the address it was read at and the sign-in it was read with.
  private struct Source: Equatable {
    let address: URL
    let account: SignedInAccount?
  }

  @ObservationIgnored private var source: Source?
  @ObservationIgnored @Injected(\.now) private var now
  @ObservationIgnored @Injected(\.signInState) private var signIn

  /// Whether there is a list to open: it was read, or it exists and could not be read.
  public var exists: Bool { others != nil || error != nil }

  /// Every sign-in; nil while unknown, or where the bot has no such list.
  public var count: Int? { others.map { $0.count + (this == nil ? 0 : 1) } }

  /// Reads the list until cancelled. A screen shown again reads over the list it had, so the row
  /// that opens it and the button under that row keep their places; another address or another
  /// sign-in is another account's list and starts from nothing.
  public func follow(_ client: APIClient) async {
    let source = Source(address: client.baseURL, account: signIn.account)
    if source != self.source {
      self.source = source
      forget()
    }
    failed = nil
    while !Task.isCancelled {
      await read(client)
      try? await Task.sleep(for: .seconds(Self.readSeconds))
    }
  }

  func read(_ client: APIClient) async {
    do {
      let devices = try await client.devices().devices
      this = devices.first(where: \.thisDevice).map(DeviceCard.init)
      others = devices.filter { !$0.thisDevice }.map(DeviceCard.init)
      readAt = now()
      error = nil
      notServed = false
    } catch {
      // No such route: no list, rather than a failure, also where one was read before.
      if BrokerAccountCard.notServed(error) {
        forget()
        notServed = true
        return
      }
      // Cancelled: what was shown stays.
      guard let words = ErrorText.describe(error) else { return }
      self.error = words
      notServed = false
    }
  }

  private func forget() {
    this = nil
    others = nil
    readAt = nil
    error = nil
    notServed = false
  }

  func signOut(_ target: Target, _ client: APIClient) async {
    guard signingOut == nil else { return }
    signingOut = target
    failed = nil
    do {
      switch target {
      case .device(let id): try await client.signOutDevice(id)
      case .others: try await client.signOutOtherDevices()
      }
    } catch {
      failed = target
    }
    await read(client)
    signingOut = nil
  }
}

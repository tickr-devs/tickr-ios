import Foundation
import Observation

/// Where the account's sign-ins came from, for the one page that shows them: asked of the bot after
/// Face ID or Touch ID, held in memory only and forgotten as the page goes (docs/api.md, "Device
/// addresses and places").
@MainActor
@Observable
public final class DevicePlaces {
  /// What the page is doing about a press.
  public enum Step: Sendable {
    case ready, asking, reading
  }

  /// First line of the text the key signs, so a signature made for another purpose never opens this.
  nonisolated static let purpose = "tickr-device-places"

  /// Status of the challenge at a bot that keeps no addresses, or an older one.
  nonisolated static let notKept = 404

  /// Whether this device can ask this bot; nil until the bot answered. False where the bot keeps no
  /// addresses, this device has no Face ID or Touch ID set up, or it has no key and a new sign-in would
  /// bring none (`signInHelps`).
  public private(set) var offered: Bool?
  /// The check this device asks for.
  public private(set) var check: StepUpCheck?
  public private(set) var step = Step.ready
  /// Why the last press showed nothing, in the person's language.
  public private(set) var failure: String?
  /// The places by the sign-in's id; nil until they are shown.
  private var places: [String: DevicePlaceV1]?
  public private(set) var credit: PlaceCredit?
  /// Counts the pages, so an answer to a page that is gone shows nothing.
  @ObservationIgnored private var page = 0

  @ObservationIgnored @Injected(\.stepUpKeys) private var keys
  @ObservationIgnored @Injected(\.botSession) private var session
  @ObservationIgnored @Injected(\.deviceAttester) private var attester

  public init() {}

  public var shown: Bool { places != nil }

  /// The places of the sign-in `id`; nil while none are shown, or for one the bot did not name.
  public subscript(id: String) -> DevicePlaceV1? { places?[id] }

  /// Asks the bot once whether it has places to show; after a failure the next call asks again.
  public func look(_ client: APIClient) async {
    guard offered == nil else { return }
    let mine = page
    check = keys.check()
    let key = await session.stepUpKey()
    guard mine == page else { return }
    guard check != nil, key != nil || signInHelps else {
      offered = false
      return
    }
    do {
      _ = try await client.devicePlacesChallenge()
      if mine == page { offered = true }
    } catch APIError.refused(Self.notKept, _, _) {
      if mine == page { offered = false }
    } catch APIError.refused(_, APIClient.stepUpNeeded, _) {
      // The press says to sign in again, where that brings a key the bot takes.
      if mine == page { offered = signInHelps }
    } catch {
      // No answer says nothing about the bot.
    }
  }

  /// Asks for the check with `reason`, then the bot for the places. A cancelled check says nothing.
  public func show(_ client: APIClient, reason: String) async {
    guard step == .ready else { return }
    let mine = page
    failure = nil
    step = .asking
    do {
      guard let key = await session.stepUpKey() else { throw StepUpError.unusable }
      let challenge = try await client.devicePlacesChallenge().challenge
      // No check over another screen for a page that went meanwhile.
      guard mine == page else { return }
      let text = Data([Self.purpose, challenge].joined(separator: "\n").utf8)
      let signature = try await keys.signature(of: text, by: key.stored, reason: reason)
      guard mine == page else { return }
      step = .reading
      let answer = try await client.devicePlaces(challenge: challenge, signature: signature)
      guard mine == page else { return }
      places = Dictionary(answer.places.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
      credit = answer.attribution.map(PlaceCredit.init)
    } catch {
      guard mine == page else { return }
      failure = Self.words(error)
    }
    step = .ready
  }

  /// The page is gone, or shows another account.
  public func forget() {
    page += 1
    offered = nil
    step = .ready
    failure = nil
    places = nil
    credit = nil
  }

  /// Whether signing in again gives this device a key Apple confirms: a Mac before macOS 27 has no way to.
  private var signInHelps: Bool { attester.isSupported }

  private static func words(_ error: any Error) -> String? {
    if error as? StepUpError == .declined || error is CancellationError { return nil }
    return LiveSwitch.needsSignIn(error) ? String(localized: DeviceText.placesSignIn) : LiveSwitch.cause(error)
  }
}

/// The credit the place file's licence asks for, with the address in its brackets as a link: "IP
/// Geolocation by DB-IP (db-ip.com)" links its last word, "DB-IP".
public struct PlaceCredit: Hashable, Sendable {
  /// Scheme of the link: the credit names only the host.
  static let scheme = "https://"

  public let text: AttributedString

  public init(_ credit: String) {
    var parts = credit.split(separator: " ")
    guard let last = parts.last, last.hasPrefix("("), last.hasSuffix(")"), parts.count > 1,
      let url = URL(string: Self.scheme + last.dropFirst().dropLast()) else {
      text = AttributedString(credit)
      return
    }
    parts.removeLast()
    var linked = AttributedString(String(parts.removeLast()))
    linked.link = url
    text = AttributedString(parts.map { $0 + " " }.joined()) + linked
  }
}

extension DeviceAddressV1 {
  /// Between the parts of a place.
  static let separator = ", "

  /// "Brooklyn, New York, US"; nil where the address names no place.
  public var place: String? {
    let parts = [city, region, country].compactMap(\.self)
    return parts.isEmpty ? nil : parts.joined(separator: Self.separator)
  }

  /// The place in one word, for the device's line: the city, or the nearest thing known.
  public var shortPlace: String? { city ?? region ?? country }
}

extension APIClient {
  /// Paths of the two requests (docs/api.md).
  static let devicePlacesPath = "/devices/places"
  static let devicePlacesChallengePath = "/devices/places/challenge"

  /// A one-use challenge for `devicePlaces`. Refused (404) while the bot keeps no addresses.
  func devicePlacesChallenge() async throws -> CommandChallengeV1 {
    try await places(Self.devicePlacesChallengePath, [:])
  }

  /// The places, for the step-up `signature` (DER) of the challenge's text.
  func devicePlaces(challenge: String, signature: Data) async throws -> DevicePlacesV1 {
    try await places(Self.devicePlacesPath,
      [Self.challengeKey: challenge, Self.signatureKey: signature.base64EncodedString()])
  }

  private func places<Answer: Decodable>(_ path: String, _ fields: [String: String]) async throws -> Answer {
    let body = try JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys])
    return try await perform(request(path: path, body: body), expect: Self.ok)
  }
}

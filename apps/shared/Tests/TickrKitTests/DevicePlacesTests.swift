import CryptoKit
import FactoryTesting
import Foundation
import Testing
@testable import TickrKit

/// Where the sign-ins came from (DevicePlaces.swift): offered only where the bot has it, signed for
/// once, and gone with the page.
@MainActor
@Suite(.container) struct DevicePlacesTests {
  private static let challenge = "q2X9"
  private static let challenged = ScriptedTransport.Answer.http(
    200, #"{"challenge":"q2X9","expires_at":"2026-11-16T15:01:00.123Z","api_version":1}"#)
  private static let expired = ScriptedTransport.Answer.http(409, LiveSwitchTests.refusal("step_up_expired", "expired"))
  private static let needsKey = ScriptedTransport.Answer.http(403, LiveSwitchTests.refusal("biometric_required", "no key"))
  private static let off = ScriptedTransport.Answer.http(404, LiveSwitchTests.refusal("not_found", "no resource"))

  private let device = LiveSwitchTests()

  private func answer() throws -> ScriptedTransport.Answer {
    .http(200, String(data: try fixture("devices-places-v1.json"), encoding: .utf8) ?? "")
  }

  @Test func theCheckIsSignedForAndThePlacesShown() async throws {
    let (_, key) = try await device.device()
    let transport = ScriptedTransport([Self.challenged, Self.challenged, try answer()])
    let bot = device.client(transport)
    let places = Container.shared.devicePlaces()
    await places.look(bot)
    #expect(places.offered == true && places.check == .faceID && !places.shown)
    await places.look(bot)
    #expect(transport.sent.count == 1, "asked once")
    await places.show(bot, reason: "why")
    #expect(transport.sent.map { $0.url?.path ?? "" }
      == ["/devices/places/challenge", "/devices/places/challenge", "/devices/places"])
    let body = try #require(transport.body(2) as? [String: String])
    #expect(body["challenge"] == Self.challenge)
    let signature = try P256.Signing.ECDSASignature(derRepresentation: #require(Data(base64Encoded: body["signature"] ?? "")))
    let point = try P256.Signing.PublicKey(x963Representation: #require(key).publicPoint)
    #expect(point.isValidSignature(signature, for: Data("tickr-device-places\nq2X9".utf8)))
    #expect(places.shown && places.step == .ready && places.failure == nil)
    let phone = try #require(places["3f1c9a7e2b5d4f8a9c0e1d2b3a4f5e6d"])
    #expect(phone.signedInFrom?.place == "Brooklyn, New York, US" && phone.lastFrom?.shortPlace == "Jersey City")
    let web = try #require(places["0f1e2d3c4b5a69788796a5b4c3d2e1f0"])
    #expect(web.lastFrom?.address == "192.0.2.44" && web.lastFrom?.place == nil && web.lastFrom?.shortPlace == nil)
    #expect(places["1a2b3c4d5e6f708192a3b4c5d6e7f809"]?.lastFrom == nil)
    places.forget()
    #expect(!places.shown && places.credit == nil && places.offered == nil)
  }

  @Test func aBotWithoutPlacesOffersNone() async throws {
    _ = try await device.device()
    let places = Container.shared.devicePlaces()
    await places.look(device.client(ScriptedTransport([Self.off])))
    #expect(places.offered == false)
  }

  @Test func aDeviceWithoutTheCheckAsksNothing() async throws {
    _ = try await device.device()
    Container.shared.stepUpKeys.register { NoStepUpKeys() }
    let transport = ScriptedTransport([])
    let places = Container.shared.devicePlaces()
    await places.look(device.client(transport))
    #expect(places.offered == false && transport.sent.isEmpty)
  }

  @Test func noAnswerIsAskedAgain() async throws {
    _ = try await device.device()
    let bot = device.client(ScriptedTransport([.failure(.cannotConnectToHost), Self.challenged]))
    let places = Container.shared.devicePlaces()
    await places.look(bot)
    #expect(places.offered == nil)
    await places.look(bot)
    #expect(places.offered == true)
  }

  @Test func aCancelledCheckSendsNothingAndSaysNothing() async throws {
    _ = try await device.device()
    device.keys.refuses.withLock { $0 = .declined }
    let transport = ScriptedTransport([Self.challenged])
    let places = Container.shared.devicePlaces()
    await places.show(device.client(transport), reason: "why")
    #expect(transport.sent.count == 1 && places.failure == nil && !places.shown && places.step == .ready)
  }

  @Test func aRefusalIsSaidAndThePressComesBack() async throws {
    _ = try await device.device()
    Container.shared.deviceAttester.register { MemoryAttester() }
    let places = Container.shared.devicePlaces()
    await places.show(device.client(ScriptedTransport([Self.challenged, Self.expired])), reason: "why")
    #expect(places.failure != nil && !places.shown && places.step == .ready)
    let bot = device.client(ScriptedTransport([Self.needsKey, Self.needsKey]))
    await places.look(bot)
    #expect(places.offered == true, "the press says what to do")
    await places.show(bot, reason: "why")
    #expect(places.failure == String(localized: DeviceText.placesSignIn))
  }

  @Test func anAnswerToAPageThatIsGoneShowsNothing() async throws {
    _ = try await device.device()
    let places = Container.shared.devicePlaces()
    let transport = ScriptedTransport([Self.challenged, try answer()])
    transport.whileSending { await MainActor.run { places.forget() } }
    await places.show(device.client(transport), reason: "why")
    #expect(!places.shown && places.step == .ready)
    #expect(transport.sent.count == 1 && device.keys.signed.withLock { $0.isEmpty }, "no check for a page that is gone")
  }

  /// Signing in again brings a key only where the device can ask Apple: elsewhere the press could never work.
  @Test(arguments: [true, false]) func aDeviceAppleCannotConfirmIsOfferedNone(_ signedIn: Bool) async throws {
    _ = try await device.device(signedIn: signedIn)
    Container.shared.deviceAttester.register { NoAttester() }
    let transport = ScriptedTransport([Self.needsKey])
    let places = Container.shared.devicePlaces()
    await places.look(device.client(transport))
    #expect(places.offered == false && transport.sent.count == (signedIn ? 1 : 0))
  }

  /// A key made without Apple's proof still shows the places where the bot takes it.
  @Test func aKeyTheBotTakesIsEnoughWithoutApple() async throws {
    _ = try await device.device()
    Container.shared.deviceAttester.register { NoAttester() }
    let places = Container.shared.devicePlaces()
    await places.look(device.client(ScriptedTransport([Self.challenged])))
    #expect(places.offered == true)
  }

  @Test func theCreditLinksItsFile() throws {
    let credit = PlaceCredit("IP Geolocation by DB-IP (db-ip.com)").text
    #expect(String(credit.characters) == "IP Geolocation by DB-IP")
    let link = try #require(credit.runs.first { $0.link != nil })
    #expect(link.link?.absoluteString == "https://db-ip.com" && String(credit[link.range].characters) == "DB-IP")
    #expect(String(PlaceCredit("Some other file").text.characters) == "Some other file")
  }
}

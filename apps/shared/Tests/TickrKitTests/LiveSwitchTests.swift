import CryptoKit
import FactoryTesting
import Foundation
import Testing
@testable import TickrKit

/// Turning live trading on and off from this device (LiveSwitch.swift, LiveCard.swift).
@MainActor
@Suite(.container) struct LiveSwitchTests {
  let keys = MemoryStepUpKeys()

  nonisolated static func intent(
    _ id: String, loss: String = "5000", confirms: String = "live_on", next: String? = nil, from: String? = nil,
    changed: [String] = []
  ) -> String {
    func limits(_ loss: String) -> String {
      #"{"max_daily_loss_usd":"\#(loss)","position_notional_cap_usd":"1000","max_open_positions":20}"#
    }
    return #"{"environment":"live","intent_id":"\#(id)","confirms":"\#(confirms)","message":"text\n\#(id)","#
      + #""limits":\#(limits(loss)),"next_limits":\#(next.map(limits) ?? "null"),"#
      + #""next_from":\#(from.map { "\"\($0)\"" } ?? "null"),"#
      + #""changed":[\#(changed.map { "\"\($0)\"" }.joined(separator: ","))],"#
      + #""expires_at":"2026-11-16T15:02:00.123Z","api_version":1}"#
  }

  nonisolated static func broker(_ state: String?, ready: Bool = true, toConfirm: Bool = false) -> String {
    #"{"environments":[{"environment":"paper","real_money":false,"active":null,"change":null,"live_ready":null,"#
      + #""live_on":null},{"environment":"live","real_money":true,"active":null,"change":null,"#
      + #""live_ready":\#(ready),"live_on":\#(state == "on"),"live_state":\#(state.map { "\"\($0)\"" } ?? "null"),"#
      + #""limits_to_confirm":\#(toConfirm)}],"api_version":1}"#
  }

  nonisolated static func refusal(_ error: String, _ cause: String) -> String {
    #"{"error":"\#(error)","cause":"\#(cause)","api_version":1}"#
  }

  static func card(_ json: String) throws -> LiveCard? {
    LiveCard(try Wire.decoder().decode(BrokerV1.self, from: Data(json.utf8)))
  }

  /// A switch on a device signed in with a step-up key, unless `signedIn` is false, and its key.
  func device(signedIn: Bool = true) async throws -> (LiveSwitch, StepUpKey?) {
    let session = BotSession(keychain: Keychain(items: MemoryKeychain()), transport: ScriptedTransport([]),
      keys: MemoryKeys(), now: { .now })
    let key = signedIn ? keys.make() : nil
    let answer = try Wire.decoder().decode(SessionV1.self, from: Data(StepUpKeyTests.session(stepUp: signedIn).utf8))
    await session.signedIn(answer, stepUp: key)
    let keys = keys
    Container.shared.botSession.register { session }
    Container.shared.stepUpKeys.register { keys }
    return (LiveSwitch(), key)
  }

  func client(_ transport: ScriptedTransport) -> APIClient {
    APIClient(baseURL: BotAddress.url, token: "t", transport: transport)
  }

  @Test func confirmingSignsTheFreshTextOnce() async throws {
    let (live, key) = try await device()
    let transport = ScriptedTransport([
      .http(200, Self.intent("i1")), .http(200, Self.intent("i2")), .http(200, Self.broker("starting")),
    ])
    let bot = client(transport)
    await live.look(environment: "live", client: bot)
    #expect(live.offer?.limits.maxDailyLossUsd.text == "5000")
    let answer = try #require(await live.confirm(client: bot, reason: "why"))
    #expect(LiveCard(answer)?.state == .starting)
    #expect(live.failure == nil && !live.busy)
    #expect(transport.sent.map { $0.url?.path ?? "" }
      == ["/live-trading/intent", "/live-trading/intent", "/live-trading/confirm"])
    let body = try #require(transport.body(2) as? [String: String])
    #expect(body["environment"] == "live" && body["intent_id"] == "i2")
    let signature = try P256.Signing.ECDSASignature(derRepresentation: #require(Data(base64Encoded: body["signature"] ?? "")))
    let point = try P256.Signing.PublicKey(x963Representation: #require(key).publicPoint)
    #expect(point.isValidSignature(signature, for: Data("text\ni2".utf8)))
    #expect(keys.signed.withLock { $0.map(\.reason) } == ["why"])
  }

  @Test(arguments: [
    intent("i2", loss: "7000"), intent("i2", confirms: "limits"), intent("i2", next: "7000"),
    intent("i2", confirms: "something_new"),
  ])
  func whatTheOwnerDidNotReadIsShownNotSigned(_ fresh: String) async throws {
    let (live, _) = try await device()
    let transport = ScriptedTransport([.http(200, Self.intent("i1")), .http(200, fresh)])
    let bot = client(transport)
    await live.look(environment: "live", client: bot)
    #expect(await live.confirm(client: bot, reason: "why") == nil)
    #expect(live.failure == .changed && live.offer?.intentID == "i2")
    #expect(transport.sent.count == 2 && keys.signed.withLock { $0.isEmpty })
  }

  @Test func aPurposeThisAppDoesNotKnowIsNeverSigned() async throws {
    let (live, _) = try await device()
    let unknown = Self.intent("i1", confirms: "something_new")
    let bot = client(ScriptedTransport([.http(200, unknown), .http(200, unknown)]))
    await live.look(environment: "live", client: bot)
    #expect(await live.confirm(client: bot, reason: "why") == nil)
    #expect(live.failure == .changed && keys.signed.withLock { $0.isEmpty })
  }

  @Test func aCancelledFaceIDSendsNothingAndSaysNothing() async throws {
    let (live, _) = try await device()
    keys.refuses.withLock { $0 = .declined }
    let transport = ScriptedTransport([.http(200, Self.intent("i1")), .http(200, Self.intent("i2"))])
    let bot = client(transport)
    await live.look(environment: "live", client: bot)
    #expect(await live.confirm(client: bot, reason: "why") == nil)
    #expect(live.failure == nil && !live.busy && transport.sent.count == 2)
  }

  @Test func onlyANewSignInHelpsADeviceTheBotOrTheChipRefuses() async throws {
    let refused = Self.refusal("biometric_required", "sign in again")
    let (keyless, _) = try await device(signedIn: false)
    let nothing = ScriptedTransport([])
    await keyless.look(environment: "live", client: client(nothing))
    #expect(keyless.failure == .signInAgain && nothing.sent.isEmpty)

    let (unattested, _) = try await device()
    await unattested.look(environment: "live", client: client(ScriptedTransport([.http(403, refused)])))
    #expect(unattested.failure == .signInAgain && unattested.offer == nil)

    let (spent, _) = try await device()
    keys.refuses.withLock { $0 = .unusable }
    let bot = client(ScriptedTransport([.http(200, Self.intent("i1")), .http(200, Self.intent("i2"))]))
    await spent.look(environment: "live", client: bot)
    #expect(await spent.confirm(client: bot, reason: "why") == nil)
    #expect(spent.failure == .signInAgain)
  }

  /// A locked Face ID keeps its key: signing in again would not help.
  @Test func aCheckThatIsNotAvailableNowIsSaidAndSendsNothing() async throws {
    let (live, _) = try await device()
    keys.refuses.withLock { $0 = .unavailable }
    let transport = ScriptedTransport([.http(200, Self.intent("i1")), .http(200, Self.intent("i2"))])
    let bot = client(transport)
    await live.look(environment: "live", client: bot)
    #expect(await live.confirm(client: bot, reason: "why") == nil)
    #expect(live.failure == .text(String(localized: LiveText.checkUnavailable)) && transport.sent.count == 2)
  }

  /// Without Face ID or Touch ID a sign-in makes no key, so it is not offered.
  @Test func aDeviceWithoutACheckIsNotSentToSignIn() async throws {
    _ = try await device(signedIn: false)
    Container.shared.stepUpKeys.register { NoStepUpKeys() }
    let bare = LiveSwitch()
    await bare.look(environment: "live", client: client(ScriptedTransport([])))
    #expect(bare.failure == .noCheck && bare.check == nil)
    #expect(LiveText.name(bare.check) == "Face ID or Touch ID")
  }

  /// A refused turn-off is not the confirm button's note, nor the reverse, and goes with its sheet.
  @Test func eachPressKeepsItsOwnFailureUntilItsSheetCloses() async throws {
    let (live, _) = try await device()
    let refused = Self.refusal("conflict", "not now")
    let bot = client(ScriptedTransport([
      .http(200, Self.intent("i1", confirms: "limits")), .http(409, refused), .http(200, Self.intent("i2")),
    ]))
    await live.look(environment: "live", client: bot)
    #expect(await live.turnOff(environment: "live", client: bot) == nil)
    #expect(live.offFailure != nil && live.failure == nil)
    #expect(await live.confirm(client: bot, reason: "why") == nil)
    #expect(live.offFailure != nil && live.failure == .changed)
    live.closed(.off)
    #expect(live.offFailure == nil && live.failure == .changed)
    live.closed(.on)
    #expect(live.failure == nil)
  }

  @Test func aQuestionLastsOnlyWhileTheCardAsksIt() throws {
    func asks(_ state: String, toConfirm: Bool = false) throws -> [LiveQuestion] {
      let card = try #require(try Self.card(Self.broker(state, toConfirm: toConfirm)))
      return [.on, .off, .device].filter(card.asks)
    }
    #expect(try asks("off") == [.on, .device])
    #expect(try asks("on") == [.off])
    #expect(try asks("on", toConfirm: true) == [.off, .device])
    #expect(try asks("turning_off") == [])
  }

  /// Before the status is read nobody knows that no trade is open.
  @Test func anUnknownCountOfTradesIsNotNone() {
    #expect(String(localized: LiveText.offExplained(nil)).contains("Open trades close"))
    #expect(!String(localized: LiveText.offExplained(0)).contains("Open trades"))
    #expect(String(localized: LiveText.turningOnLine(nil)) != String(localized: LiveText.turningOnLine(0)))
  }

  @Test func aLostAnswerIsNeverSentAgain() async throws {
    let (live, _) = try await device()
    let transport = ScriptedTransport([
      .http(200, Self.intent("i1")), .http(200, Self.intent("i2")), .failure(.networkConnectionLost),
    ])
    let bot = client(transport)
    await live.look(environment: "live", client: bot)
    #expect(await live.confirm(client: bot, reason: "why") == nil)
    guard case .text = live.failure else { Issue.record("no failure shown"); return }
    #expect(transport.sent.count == 3)
  }

  @Test func turningOffAsksNothingFirst() async throws {
    let (live, _) = try await device(signedIn: false)
    let transport = ScriptedTransport([.http(200, Self.broker("turning_off"))])
    let answer = try #require(await live.turnOff(environment: "live", client: client(transport)))
    #expect(LiveCard(answer)?.state == .turningOff)
    #expect(transport.sent.first?.url?.path == "/live-trading/off")
    #expect(transport.body(0) as? [String: String] == ["environment": "live"])
  }

  @Test func theCardReadsTheBotsState() throws {
    #expect(try Self.card(Self.broker(nil)) == nil)
    let locked = try #require(try Self.card(Self.broker("off", ready: false)))
    #expect(locked.state == .locked && !locked.asksToConfirm && !locked.canTurnOff)
    let ready = try #require(try Self.card(Self.broker("off")))
    #expect(ready.state == .ready && ready.asksToConfirm && !ready.canTurnOff && ready.environment == "live")
    let running = try #require(try Self.card(Self.broker("on")))
    #expect(running.state == .on && !running.asksToConfirm && running.canTurnOff)
    #expect(try Self.card(Self.broker("on", toConfirm: true))?.asksToConfirm == true)
    let changed = try #require(try Self.card(Self.broker("limits_changed", toConfirm: true)))
    #expect(changed.state == .limitsChanged && changed.asksToConfirm && changed.canTurnOff)
    #expect(try Self.card(Self.broker("turning_off"))?.canTurnOff == false)
    #expect(try Self.card(Self.broker("paused_by_the_moon"))?.canTurnOff == true)
  }
}

// MARK: the broker desk and the card's words

extension LiveSwitchTests {
  @Test func theDeskShowsTheBotsAnswerAndForgetsAFailedRead() async throws {
    let (_, _) = try await device()
    let desk = BrokerDesk()
    let bot = client(ScriptedTransport([
      .http(200, Self.broker("off")), .http(200, Self.intent("i1")), .http(200, Self.intent("i2")),
      .http(200, Self.broker("on")), .http(200, Self.broker("turning_off")), .failure(.timedOut),
    ]))
    await desk.refresh(client: bot)
    #expect(desk.card?.state == .ready)
    await desk.live.look(environment: "live", client: bot)
    #expect(await desk.confirm(client: bot, reason: "why"))
    #expect(desk.card?.state == .on)
    #expect(await desk.turnOff(client: bot))
    #expect(desk.card?.state == .turningOff)
    await desk.refresh(client: bot)
    #expect(desk.document == nil && desk.error != nil)
  }

  /// A poll that fails under a press leaves the card, or its sheet would close on Face ID.
  @Test func aReadThatFailsUnderAPressKeepsTheCard() async throws {
    let (_, _) = try await device()
    let desk = BrokerDesk()
    let failing = client(ScriptedTransport([.failure(.timedOut)]))
    let pressing = ScriptedTransport([.http(200, Self.broker("turning_off"))])
    pressing.whileSending { await desk.refresh(client: failing) }
    await desk.refresh(client: client(ScriptedTransport([.http(200, Self.broker("on"))])))
    #expect(await desk.turnOff(client: client(pressing)))
    #expect(desk.card?.state == .turningOff && desk.error == nil)
  }

  /// Face ID cancelled after such a read: nothing else would read again, and the old card would stay.
  @Test func aCancelledPressReadsAgain() async throws {
    let (_, _) = try await device()
    let desk = BrokerDesk()
    let bot = client(ScriptedTransport([.http(200, Self.broker("off")), .http(200, Self.intent("i1"))]))
    await desk.refresh(client: bot)
    await desk.lookAtOffer(client: bot)
    keys.refuses.withLock { $0 = .declined }
    let failing = client(ScriptedTransport([.failure(.timedOut)]))
    let pressing = ScriptedTransport([.http(200, Self.intent("i2")), .http(200, Self.broker("on"))])
    pressing.whileSending { await desk.refresh(client: failing) }
    #expect(await desk.confirm(client: client(pressing), reason: "why") == false)
    #expect(desk.card?.state == .on && desk.live.failure == nil && pressing.sent.count == 2)
  }

  /// "Stay on paper" and the card's own confirmation have no sheet that closes.
  @Test func aNoteGoesWithTheCardItWasPressedOn() async throws {
    let (_, _) = try await device()
    let desk = BrokerDesk()
    let refused = Self.refusal("conflict", "not now")
    let bot = client(ScriptedTransport([
      .http(200, Self.broker("starting")), .http(409, refused), .http(200, Self.broker("starting")),
      .http(200, Self.broker("on", toConfirm: true)), .http(200, Self.intent("i1", confirms: "limits")),
      .http(200, Self.intent("i2", loss: "9000", confirms: "limits")), .http(200, Self.broker("on", toConfirm: true)),
      .http(200, Self.broker("off")),
    ]))
    await desk.refresh(client: bot)
    #expect(await desk.turnOff(client: bot) == false)
    #expect(desk.live.offFailure != nil)
    await desk.refresh(client: bot)
    #expect(desk.live.offFailure == nil)
    await desk.lookAtOffer(client: bot)
    #expect(await desk.confirm(client: bot, reason: "why") == false)
    #expect(desk.live.failure == .changed)
    await desk.refresh(client: bot)
    #expect(desk.live.failure == nil)
  }

  @Test func afterALostAnswerTheDeskReadsHowThingsStand() async throws {
    let (_, _) = try await device()
    let desk = BrokerDesk()
    let transport = ScriptedTransport([
      .http(200, Self.broker("on")), .failure(.networkConnectionLost), .http(200, Self.broker("turning_off")),
    ])
    let bot = client(transport)
    await desk.refresh(client: bot)
    #expect(await desk.turnOff(client: bot) == false)
    #expect(desk.card?.state == .turningOff && transport.sent.count == 3)
  }

  /// What to confirm is read once per card, and again only while it is not known.
  @Test func theDeskAsksForTheOfferUntilItHasIt() async throws {
    let (_, _) = try await device()
    let desk = BrokerDesk()
    let transport = ScriptedTransport([
      .http(200, Self.broker("off")), .failure(.timedOut), .http(200, Self.intent("i1")),
      .http(200, Self.broker("on", toConfirm: true)), .http(200, Self.intent("i2", confirms: "limits")),
    ])
    let bot = client(transport)
    await desk.refresh(client: bot)
    await desk.lookAtOffer(client: bot)
    #expect(desk.live.offer == nil)
    await desk.lookAtOffer(client: bot)
    await desk.lookAtOffer(client: bot)
    #expect(desk.live.offer?.intentID == "i1" && transport.sent.count == 3)
    await desk.refresh(client: bot)
    await desk.lookAtOffer(client: bot)
    #expect(desk.live.offer?.intentID == "i2")
  }

  @Test func aBotWithoutTheRouteShowsNoCardAndNoFailure() async throws {
    let desk = BrokerDesk()
    await desk.refresh(client: client(ScriptedTransport([.http(404, Self.refusal("not_found", "no such route"))])))
    #expect(desk.card == nil && desk.error == nil)
  }

  static func change(_ json: String) throws -> LiveLimitChange {
    LiveLimitChange(try Wire.decoder().decode(LiveIntentV1.self, from: Data(json.utf8)))
  }

  @Test func theCardNamesTheOneLimitThatChanged() throws {
    let loss = "risk.max_daily_loss_usd", cap = "risk.position_notional_cap_usd"
    #expect(try Self.change(Self.intent("i", loss: "4000", confirms: "limits", changed: [loss])) == .dailyLoss(4000))
    #expect(try Self.change(Self.intent("i", confirms: "limits", changed: [cap])) == .position(1000))
    #expect(try Self.change(Self.intent("i", confirms: "limits", changed: [loss, cap])) == .other)
    #expect(try Self.change(Self.intent("i", confirms: "limits", changed: ["risk.from_a_newer_bot"])) == .other)
    #expect(try Self.change(Self.intent("i", confirms: "limits")) == .other)
    #expect(LiveLimitChange(nil) == .other)
  }

  /// Today's limits stay today's while a next day's change waits as well.
  @Test func theAmountIsOfTheDayThatIsConfirmed() throws {
    let loss = "risk.max_daily_loss_usd"
    #expect(try Self.change(Self.intent("i", confirms: "next_limits", next: "7000", changed: [loss])) == .dailyLoss(7000))
    #expect(try Self.change(Self.intent("i", loss: "4000", confirms: "limits", next: "7000", changed: [loss]))
      == .dailyLoss(4000))
  }

  @Test func theNextDayIsNamedInNewYorkTime() throws {
    let friday = try WireTime("2026-11-21T02:00:00.000Z").date
    let saturday = try WireTime("2026-11-21T09:00:00.000Z").date
    let monday = try WireTime("2026-11-23T09:00:00.000Z").date
    #expect(LiveText.nextDay(saturday, now: friday) == "tomorrow, 04:00 ET")
    #expect(LiveText.nextDay(monday, now: friday) == String(localized: LiveText.easternTime(BotRun.weekdayTime(monday))))
    #expect(LiveText.nextDay(nil, now: friday) == "the next trading day")
    #expect(String(localized: LiveText.nextTitle(monday, now: friday)).contains("next trading day"))
  }

  /// Signing in again brings a key Apple confirms only where the device can ask Apple.
  @Test func aDeviceAppleCannotConfirmIsNotSentToSignIn() async throws {
    let (live, _) = try await device(signedIn: false)
    Container.shared.deviceAttester.register { NoAttester() }
    await live.look(environment: "live", client: client(ScriptedTransport([])))
    #expect(live.failure == .signInAgain && !live.signInHelps)
  }
}

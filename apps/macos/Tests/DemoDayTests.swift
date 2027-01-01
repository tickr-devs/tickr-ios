import FactoryTesting
import Foundation
import Testing
import TickrKit
@testable import TickrScreens

/// Answers every request with an error: these tests look at where the model points and what it
/// offers to pick, never at what it reads.
private final class NoNetwork: URLProtocol {
  static func session() -> URLSession {
    let configuration = URLSessionConfiguration.ephemeral
    configuration.protocolClasses = [NoNetwork.self]
    return URLSession(configuration: configuration)
  }

  override static func canInit(with request: URLRequest) -> Bool { true }
  override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func startLoading() { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)) }
  override func stopLoading() {}
}

@MainActor
@Suite("Demo day switch (macOS)", .container)
struct DemoDayTests {
  let bot = URL(string: "http://127.0.0.1:8766")!
  let demo = DemoDay.address

  init() {
    Container.shared.urlSession.register { NoNetwork.session() }
  }

  @Test("On, the app talks to the demo day it carries; off, to the bot's address again")
  func addressSwap() {
    let model = AppModel(baseURL: bot)
    #expect(model.baseURL == bot)
    model.setDemoDay(true)
    #expect(model.baseURL == demo)
    #expect(model.address == bot)
    model.setDemoDay(false)
    #expect(model.baseURL == bot)
    #expect(model.address == bot)
  }

  @Test("The tour shows the demo day, leaves the switch alone, and the bot is back after it")
  func tour() {
    let model = AppModel(baseURL: bot)
    model.setTouring(true)
    #expect(model.baseURL == demo && model.demoDay && model.dayLocked)
    #expect(!model.demoSwitch && model.address == bot)
    model.setTouring(false)
    #expect(model.baseURL == bot && !model.demoDay)
    // With the switch on, the demo day stays after the tour.
    model.setDemoDay(true)
    model.setTouring(true)
    model.setTouring(false)
    #expect(model.baseURL == demo && model.demoSwitch)
  }

  @Test("A new bot address while the demo is on is remembered for when it is off")
  func newAddressWhileOn() throws {
    let model = AppModel(baseURL: bot, demoDay: true)
    #expect(model.baseURL == demo)
    let other = try #require(URL(string: "http://127.0.0.1:9000"))
    model.connect(to: other)
    #expect(model.address == other)
    #expect(model.baseURL == demo)
    model.setDemoDay(false)
    #expect(model.baseURL == other)
  }

  @Test("On, the day stays on the demo day: no other day can be picked")
  func dayLock() throws {
    let model = AppModel(baseURL: bot)
    let past = try WireDate("2026-11-12")
    model.selectedDay = past
    #expect(model.selectedDay == past)
    model.setDemoDay(true)
    #expect(model.dayLocked)
    #expect(model.selectedDay == nil)
    #expect(model.isLive)
    model.selectedDay = past
    #expect(model.selectedDay == nil)
    model.showPreviousDay()
    #expect(model.selectedDay == nil)
    #expect(model.previousDay == nil)
    model.setDemoDay(false)
    #expect(!model.dayLocked)
    model.selectedDay = past
    #expect(model.selectedDay == past)
  }

  @Test("Given the demo day's address (the iPad's switch or tour), the screens show the demo day")
  func demoAddressGiven() {
    let model = AppModel(baseURL: bot)
    #expect(!model.demoDay)
    model.connect(to: APIClient.Endpoint(baseURL: demo))
    #expect(model.demoDay)
    #expect(model.dayLocked)
    #expect(model.baseURL == demo)
    model.connect(to: APIClient.Endpoint(baseURL: bot))
    #expect(!model.demoDay)
    #expect(!model.dayLocked)
  }

  @Test("An account is signed in at the bot's own address and on its demo day, nowhere else")
  func accountSignedIn() throws {
    let defaults = try #require(UserDefaults(suiteName: "account-signed-in"))
    let (signIn, signedOut) = (SignInState(signedIn: true, defaults: defaults), SignInState(signedIn: false, defaults: defaults))
    #expect(AppModel(baseURL: BotAddress.url, signedIn: true).accountSignedIn(signIn))
    #expect(!AppModel(baseURL: BotAddress.url).accountSignedIn(signedOut))
    #expect(AppModel(baseURL: demo).accountSignedIn(signIn), "the iPad's demo day keeps the sign-in")
    #expect(!AppModel(baseURL: demo).accountSignedIn(signedOut))
    #expect(!AppModel(baseURL: bot, signedIn: true).accountSignedIn(signIn), "a development address has no account")
  }

  @Test("Without a sign-in the Mac has a guest, on the demo day too; its switch is kept for the next launch")
  func guest() throws {
    #expect(!AppModel(baseURL: BotAddress.url, signedIn: true).guest)
    #expect(!AppModel(baseURL: bot).guest, "a development address asks for no sign-in")
    let defaults = try #require(UserDefaults(suiteName: "guest-demo-day"))
    defaults.removePersistentDomain(forName: "guest-demo-day")
    let model = AppModel(baseURL: BotAddress.url)
    #expect(model.guest && model.needsSignIn)
    model.switchDemoDay(true, defaults)
    #expect(model.guest && model.demoDay && !model.needsSignIn)
    #expect(defaults.bool(forKey: Defaults.demoDay))
    model.switchDemoDay(false, defaults)
    #expect(model.needsSignIn && !defaults.bool(forKey: Defaults.demoDay))
  }

  @Test("The tour watches no bot for a guest, whose reads would all be refused")
  func guestTourWatchesNoBot() {
    #expect(AppModel(baseURL: BotAddress.url).botEndpoint == nil)
    #expect(AppModel(baseURL: BotAddress.url, signedIn: true).botEndpoint?.signedIn == true)
    #expect(AppModel(baseURL: bot).botEndpoint?.baseURL == bot, "a development address asks for no sign-in")
  }

  @Test("A confirmation names the bot; on the demo day the header's badge is its only demo sign")
  func confirmationNamesTheTarget() {
    #expect(BotControls.confirmation("Closes MVLD.", demo: false)
      == String(localized: L10n.Bot.confirmToBot("Closes MVLD.")))
    #expect(BotControls.confirmation("Closes MVLD.", demo: false).hasPrefix("Closes MVLD.\n\n"))
    #expect(BotControls.confirmation("Closes MVLD.", demo: true) == "Closes MVLD.")
  }
}

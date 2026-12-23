import FactoryTesting
import Foundation
import Synchronization
import Testing
@testable import TickrKit

/// The bot's onboarding routes for one account: the mark it holds, or a refusal, and what was asked.
private final class OnboardingAnswers: APITransport {
  static let seenAt = "2026-11-20T14:30:00.000Z"
  static let notServed = Data(#"{"api_version": 1, "error": "not_found", "cause": "no resource"}"#.utf8)

  private struct State {
    var seen: Bool
    var asked: [String] = []
    var held: Bool
  }

  private let state: Mutex<State>
  private let status: Int
  /// How often a held answer looks whether it may go.
  private static let heldPause = Duration.milliseconds(5)

  /// `status` other than 200 refuses every request; `held` answers wait for `release()`.
  init(seen: Bool, status: Int = 200, held: Bool = false) {
    state = Mutex(State(seen: seen, held: held))
    self.status = status
  }

  /// The held answers go out now: a slow bot by the test's word, not by a clock a busy machine outruns.
  func release() { state.withLock { $0.held = false } }

  /// "GET /account/onboarding", in the order asked.
  var asked: [String] { state.withLock { $0.asked } }

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url)
    let method = try #require(request.httpMethod)
    while state.withLock({ $0.held }) { try await Task.sleep(for: Self.heldPause) }
    let seen = state.withLock { state in
      state.asked.append("\(method) \(url.path())")
      if method == APIClient.post { state.seen = true }
      return state.seen
    }
    let mark = seen ? "\"\(Self.seenAt)\"" : "null"
    let body = status == 200 ? Data(#"{"api_version": 1, "tour_seen_at": \#(mark)}"#.utf8) : Self.notServed
    return (body, try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil)))
  }
}

/// The account a test signs in, changed by hand.
@MainActor
private final class SignedIn {
  var account: SignedInAccount

  init(_ email: String?) { account = SignedInAccount(email: email, signIn: 1) }

  func next(_ email: String?) { account = SignedInAccount(email: email, signIn: account.signIn + 1) }
}

/// The tour's mark on the account: seen on one device, it does not start on another; a bot without
/// the mark leaves the tour as it was.
@MainActor
@Suite(.container) struct TourAccountTests {
  private let bot = APIClient.Endpoint(baseURL: BotAddress.url, signedIn: true)
  private static let read = "GET /account/onboarding"
  private static let mark = "POST /account/onboarding/tour-seen"
  /// How often, and how long apart, a test looks for what it waits for.
  static let tries = 100
  static let pauseMilliseconds = 20
  /// A wait no answer of a test outlasts, and one that every held answer does.
  static let longWait = 60.0
  static let shortWait = 0.05

  private static let account = "one@example.com"
  private static let otherAccount = "two@example.com"

  private func device() throws -> UserDefaults {
    try #require(UserDefaults(suiteName: "TourAccountTests.\(UUID().uuidString)"))
  }

  private func tour(_ device: UserDefaults? = nil, email: String? = Self.account) throws -> Tour {
    Tour(enabled: true, defaults: try device ?? self.device()) { SignedInAccount(email: email, signIn: 1) }
  }

  private func serve(_ answers: OnboardingAnswers) {
    Container.shared.apiClient.register { endpoint in APIClient(baseURL: endpoint.baseURL, transport: answers) }
  }

  private func wait(until done: () -> Bool) async throws {
    for _ in 0..<Self.tries where !done() {
      try await Task.sleep(for: .milliseconds(Self.pauseMilliseconds))
    }
  }

  @Test func seenOnAnotherDeviceItDoesNotStartHere() async throws {
    serve(OnboardingAnswers(seen: true))
    let tour = try tour()
    #expect(TourAccount.screensShown(bot, tour: tour, waitSeconds: Self.longWait))
    #expect(!tour.running)
    try await wait { tour.endings == 1 }
    // What follows the tour goes on, and this device never starts it again.
    #expect(tour.endings == 1)
    #expect(tour.seen && !tour.running)
  }

  @Test func notSeenByTheAccountItStartsOnceTheMarkIsRead() async throws {
    let answers = OnboardingAnswers(seen: false)
    serve(answers)
    let tour = try tour()
    #expect(TourAccount.screensShown(bot, tour: tour, waitSeconds: Self.longWait))
    try await wait { tour.running }
    #expect(tour.running && !tour.seen)
    #expect(answers.asked == [Self.read])
  }

  @Test func aBotWithoutTheMarkShowsTheTourAsBefore() async throws {
    serve(OnboardingAnswers(seen: false, status: 404))
    let tour = try tour()
    #expect(TourAccount.screensShown(bot, tour: tour, waitSeconds: Self.longWait))
    try await wait { tour.running }
    #expect(tour.running)
  }

  @Test func aSlowAnswerDoesNotHoldTheTourAndEndsNothing() async throws {
    let answers = OnboardingAnswers(seen: true, held: true)
    serve(answers)
    let tour = try tour()
    #expect(TourAccount.screensShown(bot, tour: tour, waitSeconds: Self.shortWait))
    try await wait { tour.running }
    #expect(tour.running && answers.asked.isEmpty)
    answers.release()
    try await wait { tour.seen }
    #expect(tour.seen && tour.running)
    #expect(tour.endings == 0)
  }

  @Test func withoutAnAccountTheTourStartsAtOnce() throws {
    let answers = OnboardingAnswers(seen: true)
    serve(answers)
    let demo = APIClient.Endpoint(baseURL: DemoDay.address, signedIn: true)
    for endpoint in [nil, demo, APIClient.Endpoint(baseURL: BotAddress.url, token: "t")] {
      let tour = try tour()
      #expect(TourAccount.screensShown(endpoint, tour: tour))
      #expect(tour.running)
    }
    #expect(answers.asked.isEmpty)
  }

  @Test func theEndOfTheTourMarksTheAccountOnce() async throws {
    let answers = OnboardingAnswers(seen: false)
    serve(answers)
    let tour = try tour()
    tour.replay()
    // Interrupted or still running is not seen.
    await TourAccount.share(bot, tour: tour)
    #expect(answers.asked.isEmpty)
    tour.skip()
    await TourAccount.share(bot, tour: tour)
    await TourAccount.share(bot, tour: tour)
    #expect(answers.asked == [Self.read, Self.mark, Self.read])
  }

  @Test func theNextLaunchGivesTheAccountAMarkThatDidNotReachIt() async throws {
    let device = try device()
    let before = try tour(device)
    before.replay()
    before.skip()
    let answers = OnboardingAnswers(seen: false)
    serve(answers)
    let tour = try tour(device)
    #expect(!TourAccount.screensShown(bot, tour: tour))
    #expect(!tour.running)
    try await wait { answers.asked.count > 1 }
    #expect(answers.asked == [Self.read, Self.mark])
  }

  @Test func oneAccountsTourIsNotAnothersOnTheSameDevice() async throws {
    let device = try device()
    let first = try tour(device)
    first.replay()
    first.skip()
    #expect(first.seen)
    let answers = OnboardingAnswers(seen: false)
    serve(answers)
    let second = try tour(device, email: Self.otherAccount)
    #expect(!second.seen)
    await TourAccount.share(bot, tour: second)
    #expect(answers.asked.isEmpty)
    #expect(TourAccount.screensShown(bot, tour: second, waitSeconds: Self.longWait))
    try await wait { second.running }
    #expect(second.running)
    #expect(answers.asked == [Self.read])
  }

  @Test func aMarkWithoutAnAccountKeepsTheTourOffThisDeviceOnly() async throws {
    let device = try device()
    let before = try tour(device, email: nil)
    before.replay()
    before.skip()
    let answers = OnboardingAnswers(seen: false)
    serve(answers)
    let tour = try tour(device)
    #expect(tour.seen)
    #expect(!TourAccount.screensShown(bot, tour: tour))
    await TourAccount.share(bot, tour: tour)
    #expect(answers.asked.isEmpty)
  }

  @Test func aSignInWithoutAnEmailMarksItsAccountUntilTheSignOut() async throws {
    let answers = OnboardingAnswers(seen: false)
    serve(answers)
    let signedIn = SignedIn(nil)
    let tour = Tour(enabled: true, defaults: try device()) { signedIn.account }
    tour.replay()
    tour.skip()
    await TourAccount.share(bot, tour: tour)
    #expect(answers.asked == [Self.read, Self.mark])
    signedIn.next(nil)
    await TourAccount.share(bot, tour: tour)
    #expect(answers.asked == [Self.read, Self.mark])
  }

  @Test func anAnswerAboutTheLastAccountSaysNothingAboutTheNext() async throws {
    let answers = OnboardingAnswers(seen: true, held: true)
    serve(answers)
    let signedIn = SignedIn(Self.account)
    let tour = Tour(enabled: true, defaults: try device()) { signedIn.account }
    #expect(TourAccount.screensShown(bot, tour: tour, waitSeconds: Self.longWait))
    signedIn.next(Self.otherAccount)
    answers.release()
    try await wait { tour.running }
    #expect(answers.asked == [Self.read])
    #expect(!tour.seen && tour.endings == 0)
  }
}

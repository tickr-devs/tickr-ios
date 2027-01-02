// The apps resolve services through Factory (hmlongco/Factory). Importing TickrKit brings
// FactoryKit with it, so every target uses the same container and the same @Injected.
@_exported import FactoryKit
import Foundation

/// Services shared by the operator apps. A model asks the container for what it needs
/// (`@ObservationIgnored @Injected(\.now) private var now`, `Container.shared.apiClient(url)`)
/// instead of building it; tests replace a registration under `@Suite(.container)`.
extension Container {
  /// HTTP session of the API client. Tests register one with a stub URLProtocol.
  public var urlSession: Factory<URLSession> {
    self { .shared }
  }

  /// The Backtest's state: one for the app, so the chosen rules and days stay while other screens are
  /// open and across the two layouts of an iPad.
  @MainActor
  public var backtest: Factory<BacktestModel> {
    self { BacktestModel(width: .wide) }.singleton
  }

  /// The chat with the AI beside it, one for the app.
  @MainActor
  public var backtestChat: Factory<BacktestChat> {
    self { BacktestChat(backtest: self.backtest(), dictation: Dictation(listener: self.speech())) }.singleton
  }

  /// What writes down speech on this device; nil on a system without it.
  public var speech: Factory<(any SpeechListener)?> {
    self {
      #if canImport(Speech)
      if #available(iOS 27, macOS 27, *) { return MicrophoneListener() }
      #endif
      return nil
    }
  }

  /// Client of the bot's local API at an address; a remote address adds its bearer token. The
  /// demo day's address (`DemoDay.address`) is answered by the recording the apps carry
  /// (`demoSource`), never by the network. The bot's address before sign-in sends nothing
  /// (`SignInFirst`): every read on every screen passes here, so none reaches the bot without a token.
  public var apiClient: ParameterFactory<APIClient.Endpoint, APIClient> {
    self { endpoint in
      if DemoDay.isDemo(endpoint.baseURL) {
        return APIClient(baseURL: endpoint.baseURL, transport: self.demoSource())
      }
      if endpoint.waitsForSignIn { return APIClient(baseURL: endpoint.baseURL, transport: SignInFirst()) }
      if endpoint.signedIn {
        return APIClient(baseURL: endpoint.baseURL, session: self.botSession(), transport: self.liveSocket())
      }
      return APIClient(baseURL: endpoint.baseURL, token: endpoint.token, transport: self.urlSession())
    }
  }

  /// The signed-in device's one live socket to the bot (`LiveSocket`): every read and command of
  /// every screen goes over it, and the routes it watches are pushed, never polled. One per app
  /// run; the apps start it when they come to front, stop it when they leave, and reset it on
  /// sign-out. Tests give their own.
  public var liveSocket: Factory<LiveSocket> {
    self {
      LiveSocket(baseURL: BotAddress.url, session: self.botSession(),
        dialer: SessionDialer(session: self.urlSession()), http: self.urlSession())
    }.cached
  }

  /// Client of GET /app-support at an address: no token and no sign-in needed (the bot answers
  /// it to anyone), so a too-old build learns it before it signs in. The demo day's address is
  /// answered by its recording, which holds no such read.
  public var appSupportClient: ParameterFactory<APIClient.Endpoint, APIClient> {
    self { endpoint in
      if DemoDay.isDemo(endpoint.baseURL) {
        return APIClient(baseURL: endpoint.baseURL, transport: self.demoSource())
      }
      return APIClient(baseURL: endpoint.baseURL, transport: self.urlSession())
    }
  }

  /// Whether the bot still serves this build (`AppUpdateGate`): one per app run, so a refusal on
  /// any screen closes it for all. Tests give one without a build.
  @MainActor
  public var appUpdateGate: Factory<AppUpdateGate> {
    self { AppUpdateGate(build: .main) }.cached
  }

  /// Whether the app is in front (`AppForeground`): one per app run, so `APIClient` sends a read
  /// cut by a suspension once more on every screen as soon as the app is back.
  public var appForeground: Factory<AppForeground> {
    self { AppForeground() }.cached
  }

  /// The demo day the apps carry (`DemoDay.jsonl`, `tickr demo --record`), playing in a loop
  /// from the moment it is first asked for. One per app run, so every screen sees the same frame.
  public var demoSource: Factory<DemoSource> {
    self {
      let now = self.now()
      let recording = Result { try DemoRecording.bundled() }
        .mapError { $0 as? APIError ?? .contract(Wire.detail($0)) }
      return DemoSource(recording: recording, started: now(), now: now)
    }.cached
  }

  /// Where the sign-ins came from (`DevicePlaces`): a new one for each page that shows them, so they
  /// go with the page.
  @MainActor
  public var devicePlaces: Factory<DevicePlaces> {
    self { DevicePlaces() }
  }

  /// Holds GET /chart while the bot's market data refuses it (`MarketDataWait`): one per app run,
  /// so a refusal on any screen spares every other screen the same request. Tests get a fresh one
  /// under `@Suite(.container)`.
  public var marketDataWait: Factory<MarketDataWait> {
    self { MarketDataWait() }.cached
  }

  /// The app's command keys, one store for every model that sends commands (`CommandKeyStore`).
  /// Tests get a fresh one under `@Suite(.container)`.
  @MainActor
  public var commandKeys: Factory<CommandKeyStore> {
    self { CommandKeyStore() }.cached
  }

  /// The bot's live quotes as last read (GET /quotes): one per app run, so every screen shows the
  /// same price for one symbol at one moment. The app model reads it every second.
  @MainActor
  public var liveQuotes: Factory<LiveQuotes> {
    self { LiveQuotes() }.cached
  }

  /// Hands this device's APNs tokens to the bot (POST /push-token): one per app run, so a token
  /// is sent once whichever delegate or model reports it. Tests register one with an identity.
  @MainActor
  public var pushRegistrar: Factory<PushRegistrar> {
    self { PushRegistrar(identity: PushIdentity.of(.main, platform: .current)) }.cached
  }

  /// Where this device's bot token lives: its Keychain (`Keychain`). Tests give one in memory.
  public var keychain: Factory<Keychain> {
    self { Keychain() }
  }

  /// Makes the keys this device's sign-ins are bound to (`EnclaveKeys`). Tests give keys in memory.
  public var deviceKeys: Factory<any DeviceKeys> {
    self { EnclaveKeys() }
  }

  /// Makes and uses this device's Face ID or Touch ID keys for live trading. Tests give keys in memory.
  public var stepUpKeys: Factory<any StepUpKeys> {
    self { EnclaveStepUpKeys() }
  }

  /// Asks Apple to prove this device's step-up key (App Attest). Tests give a fixed answer.
  public var deviceAttester: Factory<any DeviceAttester> {
    self { AppleAttester() }
  }

  /// This device's sign-in with the bot (`BotSession`): one per app run, so the access token is
  /// renewed by one caller at a time. Tests give their own.
  public var botSession: Factory<BotSession> {
    self {
      BotSession(
        keychain: self.keychain(), transport: self.urlSession(), keys: self.deviceKeys(), now: self.now()
      ) { why in
        Task { @MainActor in Container.shared.signInState().end(why) }
      }
    }.cached
  }

  /// Whether the screens show the sign-in (`SignInState`): signed in when the Keychain holds the
  /// bot's pair of tokens at launch (a token the pairing left is no sign-in).
  @MainActor
  public var signInState: Factory<SignInState> {
    self {
      let keychain = self.keychain()
      return SignInState(signedIn: BotTokens.kept(in: keychain) != nil, hidden: keychain.hidesToken())
    }.cached
  }

  /// The first-run tour (`Tour`): one per app run, so the tip, the screens it opens and the
  /// targets the screens mark are the same one. Tests give their own.
  @MainActor
  public var tour: Factory<Tour> {
    self { Tour(enabled: Tour.showsOnThisRun) { Container.shared.signInState().account } }.cached
  }

  /// What is open over a screen, shared by the iPhone screens and the Mac screens (`OpenPlaces`).
  @MainActor
  public var openPlaces: Factory<OpenPlaces> {
    self { OpenPlaces() }.cached
  }

  /// The latest press the windows' notices explain: a hold held to its end that sent nothing, or a press
  /// a small card did not count.
  @MainActor
  public var holdRefusals: Factory<HoldRefusals> {
    self { HoldRefusals() }.cached
  }

  /// A new sign-in with the owner's tickr.bot account for this app (`AccountSignIn`).
  public var accountSignIn: ParameterFactory<AccountSignIn.Client, AccountSignIn> {
    self { client in
      AccountSignIn(client: client, transport: self.urlSession(), keys: self.deviceKeys(),
        stepUpKeys: self.stepUpKeys(), attester: self.deviceAttester(), now: self.now())
    }
  }

  /// Where the chart's drawings are kept on this device (`DrawingStore`). Tests give one of their own.
  @MainActor
  public var drawingStore: Factory<DrawingStore> {
    self { DrawingStore() }
  }

  /// The current moment. Tests pin it.
  public var now: Factory<@Sendable () -> Date> {
    self { { Date() } }
  }
}

extension APIClient {
  /// Where to reach the API: its address and, for the bot's address, this device's token: a fixed
  /// one (the Simulator's), or `signedIn` for the tokens of `Container.botSession`.
  public struct Endpoint: Hashable, Sendable {
    public let baseURL: URL
    public let token: String?
    public let signedIn: Bool

    public init(baseURL: URL, token: String? = nil, signedIn: Bool = false) {
      self.baseURL = baseURL
      self.token = token
      self.signedIn = signedIn
    }

    /// The bot's address with neither a sign-in nor a fixed token: nothing may be asked of it yet.
    public var waitsForSignIn: Bool { baseURL == BotAddress.url && token == nil && !signedIn }
  }
}

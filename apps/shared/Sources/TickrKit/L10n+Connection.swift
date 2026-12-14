import Foundation

/// Texts of the connection banner and empty state (ConnectionState) and the headline of a failed
/// read.
extension L10n {
  // MARK: A failed read (APIError)

  /// An answer the app cannot read (a field it does not know): the app and the bot come from
  /// different releases. Says what to do, never the field path or the contract.
  static var apiUnreadable: LocalizedStringResource {
    LocalizedStringResource("kit.api.unreadable",
      defaultValue: "the app and the bot are from different releases: install the app from the bot's release",
      bundle: bundle)
  }

  /// The bot refused this build as too old (409 `app_update_required`).
  static var apiUpdateRequired: LocalizedStringResource {
    LocalizedStringResource("kit.api.updateRequired",
      defaultValue: "This version no longer works with the bot. Update to keep trading.", bundle: bundle)
  }

  // MARK: The link to the bot (ConnectionMessage, board ConnState)

  /// Title when this device's sign-in with the bot ended.
  static func connectionSignedOutTitle(_ device: ConnectionDevice) -> LocalizedStringResource {
    switch device {
    case .iPhone: LocalizedStringResource("kit.connection.signedOutTitle.iPhone",
      defaultValue: "Signed out on this iPhone", bundle: bundle)
    case .iPad: LocalizedStringResource("kit.connection.signedOutTitle.iPad", defaultValue: "Signed out on this iPad",
      bundle: bundle)
    case .mac: LocalizedStringResource("kit.connection.signedOutTitle.mac", defaultValue: "Signed out on this Mac",
      bundle: bundle)
    }
  }
  /// The line when this device's sign-in ended.
  static var connectionSignedOutBody: LocalizedStringResource {
    LocalizedStringResource("kit.connection.signedOutBody",
      defaultValue: "Your sign-in ended. Positions keep their broker stops.", bundle: bundle)
  }
  /// Title before this device is signed in.
  static var connectionNotConfiguredTitle: LocalizedStringResource {
    LocalizedStringResource("kit.connection.notConfiguredTitle", defaultValue: "Sign in to your bot", bundle: bundle)
  }
  /// The line before this device is signed in.
  static var connectionNotConfiguredBody: LocalizedStringResource {
    LocalizedStringResource("kit.connection.notConfiguredBody",
      defaultValue: "Sign in with your tickr.bot account.", bundle: bundle)
  }
  /// Title when the API answers but the bot has written no status.
  static var connectionNoBotStatusTitle: LocalizedStringResource {
    LocalizedStringResource("kit.connection.noBotStatusTitle", defaultValue: "The bot has not reported yet", bundle: bundle)
  }
  /// The card's button that reads /status now.
  static var connectionTryNow: LocalizedStringResource {
    LocalizedStringResource("kit.connection.tryNow", defaultValue: "Try now", bundle: bundle)
  }
  /// In the Try now button while its read is on its way, beside the spinner.
  static var connectionTrying: LocalizedStringResource {
    LocalizedStringResource("kit.connection.trying", defaultValue: "Trying…", bundle: bundle)
  }
  /// The card's button that opens the sign-in.
  static var connectionSignIn: LocalizedStringResource {
    LocalizedStringResource("kit.connection.signIn", defaultValue: "Sign in", bundle: bundle)
  }
  /// A card's calm placeholder while the link to the bot is down (the connection card says why).
  static var connectionWaiting: LocalizedStringResource {
    LocalizedStringResource("kit.connection.waiting", defaultValue: "Waiting for the connection", bundle: bundle)
  }
  /// The card's footer link that opens the details.
  static var connectionDetails: LocalizedStringResource {
    LocalizedStringResource("kit.connection.details", defaultValue: "Details", bundle: bundle)
  }
  /// A device's product name in the connection words, as Apple writes it in every language.
  static func connectionProductName(_ device: ConnectionDevice) -> LocalizedStringResource {
    switch device {
    case .iPhone: LocalizedStringResource("kit.connection.product.iPhone", defaultValue: "iPhone", bundle: bundle)
    case .iPad: LocalizedStringResource("kit.connection.product.iPad", defaultValue: "iPad", bundle: bundle)
    case .mac: LocalizedStringResource("kit.connection.product.mac", defaultValue: "Mac", bundle: bundle)
    }
  }
  /// The state in a word: reads fail for less than a minute.
  // MARK: The header's state (board PSockConn, variant D)

  /// The header's title while the app reconnects by itself.
  static var connectionHeaderConnecting: LocalizedStringResource {
    LocalizedStringResource("kit.connection.header.connecting", defaultValue: "Connecting…", bundle: bundle)
  }
  /// The header's title once the bot stops answering.
  static var connectionHeaderNone: LocalizedStringResource {
    LocalizedStringResource("kit.connection.header.none", defaultValue: "No connection", bundle: bundle)
  }
  /// Under the header's title while it reconnects; argument: the last answer's time ("10:42").
  static func connectionHeaderShowing(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.header.showing", defaultValue: "showing \(time)", bundle: bundle)
  }
  /// Under the header's title once the bot stops answering; argument: the last answer's time.
  static func connectionHeaderSince(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.header.since", defaultValue: "since \(time) · Try now ›", bundle: bundle)
  }
  /// Under the header's title with no answer since the app opened.
  static var connectionHeaderTryNow: LocalizedStringResource {
    LocalizedStringResource("kit.connection.header.tryNow", defaultValue: "Try now ›", bundle: bundle)
  }
  /// The Mac's and the iPad's status line while the app reconnects by itself.
  static var connectionStatusReconnecting: LocalizedStringResource {
    LocalizedStringResource("kit.connection.status.reconnecting", defaultValue: "Reconnecting…", bundle: bundle)
  }
  /// The same once the bot stops answering; argument: the last answer's time.
  static func connectionStatusNoneSince(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.status.noneSince", defaultValue: "No connection since \(time)", bundle: bundle)
  }

  static var connectionWordReconnecting: LocalizedStringResource {
    LocalizedStringResource("kit.connection.word.reconnecting", defaultValue: "Reconnecting", bundle: bundle)
  }
  /// The state in a word: the last answer took longer than 5 s.
  static var connectionWordSlow: LocalizedStringResource {
    LocalizedStringResource("kit.connection.word.slow", defaultValue: "Slow server", bundle: bundle)
  }
  /// The state in a word: no answer for a minute or longer.
  static var connectionWordNotAnswering: LocalizedStringResource {
    LocalizedStringResource("kit.connection.word.notAnswering", defaultValue: "No answer", bundle: bundle)
  }
  /// The state in a word: this device has no network.
  static var connectionWordOffline: LocalizedStringResource {
    LocalizedStringResource("kit.connection.word.offline", defaultValue: "Offline", bundle: bundle)
  }
  /// The state in a word: the bot asked to wait (too many tries from this network).
  static var connectionWordWait: LocalizedStringResource {
    LocalizedStringResource("kit.connection.word.wait", defaultValue: "Asked to wait", bundle: bundle)
  }
  /// The state in a word: this device's sign-in ended.
  static var connectionWordSignedOut: LocalizedStringResource {
    LocalizedStringResource("kit.connection.word.signedOut", defaultValue: "Signed out", bundle: bundle)
  }
  /// The state in a word: this device is not signed in yet.
  static var connectionWordNotConfigured: LocalizedStringResource {
    LocalizedStringResource("kit.connection.word.notConfigured", defaultValue: "Not signed in", bundle: bundle)
  }
  /// The state in a word: the server answers, the bot has no status.
  static var connectionWordNoBotStatus: LocalizedStringResource {
    LocalizedStringResource("kit.connection.word.noBotStatus", defaultValue: "No bot status", bundle: bundle)
  }
  /// Title while reads fail for less than a minute.
  static var connectionReconnectingTitle: LocalizedStringResource {
    LocalizedStringResource("kit.connection.reconnectingTitle",
      defaultValue: "Reconnecting to your bot", bundle: bundle)
  }
  /// Title while the last answer took longer than 5 s.
  static var connectionSlowTitle: LocalizedStringResource {
    LocalizedStringResource("kit.connection.slowTitle", defaultValue: "Your bot’s server is slow", bundle: bundle)
  }
  /// Title after a minute or more without an answer.
  static var connectionNotAnsweringTitle: LocalizedStringResource {
    LocalizedStringResource("kit.connection.notAnsweringTitle",
      defaultValue: "Your bot’s server isn’t answering", bundle: bundle)
  }
  /// Title when this device has no network; argument: iPhone, iPad or Mac.
  static func connectionOfflineTitle(_ device: ConnectionDevice) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.offlineTitle",
      defaultValue: "Your \(device.productName) is offline", bundle: bundle)
  }
  /// Title when the bot asked to wait (a budget of tries from this network).
  static var connectionWaitTitle: LocalizedStringResource {
    LocalizedStringResource("kit.connection.waitTitle", defaultValue: "The server asked us to wait", bundle: bundle)
  }
  /// Line while reconnecting; arguments: iPhone, iPad or Mac, and the time to the next read ("4 s").
  static func connectionReconnectingLine(_ device: ConnectionDevice, _ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.reconnectingLine",
      defaultValue: "Your \(device.productName) lost the connection. Next try in \(time).", bundle: bundle)
  }
  /// Line while reconnecting, the next read on its way; argument: iPhone, iPad or Mac.
  static func connectionReconnectingNow(_ device: ConnectionDevice) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.reconnectingNow",
      defaultValue: "Your \(device.productName) lost the connection. Trying again now.", bundle: bundle)
  }
  /// Line while the server is slow; argument: the last answer's time ("9.8 s").
  static func connectionSlowLine(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.slowLine",
      defaultValue: "It answered in \(time). Data may lag a little.", bundle: bundle)
  }
  /// Line after a minute without an answer; arguments: the last answer's time ("12:23"), how long ago ("40 min"),
  /// and the reads' pace ("30 s").
  static func connectionNotAnsweringLine(_ since: String, _ ago: String, _ every: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.notAnsweringLine",
      defaultValue: "Since \(since) · \(ago). Trying every \(every).", bundle: bundle)
  }
  /// Line when no read has answered since the app opened; argument: the reads' pace ("30 s").
  static func connectionNotAnsweringNever(_ every: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.notAnsweringNever",
      defaultValue: "No answer yet. Trying every \(every).", bundle: bundle)
  }
  /// Line when an iPhone or iPad has no network.
  static var connectionOfflineLine: LocalizedStringResource {
    LocalizedStringResource("kit.connection.offlineLine", defaultValue: "Check Wi-Fi or mobile data.", bundle: bundle)
  }
  /// Line when the Mac has no network.
  static var connectionOfflineLineMac: LocalizedStringResource {
    LocalizedStringResource("kit.connection.offlineLineMac", defaultValue: "Check Wi-Fi or Ethernet.", bundle: bundle)
  }
  /// Line while the wait the bot asked for runs; argument: when it ends ("13:14").
  static func connectionWaitLine(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.waitLine",
      defaultValue: "Too many tries from this network. Next try at \(time).", bundle: bundle)
  }
  /// Line once the wait the bot asked for has ended.
  static var connectionWaitOver: LocalizedStringResource {
    LocalizedStringResource("kit.connection.waitOver",
      defaultValue: "The wait is over. Trying again now.", bundle: bundle)
  }
  /// Chain node: this device; argument: iPhone, iPad or Mac.
  static func connectionDeviceName(_ device: ConnectionDevice) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.device", defaultValue: "This \(device.productName)", bundle: bundle)
  }
  /// Chain value: this device has a network.
  static var connectionNodeOnline: LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.online", defaultValue: "Online", bundle: bundle)
  }
  /// Chain value: this device has no network.
  static var connectionNodeOffline: LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.offline", defaultValue: "Offline", bundle: bundle)
  }
  /// Chain value: the server answered slowly; argument: its time ("9.8 s").
  static func connectionNodeSlow(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.slow", defaultValue: "Slow · \(time)", bundle: bundle)
  }
  /// Chain value: the server does not answer.
  static var connectionNodeNoAnswer: LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.noAnswer", defaultValue: "No answer", bundle: bundle)
  }
  /// Chain value: the server asked to wait.
  static var connectionNodeAskedToWait: LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.askedToWait", defaultValue: "Asked to wait", bundle: bundle)
  }
  /// Chain value: the server answers.
  static var connectionNodeAnswers: LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.answers", defaultValue: "Answers", bundle: bundle)
  }
  /// Chain value: this device cannot tell.
  static var connectionNodeUnknown: LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.unknown", defaultValue: "Unknown from here", bundle: bundle)
  }
  /// Chain node: the bot.
  static var connectionNodeBot: LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.bot", defaultValue: "Bot", bundle: bundle)
  }
  /// Chain node: the broker.
  static var connectionNodeBroker: LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.broker", defaultValue: "Broker", bundle: bundle)
  }
  /// Chain value: the bot answers with its status.
  static var connectionNodeRunning: LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.running", defaultValue: "Running", bundle: bundle)
  }
  /// Chain value: the bot has written no status.
  static var connectionNodeNoStatus: LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.noStatus", defaultValue: "No status", bundle: bundle)
  }
  /// Chain value: the bot's last answer; argument: its time ("12:23").
  static func connectionNodeLastSeen(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.lastSeen", defaultValue: "Last seen \(time)", bundle: bundle)
  }
  /// Chain value: at the last answer every position had its broker stop.
  static var connectionNodeStopsInPlace: LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.stopsInPlace", defaultValue: "Stops in place", bundle: bundle)
  }
  /// Chain value: no position was open at the last answer.
  static var connectionNodeNoPositions: LocalizedStringResource {
    LocalizedStringResource("kit.connection.node.noPositions", defaultValue: "No positions", bundle: bundle)
  }
  /// Title of the card that says the trades do not depend on this app.
  static var connectionSafeTitle: LocalizedStringResource {
    LocalizedStringResource("kit.connection.safeTitle", defaultValue: "Your trades are safe", bundle: bundle)
  }
  /// The safe card's line when the last answer had every position protected (a stop verified at
  /// the broker, or one the bot watched).
  static var connectionSafeLine: LocalizedStringResource {
    LocalizedStringResource("kit.connection.safeLine",
      defaultValue: "The bot keeps running on its server without this app. Every position was under a stop.",
      bundle: bundle)
  }
  /// The safe card's line when no position was open at the last answer.
  static var connectionSafeLineFlat: LocalizedStringResource {
    LocalizedStringResource("kit.connection.safeLineFlat",
      defaultValue: "The bot keeps running on its server without this app. No positions were open at the last answer.",
      bundle: bundle)
  }
  /// Footer: failed reads since the last answer, its time and the time to the next read.
  static func connectionFooterSinceNext(_ tries: Int, _ since: String, _ next: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.footer.sinceNext",
      defaultValue: "Tries since \(since): \(tries) · next in \(next)", bundle: bundle)
  }
  /// Footer: failed reads since the last answer, and its time.
  static func connectionFooterSince(_ tries: Int, _ since: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.footer.since",
      defaultValue: "Tries since \(since): \(tries)", bundle: bundle)
  }
  /// Footer: failed reads with no answer yet, and the time to the next read.
  static func connectionFooterNext(_ tries: Int, _ next: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.footer.next",
      defaultValue: "Tries: \(tries) · next in \(next)", bundle: bundle)
  }
  /// Footer: failed reads with no answer yet.
  static func connectionFooterTries(_ tries: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.footer.tries", defaultValue: "Tries: \(tries)", bundle: bundle)
  }
  /// Try now once its read answered.
  static var connectionConnected: LocalizedStringResource {
    LocalizedStringResource("kit.connection.connected", defaultValue: "Connected", bundle: bundle)
  }
  /// The line once a Try now answered.
  static var connectionBackOnline: LocalizedStringResource {
    LocalizedStringResource("kit.connection.backOnline",
      defaultValue: "Back online · data is live again", bundle: bundle)
  }
  /// The line once a Try now got no answer; argument: the time to the next read ("30 s").
  static func connectionStillNoAnswerIn(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.stillNoAnswerIn",
      defaultValue: "Still no answer. Next automatic try in \(time).", bundle: bundle)
  }
  /// The line once a Try now got no answer, no next read known.
  static var connectionStillNoAnswer: LocalizedStringResource {
    LocalizedStringResource("kit.connection.stillNoAnswer", defaultValue: "Still no answer.", bundle: bundle)
  }
  /// Opens Settings when this device is offline.
  static var connectionOpenSettings: LocalizedStringResource {
    LocalizedStringResource("kit.connection.openSettings", defaultValue: "Open Settings", bundle: bundle)
  }
  /// Title of the Connection sheet or popover.
  static var connectionSheetTitle: LocalizedStringResource {
    LocalizedStringResource("kit.connection.sheetTitle", defaultValue: "Connection", bundle: bundle)
  }
  /// Discloses the raw failure under the sheet.
  static var connectionTechnicalDetails: LocalizedStringResource {
    LocalizedStringResource("kit.connection.technicalDetails", defaultValue: "Show technical details", bundle: bundle)
  }
  /// An answer's time; argument: seconds to a tenth ("9.8").
  static func connectionAnswerSeconds(_ seconds: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.answerSeconds", defaultValue: "\(seconds) s", bundle: bundle)
  }
  /// What the numbers carry while the link is down; argument: the last answer's time ("12:23").
  static func connectionAsOf(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.asOf", defaultValue: "as of \(time) · not live", bundle: bundle)
  }
  /// Why a Try now failed: nothing answered in its time; argument: seconds.
  static func connectionTryTimeout(_ seconds: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.tryTimeout", defaultValue: "No answer in \(seconds) s", bundle: bundle)
  }
  /// The line when the API answers but the bot has written no status.
  static var connectionNoBotStatusBody: LocalizedStringResource {
    LocalizedStringResource("kit.connection.noBotStatusBody",
      defaultValue: "The server answers, but the bot has no status yet.", bundle: bundle)
  }
  /// A countdown under a minute; argument: seconds.
  static func connectionCountdownSeconds(_ seconds: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.countdownSeconds", defaultValue: "\(seconds) s", bundle: bundle)
  }
  /// A countdown under an hour; arguments: minutes, seconds.
  static func connectionCountdownMinutes(_ minutes: Int, _ seconds: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.countdownMinutes", defaultValue: "\(minutes) min \(seconds) s", bundle: bundle)
  }
  /// A countdown of an hour or more; arguments: hours, minutes.
  static func connectionCountdownHours(_ hours: Int, _ minutes: Int) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.countdownHours", defaultValue: "\(hours) h \(minutes) min", bundle: bundle)
  }
  /// Why a read failed: this device's sign-in with the bot ended.
  static var sessionSignInAgain: LocalizedStringResource {
    LocalizedStringResource("kit.session.signInAgain", defaultValue: "this device's sign-in with the bot ended",
      bundle: bundle)
  }
  /// Why a read failed: the bot refused to check this device's sign-in again so soon.
  static var sessionTooMany: LocalizedStringResource {
    LocalizedStringResource("kit.session.tooMany", defaultValue: "Too many sign-in checks from this network",
      bundle: bundle)
  }
  /// Why a read failed: the bot could not check this device's sign-in now (a restart, a failure).
  static var sessionUnavailable: LocalizedStringResource {
    LocalizedStringResource("kit.session.unavailable", defaultValue: "the bot could not check this sign-in now",
      bundle: bundle)
  }
  /// Headline while the last read of the bot failed: plain words, the detail is in the banner.
  static var headlineNoConnection: LocalizedStringResource {
    LocalizedStringResource("kit.headline.noConnection", defaultValue: "Can't reach the bot. Entry status unknown.",
      bundle: bundle)
  }

  // MARK: Signing in (SignIn)

  /// Why a sign-in ended: tickr.bot turned the account away.
  static var signInAccountRefused: LocalizedStringResource {
    LocalizedStringResource("kit.signIn.accountRefused",
      defaultValue: "this tickr.bot account may not reach the bot", bundle: bundle)
  }
  /// Why a sign-in ended: the sheet came back with an answer that is not this sign-in's.
  static var signInBadAnswer: LocalizedStringResource {
    LocalizedStringResource("kit.signIn.badAnswer",
      defaultValue: "tickr.bot sent an answer this sign-in does not expect", bundle: bundle)
  }
  /// Why a sign-in stopped short of the bot: it used a password or an emailed code only.
  static var accountNeedsStrongFactor: LocalizedStringResource {
    LocalizedStringResource("kit.signIn.needsStrongFactor",
      defaultValue: "Reaching the bot needs your passkey or authenticator app; sign in with one of them",
      bundle: bundle)
  }
  /// Why a sign-in step failed: tickr.bot could not be reached.
  static var accountUnreachable: LocalizedStringResource {
    LocalizedStringResource("kit.signIn.unreachable",
      defaultValue: "tickr.bot cannot be reached; check the connection and try again", bundle: bundle)
  }
  /// Why an emailed code was refused for good: the third wrong try ended it.
  static var accountCodeSpent: LocalizedStringResource {
    LocalizedStringResource("kit.signIn.codeSpent",
      defaultValue: "This code can't be used any more; send a new one", bundle: bundle)
  }
}

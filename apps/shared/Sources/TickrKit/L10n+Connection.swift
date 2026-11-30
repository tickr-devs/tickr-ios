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

  // MARK: Connection card (ConnectionMessage, board ConnCard)

  /// Title when nothing answers at the bot's address; argument: its host ("api.tickr.bot").
  static func connectionNoAnswerTitle(_ host: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.noAnswerTitle", defaultValue: "Can’t reach \(host)", bundle: bundle)
  }
  /// The line when nothing answers; argument: the time to the next read ("3 s").
  static func connectionNoAnswerIn(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.noAnswerIn",
      defaultValue: "The server doesn’t answer. Trying again in \(time).", bundle: bundle)
  }
  /// The line when nothing answers and the next read is on its way.
  static var connectionNoAnswerNow: LocalizedStringResource {
    LocalizedStringResource("kit.connection.noAnswerNow",
      defaultValue: "The server doesn’t answer. Trying again now.", bundle: bundle)
  }
  /// Title when the bot asked to wait (a budget of tries from this network).
  static var connectionWaitTitle: LocalizedStringResource {
    LocalizedStringResource("kit.connection.waitTitle", defaultValue: "Too many tries from this network", bundle: bundle)
  }
  /// The line while the wait the bot asked for runs; argument: the time left ("2 min 14 s").
  static func connectionWaitIn(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.waitIn",
      defaultValue: "The server asked to wait. Trying again in \(time).", bundle: bundle)
  }
  /// The line once the wait the bot asked for has ended.
  static var connectionWaitNow: LocalizedStringResource {
    LocalizedStringResource("kit.connection.waitNow", defaultValue: "The wait is over. Trying again now.", bundle: bundle)
  }
  /// Title when this device has no network.
  static func connectionOfflineTitle(_ device: ConnectionDevice) -> LocalizedStringResource {
    switch device {
    case .iPhone: LocalizedStringResource("kit.connection.offlineTitle.iPhone", defaultValue: "No internet on this iPhone",
      bundle: bundle)
    case .iPad: LocalizedStringResource("kit.connection.offlineTitle.iPad", defaultValue: "No internet on this iPad",
      bundle: bundle)
    case .mac: LocalizedStringResource("kit.connection.offlineTitle.mac", defaultValue: "No internet on this Mac",
      bundle: bundle)
    }
  }
  /// The line when this device has no network: nothing to press.
  static var connectionOfflineBody: LocalizedStringResource {
    LocalizedStringResource("kit.connection.offlineBody",
      defaultValue: "Connects again by itself when the network is back.", bundle: bundle)
  }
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
  /// The line when the API answers but the bot has written no status.
  static var connectionNoBotStatusBody: LocalizedStringResource {
    LocalizedStringResource("kit.connection.noBotStatusBody",
      defaultValue: "the server answers, the bot has no status · entries not possible", bundle: bundle)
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
  /// Title of the details sheet or popover.
  static var connectionDetailsTitle: LocalizedStringResource {
    LocalizedStringResource("kit.connection.detailsTitle", defaultValue: "Connection details", bundle: bundle)
  }
  /// Details row: the address the app reads from.
  static var connectionAddressLabel: LocalizedStringResource {
    LocalizedStringResource("kit.connection.addressLabel", defaultValue: "Address", bundle: bundle)
  }
  /// Details row: the time of the last answered read.
  static var connectionLastAnswerLabel: LocalizedStringResource {
    LocalizedStringResource("kit.connection.lastAnswerLabel", defaultValue: "Last answer", bundle: bundle)
  }
  /// Details value: no read has answered since the app opened.
  static var connectionNoAnswerYet: LocalizedStringResource {
    LocalizedStringResource("kit.connection.noAnswerYet", defaultValue: "None yet", bundle: bundle)
  }
  /// Details row: why the reads fail, in plain words.
  static var connectionReasonLabel: LocalizedStringResource {
    LocalizedStringResource("kit.connection.reasonLabel", defaultValue: "Reason", bundle: bundle)
  }
  /// Details row: when the app reads again.
  static var connectionNextLabel: LocalizedStringResource {
    LocalizedStringResource("kit.connection.nextLabel", defaultValue: "Next try", bundle: bundle)
  }
  /// Details value: the time to the next read; argument: "2 min 14 s".
  static func connectionNextIn(_ time: String) -> LocalizedStringResource {
    LocalizedStringResource("kit.connection.nextIn", defaultValue: "in \(time)", bundle: bundle)
  }
  /// Details value: the next read is on its way.
  static var connectionNextNow: LocalizedStringResource {
    LocalizedStringResource("kit.connection.nextNow", defaultValue: "now", bundle: bundle)
  }
  /// Details row: what the bot does meanwhile.
  static var connectionBotLabel: LocalizedStringResource {
    LocalizedStringResource("kit.connection.botLabel", defaultValue: "Bot", bundle: bundle)
  }
  /// Details value: the bot does not depend on this app, and its stops are at the broker.
  static var connectionBotValue: LocalizedStringResource {
    LocalizedStringResource("kit.connection.botValue",
      defaultValue: "Runs on its server without this app; stops stay at the broker", bundle: bundle)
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

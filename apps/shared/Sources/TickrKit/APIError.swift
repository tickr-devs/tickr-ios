import Foundation

/// What a failed call to the bot's API throws, each said in the person's language.
public enum APIError: Error, LocalizedError, Equatable {
  /// The API answered with a typed refusal (error-v1); `cause` in the person's language when the
  /// bot sent a code this app knows (`ErrorV1.causeText`), else the bot's own words.
  case refused(status: Int, error: String, cause: String)
  /// The answer does not match contract v1 (not HTTP, or a refusal without an error-v1 body).
  case contract(String)
  /// An answer this app cannot read: a field missing, null, of the wrong type or with a value it
  /// does not know (`Wire.detail`). That is an app and a bot from different releases, so the
  /// person reads that, never the field path; the detail stays for tests and debugging.
  case unreadable(String)
  /// The API could not be reached.
  case unreachable(String)
  /// This device has no network (no Wi-Fi or cellular data): the request never left it.
  case offline(String)
  /// The API asked to wait `retryAfter` seconds before the next request (429 with `Retry-After`,
  /// such as `auth_rate_limited`); `cause` in the person's language (`ErrorV1.causeText`).
  case limited(cause: String, retryAfter: Int)
  /// A read the bot has no route for (404 `not_found` on a GET that names no record): a bot
  /// older than the app, or, for the demo day, a read its recording does not hold. Said in the
  /// person's language, never as "API refused (404 not_found): no resource '/movers'".
  case notServed(demo: Bool)
  /// The bot no longer serves this build (409 `app_update_required`): the app must be updated.
  case updateRequired

  public var errorDescription: String? {
    switch self {
    case .refused(let status, let error, let cause): return String(localized: L10n.apiRefused(status, error, cause))
    case .contract(let detail): return String(localized: L10n.apiContract(detail))
    case .unreadable: return String(localized: L10n.apiUnreadable)
    case .unreachable(let detail): return String(localized: L10n.apiUnreachable(detail))
    case .offline(let detail): return String(localized: L10n.apiOffline(detail))
    case .limited(let cause, _): return cause
    case .notServed(let demo): return String(localized: demo ? L10n.apiNotRecordedDemo : L10n.apiNotServed)
    case .updateRequired: return String(localized: L10n.apiUpdateRequired)
    }
  }
}

/// Any error as the apps show it: its own description in the person's language when it has
/// one (APIError, ContractError), a plain "unexpected error" otherwise; never Swift's English
/// debug form of the error.
public enum ErrorText {
  /// What a failed read shows, or nil for a cancelled one: whoever cancelled it has moved on,
  /// so it shows nothing.
  public static func describe(_ error: Error) -> String? {
    error is CancellationError ? nil : text(error)
  }

  /// Whether `error` is the link's, not the bot's answer: no network, the bot unreachable, or the
  /// live socket down or reconnecting (the app back from the background). Such a read says
  /// nothing about the document: the header's connection state speaks for the link, so a card
  /// keeps what it shows and never says the bot "could not build" it.
  public static func isLinkFailure(_ error: Error) -> Bool {
    switch error {
    case let api as APIError:
      switch api {
      case .unreachable, .offline: return true
      default: return false
      }
    case is URLError, is UnsentRequest: return true
    default: return false
    }
  }

  /// Whether what a card shows stays after a read failed with `error`: the link is down and there is
  /// something to keep. The screen dims it and the header says why. Any other failure is the bot's
  /// answer, after which an old document would read as current.
  public static func keepsShown<Document>(_ shown: Document?, after error: Error) -> Bool {
    shown != nil && isLinkFailure(error)
  }

  /// The same for a card of one day: only a document of `day`, the day that was read, stays. The clock
  /// passes midnight without a link too, and the day before must not stand under the new date.
  public static func keepsShown(_ shown: (some DayDocument)?, of day: WireDate, after error: Error) -> Bool {
    shown?.documentDay == day && isLinkFailure(error)
  }

  /// Always a sentence, for a failure the person must see even when it was cancelled (a
  /// command that may not have been sent).
  public static func text(_ error: Error) -> String {
    (error as? LocalizedError)?.errorDescription ?? String(localized: L10n.unexpectedError)
  }

  /// Why a read has nothing to show, for an empty state: a refusal's cause alone, in the
  /// person's language (`ErrorV1.causeText`), without the API's status and error code; any
  /// other error as `text` says it.
  public static func cause(_ error: Error) -> String {
    if case .refused(_, _, let cause) = error as? APIError { return cause }
    if case .limited(let cause, _) = error as? APIError { return cause }
    return text(error)
  }
}

import Foundation
import StoreKit
import TickrKit

/// Where this build was installed from, as StoreKit's signed app transaction says.
public enum UpdateChannel: Sendable, Equatable {
  case appStore
  case testFlight
  /// Built from Xcode, or a transaction that could not be read or verified: no source of
  /// updates is known.
  case unknown

  /// The channel of this run. An unverified or unavailable transaction is `unknown`, never a guess.
  static func current() async -> UpdateChannel {
    guard let result = try? await AppTransaction.shared, case .verified(let transaction) = result else {
      return .unknown
    }
    switch transaction.environment {
    case .production: return .appStore
    case .sandbox: return .testFlight
    default: return .unknown
    }
  }
}

/// A version of this app the App Store offers, and its release notes' first line.
public struct StoreRelease: Sendable, Equatable {
  public let version: String
  public let notes: String?
}

/// The App Store's record of this app (its lookup by Apple ID), read only for an App Store build
/// of a platform that has a public record. Nothing else is sent: no account, no device.
enum StoreLookup {
  /// The Apple ID of each platform's public App Store record. Empty while the apps are in
  /// internal TestFlight only: no lookup is made and no "Version X is available" ever shows.
  static let appleIDs: [PushPlatform: String] = [:]
  /// The lookup address and its query names.
  static let address = "https://itunes.apple.com/lookup"
  static let idQuery = "id"
  static let countryQuery = "country"
  /// The storefront looked up: the apps are offered in the United States only (US stocks).
  static let country = "us"
  #if os(macOS)
  /// The App Store page of an app: its scheme, host and path before the Apple ID.
  static let storePage = "macappstore://apps.apple.com/app/id"
  #else
  /// The App Store page of an app: its scheme, host and path before the Apple ID.
  static let storePage = "itms-apps://apps.apple.com/app/id"
  #endif
  /// The TestFlight app.
  static let testFlight = "itms-beta://"

  /// The lookup's answer: only the fields the app reads.
  struct Answer: Decodable {
    struct Result: Decodable {
      let version: String
      let bundleId: String
      let releaseNotes: String?
    }

    let results: [Result]
  }

  /// The newest version of `build`'s record, or nil when there is no public record, the answer
  /// names another app or cannot be read. `bundleID` is this app's.
  static func newest(of build: AppBuild, bundleID: String?) async -> StoreRelease? {
    guard let id = appleIDs[build.platform], let bundleID, var parts = URLComponents(string: address) else {
      return nil
    }
    parts.queryItems = [URLQueryItem(name: idQuery, value: id), URLQueryItem(name: countryQuery, value: country)]
    guard let url = parts.url,
      let reply = try? await Container.shared.urlSession().data(from: url),
      let answer = try? JSONDecoder().decode(Answer.self, from: reply.0),
      let record = answer.results.first, record.bundleId == bundleID
    else { return nil }
    let notes = record.releaseNotes?.split(whereSeparator: \.isNewline).first.map(String.init)
    return StoreRelease(version: record.version, notes: notes)
  }

  /// Where "Update" goes on `channel`: the App Store page, else the TestFlight app.
  static func installAddress(_ channel: UpdateChannel, platform: PushPlatform?) -> URL? {
    if channel == .appStore, let platform, let id = appleIDs[platform] { return URL(string: storePage + id) }
    return URL(string: testFlight)
  }
}

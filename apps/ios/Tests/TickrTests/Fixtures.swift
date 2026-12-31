import Foundation
import Testing
@testable import Tickr
import TickrKit

/// The repository's contract fixtures (tests/api/fixtures), read from the checkout: the tests run
/// in the Simulator, which sees the Mac's files.
let fixturesDir = URL(filePath: #filePath)
  .deletingLastPathComponent()  // TickrTests
  .deletingLastPathComponent()  // Tests
  .deletingLastPathComponent()  // ios
  .deletingLastPathComponent()  // apps
  .deletingLastPathComponent()  // repository root
  .appending(path: "tests/api/fixtures")

/// A fixture as a JSON object, to change a field before decoding.
func fixtureObject(_ name: String) throws -> [String: Any] {
  let data = try Data(contentsOf: fixturesDir.appending(path: name))
  return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
}

/// A fixture decoded with the wire decoder.
func fixture<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
  try Wire.decoder().decode(T.self, from: Data(contentsOf: fixturesDir.appending(path: name)))
}

/// A JSON object decoded with the wire decoder.
func decode<T: Decodable>(_ type: T.Type, _ object: Any) throws -> T {
  try Wire.decoder().decode(T.self, from: JSONSerialization.data(withJSONObject: object))
}

extension AppModel {
  /// A model turned to the bot at `address` that reads only when the test asks. Its own poll starts with the
  /// connection; its first answer, landing late on a busy machine, would say that a link the test has just
  /// taken down is up. Stopped before it has run once, it never reads.
  static func pointed(at address: URL) -> AppModel {
    let model = AppModel()
    model.connection = Connection(address: address)
    model.stop()
    return model
  }
}

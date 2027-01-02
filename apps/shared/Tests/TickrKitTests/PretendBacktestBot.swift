import Foundation
import Testing
@testable import TickrKit
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A bot that keeps sets of rules, finishes a run after a number of reads and names each run by its
/// rules. A test can refuse, cut or hold what the app asks of it.
actor PretendBacktestBot: APITransport {
  /// How a path fails.
  enum Fault { case refused(Int), cut }

  private(set) var asked: [String] = []
  private var sets: [[String: Any]]
  /// The rules of each run, by its key.
  private var runs: [String: Any] = [:]
  private var runningReads = 0
  private var runsWithDays = false
  private var faults: [String: Fault] = [:]
  private var refusedRules: String?
  private var held: [String: [CheckedContinuation<Void, Never>]] = [:]
  private var saves = 0
  private var availableAt: String?
  private var secondTrade = false

  init() throws { sets = try Self.json("backtest-v1.json")["sets"] as? [[String: Any]] ?? [] }

  static func json(_ name: String) throws -> [String: Any] {
    try #require(try JSONSerialization.jsonObject(with: fixture(name)) as? [String: Any])
  }

  var titles: [String] { sets.compactMap { $0["title"] as? String } }
  func asked(_ start: String) -> Int { asked.count { $0.hasPrefix(start) } }

  // MARK: What a test sets

  func refuse(_ path: String, _ status: Int = 409) { faults[path] = .refused(status) }
  func cut(_ path: String) { faults[path] = .cut }
  func mend() { faults = [:]; refusedRules = nil }
  /// Refuses the reads of the run of set `id`.
  func refuseRun(of id: String) throws { refusedRules = try key(of: #require(rules(of: id))) }
  /// Answers the next `reads` of a run "still running", with its days counted so far or none.
  func run(for reads: Int, withDays: Bool = false) { (runningReads, runsWithDays) = (reads, withDays) }
  /// What asks for `path` waits for `release`.
  func hold(_ path: String) { held[path] = [] }
  func waiting(_ path: String) -> Int { held[path]?.count ?? 0 }
  func release(_ path: String) { held.removeValue(forKey: path)?.forEach { $0.resume() } }
  func wait(until time: String) { availableAt = time }
  func tradeTwice() { secondTrade = true }

  /// Another device gives set `id` the rules of set `other`.
  func change(_ id: String, to other: String) {
    guard let place = sets.firstIndex(where: { $0["id"] as? String == id }) else { return }
    sets[place]["rules"] = rules(of: other)
    sets[place]["saved_at"] = savedNow()
  }
  /// Another device deletes set `id`.
  func drop(_ id: String) { sets.removeAll { $0["id"] as? String == id } }

  // MARK: Answers

  func response(to request: URLRequest) async throws -> (Data, URLResponse) {
    let url = try #require(request.url), method = request.httpMethod ?? "GET"
    let body = try request.httpBody.map { try JSONSerialization.jsonObject(with: $0) } as? [String: Any] ?? [:]
    asked.append("\(method) \(url.path)" + (url.query.map { "?" + $0 } ?? ""))
    if held[url.path] != nil { await withCheckedContinuation { held[url.path]?.append($0) } }
    try Task.checkCancellation()
    let (status, found) = try answer(method, url, body)
    let data = try JSONSerialization.data(withJSONObject: found)
    return (data, try #require(HTTPURLResponse(url: url, statusCode: status, httpVersion: nil,
      headerFields: ["Content-Type": "application/json"])))
  }

  private func answer(_ method: String, _ url: URL, _ body: [String: Any]) throws -> (Int, [String: Any]) {
    switch faults[url.path] {
    case .cut: throw URLError(.notConnectedToInternet)
    case .refused(let status): return Self.refusal(status)
    case nil: break
    }
    let query = Dictionary(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
      .map { ($0.name, $0.value ?? "") } ?? []) { first, _ in first }
    switch url.path {
    case "/backtest/run": return try run(method, query, body)
    case "/backtest/trades", "/backtest/day", "/backtest/stock": return (200, try read(url.path, query))
    case "/backtest/sets" where method == "DELETE": drop(query["id"] ?? "")
    case "/backtest/sets": if let refusal = save(body) { return refusal }
    default: break
    }
    var found = try Self.json("backtest-v1.json")
    found["sets"] = sets
    found["available_at"] = availableAt ?? NSNull()
    return (200, found)
  }

  private func run(_ method: String, _ query: [String: String], _ body: [String: Any]) throws -> (Int, [String: Any]) {
    let key = try method == "POST" ? key(of: #require(body["rules"])) : #require(query["key"])
    if method == "POST" { runs[key] = body["rules"] } else if key == refusedRules { return Self.refusal(409) }
    let running = runningReads > 0
    var found = try Self.json(running && !runsWithDays ? "backtest-run-v1.running.json" : "backtest-run-v1.json")
    if running { found["state"] = "running" }
    runningReads = max(runningReads - 1, 0)
    found["key"] = key
    found["rules"] = runs[key]
    found["first_day"] = body["from"] ?? query["from"]
    found["last_day"] = body["to"] ?? query["to"]
    return (method == "POST" ? 202 : 200, found)
  }

  private func read(_ path: String, _ query: [String: String]) throws -> [String: Any] {
    var found = try Self.json(path.dropFirst().replacing("/", with: "-") + "-v1.json")
    found["key"] = query["key"] ?? NSNull()
    for field in ["day", "symbol", "order"] { if let asked = query[field] { found[field] = asked } }
    if path == "/backtest/day" { found["counted"] = query["key"] != nil }
    if secondTrade, path == "/backtest/stock", let first = (found["trades"] as? [[String: Any]])?.first {
      let second = first.merging(["signal_at": "2024-01-04T14:49:00.000Z", "bought_at": "2024-01-04T14:50:00.000Z",
        "sold_at": "2024-01-04T14:55:00.000Z"]) { _, new in new }
      found["trades"] = [first, second]
    }
    return found
  }

  /// Saves, or refuses a set changed or deleted since.
  private func save(_ body: [String: Any]) -> (Int, [String: Any])? {
    let id = body["id"] as? String
    let place = sets.firstIndex { $0["id"] as? String == id }
    if id != nil, place == nil { return Self.refusal(404) }
    if let place, sets[place]["saved_at"] as? String != body["saved_at"] as? String { return Self.refusal(409) }
    let at = savedNow()
    let set: [String: Any] = ["id": id ?? "new\(saves)", "title": body["title"] ?? "", "about": body["about"] ?? "",
      "built_in": false, "from_ai": body["from_ai"] ?? false, "rules": body["rules"] ?? [], "saved_at": at]
    if let place { sets[place] = set } else { sets.append(set) }
    return nil
  }

  private func savedNow() -> String {
    saves += 1
    return "2024-01-06T00:00:\(saves + 10).000Z"
  }

  private func rules(of id: String) -> Any? { sets.first { $0["id"] as? String == id }?["rules"] }

  private func key(of rules: Any) throws -> String {
    try JSONSerialization.data(withJSONObject: rules, options: .sortedKeys)
      .reduce(UInt64(5381)) { $0 &* 33 &+ UInt64($1) }.description
  }

  private static func refusal(_ status: Int) -> (Int, [String: Any]) {
    (status, ["error": "conflict", "cause": "no", "api_version": 1])
  }
}

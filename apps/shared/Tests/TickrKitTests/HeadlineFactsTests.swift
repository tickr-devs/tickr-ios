import Foundation
import Testing
@testable import TickrKit

/// The facts beside the headline (mockup v108): the countdown to the bot's day edge and the gate badge.
@Suite struct HeadlineFactsTests {
  func at(_ text: String) throws -> Date {
    try #require(ISO8601DateFormatter().date(from: text))
  }

  /// The bot's day edge as /jobs `day_boundary` sends it.
  func boundary(_ kind: String, _ at: String) throws -> DayBoundaryV1 {
    let json = #"{"kind": "\#(kind)", "at": "\#(at)"}"#
    return try Wire.decoder().decode(DayBoundaryV1.self, from: Data(json.utf8))
  }

  @Test("Before the bot's day starts it counts to the start, in hours and minutes")
  func opensInHoursAndMinutes() throws {
    // 23:55 New York to Tuesday's 04:00 (09:00 UTC): 4 h 5 m.
    let countdown = try #require(SessionCountdown.make(
      boundary: try boundary("opens", "2026-11-17T09:00:00.000Z"), now: try at("2026-11-17T04:55:00Z")))
    #expect((countdown.kind, countdown.minutes) == (.opens, 245))
    #expect(countdown.label == "Trading starts in")
    #expect(countdown.value() == "4\u{00A0}h 5\u{00A0}m")
  }

  @Test("Inside the bot's day it counts to its end; under an hour in minutes only")
  func closesInMinutes() throws {
    // 19:18 New York to the 20:00 end (01:00 UTC).
    let countdown = try #require(SessionCountdown.make(
      boundary: try boundary("closes", "2026-11-17T01:00:00.000Z"), now: try at("2026-11-17T00:18:00Z")))
    #expect((countdown.kind, countdown.minutes) == (.closes, 42))
    #expect(countdown.label == "Trading ends in")
    #expect(countdown.value() == "42\u{00A0}m")
  }

  @Test("Part of a minute counts as a whole one, so it never shows 0 m before the moment")
  func roundsUp() throws {
    let countdown = SessionCountdown.make(
      boundary: try boundary("opens", "2026-11-16T09:00:00.000Z"), now: try at("2026-11-16T08:59:30Z"))
    #expect(countdown?.minutes == 1)
    #expect(SessionCountdown(kind: .closes, minutes: 60, at: Date()).value() == "1\u{00A0}h 0\u{00A0}m")
  }

  @Test("A start a day or more away (Friday evening to Monday) names the weekday and time")
  func weekend() throws {
    let monday = try boundary("opens", "2026-11-23T09:00:00.000Z")
    let countdown = try #require(SessionCountdown.make(boundary: monday, now: try at("2026-11-21T02:00:00Z")))
    #expect(countdown.kind == .opensOn)
    #expect(countdown.label == "Trading starts")
    #expect(countdown.value(locale: Locale(identifier: "en_US")) == "Mon 04:00")
    // Spanish: the language's own weekday abbreviation ("lun" or "lun."), then the time.
    let spanish = countdown.value(locale: Locale(identifier: "es_US"))
    #expect(spanish.lowercased().hasPrefix("lun") && spanish.hasSuffix(" 04:00"), "\(spanish)")
    // 23 h 59 m is still a countdown.
    let almost = SessionCountdown.make(boundary: monday, now: try at("2026-11-22T09:01:00Z"))
    #expect(almost?.kind == .opens)
  }

  @Test("Nothing is shown without a day edge from the bot, or once it has passed before the next read")
  func boundaries() throws {
    let end = try boundary("closes", "2026-11-17T01:00:00.000Z")
    #expect(SessionCountdown.make(boundary: end, now: try at("2026-11-17T01:00:00Z")) == nil)
    #expect(SessionCountdown.make(boundary: end, now: try at("2026-11-17T01:05:00Z")) == nil)
    #expect(SessionCountdown.make(boundary: nil, now: try at("2026-11-16T15:00:00Z")) == nil)
  }

  /// `swift test` reads the English defaults only; the Spanish texts are read from the catalog
  /// and filled in as the app fills them.
  @Test("Spanish: «El trading empieza en 9 h 25 m», «El trading termina en 42 m», and the badge's words")
  func spanish() throws {
    let url = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().appending(path: "Sources/TickrKit/Resources/Localizable.xcstrings")
    let catalog = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
    let strings = try #require(catalog["strings"] as? [String: [String: Any]])
    func spanish(_ key: String) throws -> String {
      // Only the Spanish entry is read: another language may hold plural substitutions.
      let localizations = try #require(strings[key]?["localizations"] as? [String: Any])
      let unit = try #require((localizations["es"] as? [String: Any])?["stringUnit"] as? [String: String])
      return try #require(unit["value"])
    }
    func filled(_ format: String, _ values: Int...) -> String {
      values.reduce(format) { text, value in
        guard let range = text.range(of: "%lld") else { return text }
        return text.replacingCharacters(in: range, with: String(value))
      }
    }
    #expect(try spanish("kit.countdown.opensIn") + " " + filled(try spanish("kit.countdown.hoursMinutes"), 9, 25)
      == "El trading empieza en 9\u{00A0}h 25\u{00A0}m")
    #expect(try spanish("kit.countdown.closesIn") + " " + filled(try spanish("kit.countdown.minutes"), 42)
      == "El trading termina en 42\u{00A0}m")
    #expect(try spanish("kit.countdown.opensOn") == "El trading empieza")
    // Beside a closed gate's badge, as the English "Holding 2 positions · stops verified".
    #expect(filled(try spanish("kit.headline.holding"), 2) + " · " + (try spanish("kit.headline.stopsVerified"))
      == "Posiciones: 2 · stops verificados")
    #expect(String(localized: L10n.headlineHolding(2)) + " · " + String(localized: L10n.headlineStopsVerified)
      == "Holding 2 positions · stops verified")
    #expect(try spanish("kit.entryGate.open") == "Entradas abiertas")
    #expect(try spanish("kit.entryGate.paused") == "Entradas en pausa")
    #expect(try spanish("kit.entryGate.waiting") == "Sin entradas nuevas")
    #expect(try spanish("kit.entryGate.blocked") == "Entradas bloqueadas")
  }

  // MARK: gate

  func status(_ edit: (String) -> String = { $0 }) throws -> StatusResponseV1 {
    let text = try #require(String(data: try fixture("status-response-v1.json"), encoding: .utf8))
    return try Wire.decoder().decode(StatusResponseV1.self, from: Data(edit(text).utf8))
  }

  @Test("While the bot starts there is no gate badge, the operator's pause included")
  func startingHasNoGate() throws {
    let starting = try status {
      $0.replacingOccurrences(of: "\"entry_stop\": false", with: "\"entry_stop\": true")
        .replacingOccurrences(of: "own_trade_open", with: "bot_starting")
    }
    #expect(starting.status?.entryStop == true)
    #expect(EntryGate.make(starting.status, headline: Headline.make(response: starting, readFailed: false)) == nil)
  }

  /// The fixture with its entry block replaced: `attention` true or false, or no block at all.
  func blocked(attention: Bool?) throws -> StatusResponseV1 {
    try status { text in
      guard let attention else {
        return text.replacing(/"entry_block": \{[^}]*\}\s*\}/, with: "\"entry_block\": null")
      }
      return text.replacingOccurrences(of: "\"attention\": false", with: "\"attention\": \(attention)")
    }
  }

  @Test("The gate badge says whether the bot may enter now, never only that the gate is open")
  func gate() throws {
    let open = try blocked(attention: nil)
    #expect(open.status?.entryBlock == nil)
    #expect(EntryGate.make(open.status, headline: Headline.make(response: open, readFailed: false)) == .open)
    let waiting = try blocked(attention: false)
    #expect(waiting.status?.tradingGate.open == true)
    #expect(EntryGate.make(waiting.status, headline: Headline.make(response: waiting, readFailed: false)) == .waiting)
    let refused = try blocked(attention: true)
    #expect(EntryGate.make(refused.status, headline: Headline.make(response: refused, readFailed: false)) == .blocked)
    let paused = try status { $0.replacingOccurrences(of: "\"entry_stop\": false", with: "\"entry_stop\": true") }
    #expect(EntryGate.make(paused.status, headline: Headline.make(response: paused, readFailed: false)) == .paused)
    let closed = try status { $0.replacingOccurrences(of: "\"open\": true", with: "\"open\": false") }
    #expect(closed.status?.tradingGate.open == false)
    #expect(EntryGate.make(closed.status, headline: Headline.make(response: closed, readFailed: false)) == .closed)
    #expect(EntryGate.open.title.key == "kit.entryGate.open")
    #expect(String(localized: EntryGate.paused.title) == "Entries paused")
  }

  @Test("A missing chosen broker account is an alarm that opens Settings (board PBrokerAccount)")
  func brokerAccountMissing() throws {
    let response = try status {
      $0.replacingOccurrences(of: "\"cause\": \"own_trade_open\"", with: "\"cause\": \"broker_account\"")
        .replacingOccurrences(of: "\"attention\": false", with: "\"attention\": true")
    }
    let headline = Headline.make(response: response, readFailed: false)
    #expect(headline.severity == .alarm)
    #expect(headline.choosesAccount)
    #expect(headline.text == "No broker account · entries stopped")
    #expect(!Headline.make(response: try status(), readFailed: false).choosesAccount)
  }

  /// The fixture with the gate closed by `code`, its bot silent or not.
  func keyGone(_ code: String, change: String? = nil, stale: Bool = false) throws -> StatusResponseV1 {
    let text = try #require(String(data: try fixture("status-response-v1.json"), encoding: .utf8))
    var document = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    var status = try #require(document["status"] as? [String: Any])
    status["trading_gate"] = ["open": false, "cause": code, "code": code, "params": change.map { ["change": $0] } ?? [:]]
      as [String: Any]
    document["status"] = status
    document["stale"] = stale
    return try Wire.decoder().decode(StatusResponseV1.self, from: JSONSerialization.data(withJSONObject: document))
  }

  @Test("A broker key being taken out warns, a missing one alarms, also once the bot has ended")
  func brokerKeyRemoved() throws {
    for change in ["remove_when_flat", "remove_now"] {
      let headline = Headline.make(response: try keyGone("credentials_changing", change: change), readFailed: false)
      #expect(headline.text == "Removing the key · no new trades" && headline.severity == .attention)
    }
    for stale in [false, true] {
      let headline = Headline.make(response: try keyGone("no_broker_key", stale: stale), readFailed: false,
        run: stale ? .silent(start: nil) : .running)
      #expect(headline.text == "No broker key · no new trades" && headline.severity == .alarm)
      // The positions of an old status are not said as current.
      #expect((headline.detail == nil) == stale)
    }
    let replaced = Headline.make(response: try keyGone("credentials_changing", change: "replace"), readFailed: false)
    #expect(replaced.text != "Removing the key · no new trades")
    #expect(Headline.make(response: try keyGone("no_broker_key", stale: true), readFailed: true).text
      == String(localized: L10n.headlineNoConnection))
  }

  /// The fixture with the trading gate closed in config: the bot's block and gate say so.
  func gateClosed(flat: Bool) throws -> StatusResponseV1 {
    try status {
      var text = $0.replacingOccurrences(of: "\"open\": true", with: "\"open\": false")
        .replacingOccurrences(of: "\"cause\": \"own_trade_open\"", with: "\"cause\": \"trading_gate_closed\"")
        .replacingOccurrences(of: "\"attention\": false", with: "\"attention\": true")
      if flat {
        let object = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any]
        if var object, var inner = object["status"] as? [String: Any] {
          inner["positions"] = []
          inner["position"] = NSNull()
          object["status"] = inner
          if let data = try? JSONSerialization.data(withJSONObject: object),
            let flatText = String(bytes: data, encoding: .utf8) {
            text = flatText
          }
        }
      }
      return text
    }
  }

  @Test("Gate closed in config and flat: a calm \"Entries off\" with the grey gate badge (mockup v109)")
  func gateClosedFlat() throws {
    let response = try gateClosed(flat: true)
    #expect(response.status?.positions.isEmpty == true)
    let headline = Headline.make(response: response, readFailed: false)
    #expect(headline == Headline(text: "Entries off", severity: .ok, detail: "trading gate closed in config"))
    #expect(EntryGate.make(response.status, headline: headline) == .closed)
  }

  @Test("Gate closed in config with a position open: holding wins, the grey gate badge beside it")
  func gateClosedHolding() throws {
    let response = try gateClosed(flat: false)
    #expect(response.status?.positions.isEmpty == false)
    let headline = Headline.make(response: response, readFailed: false)
    #expect(headline.text == "Holding 1 position")
    #expect(headline.detail == "stop verified")
    #expect(headline.severity == .ok)
    #expect(EntryGate.make(response.status, headline: headline) == .closed)
  }

  @Test("Beside positions nobody watches, a trusted status's own alarms and a removed key stay said")
  func addsToUnattended() throws {
    let answer = { (name: String) in
      try Wire.decoder().decode(StatusResponseV1.self, from: fixture("status-response-v1.\(name).json"))
    }
    #expect(try Headline.addsToUnattended(keyGone("no_broker_key", stale: true)))
    #expect(try Headline.addsToUnattended(keyGone("credentials_changing", change: "remove_now")))
    #expect(try Headline.addsToUnattended(answer("close-stop-unconfirmed")))
    let noAccount = try status {
      $0.replacingOccurrences(of: "\"cause\": \"own_trade_open\"", with: "\"cause\": \"broker_account\"")
    }
    #expect(Headline.addsToUnattended(noAccount))
    #expect(try !Headline.addsToUnattended(status()))
    #expect(try !Headline.addsToUnattended(answer("stale")))
    #expect(!Headline.addsToUnattended(nil))
  }

  @Test("An alarm headline hides the gate badge; without a status there is none")
  func alarmHidesGate() throws {
    let response = try status()
    #expect(EntryGate.make(response.status, headline: Headline(text: "", severity: .alarm)) == nil)
    #expect(EntryGate.make(nil, headline: Headline(text: "", severity: .ok)) == nil)
  }
}

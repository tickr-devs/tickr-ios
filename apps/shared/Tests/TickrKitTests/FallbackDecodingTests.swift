import Foundation
import Testing

@testable import TickrKit

/// A state or outcome newer than the app reads as its safe side, never fails the document.
@Suite("Fallback decoding")
struct FallbackDecodingTests {
  /// A raw value no bot sends today.
  static let newer = #""from-a-newer-bot""#

  private func decode<T: FallbackDecodable>(_ type: T.Type) throws -> T {
    try Wire.decoder().decode(T.self, from: Data(Self.newer.utf8))
  }

  @Test("Unknown values read as the safe side")
  func safeSides() throws {
    #expect(try decode(BotState.self) == .other)
    #expect(try decode(StopState.self) == .unknown)
    #expect(try decode(FlowStopState.self) == .unknown)
    #expect(try decode(StreamHealth.self) == .lost)
    #expect(try decode(CommandOutcome.self) == .refused)
    #expect(try decode(LinkState.self) == .unknown)
    #expect(try decode(SleepState.self) == .unknown)
    #expect(try decode(TrainingState.self) == .failed)
    #expect(try decode(RestartOutcome.self) == .failed)
    #expect(try decode(PreflightOutcome.self) == .failed)
    #expect(try decode(CleanVerdict.self) == .unknown)
    #expect(try decode(ReadinessState.self) == .unknown)
    #expect(try decode(SendOutcome.self) == .unknown)
    #expect(try decode(LiveActivityState.self) == .alarm)
    #expect(try decode(SilentStopsV1.self) == .noBroker)
    #expect(try decode(LabReplayState.self) == .failed)
    #expect(try decode(Admission.self) == .notEvaluated)
    #expect(try decode(StopStep.self) == .stopping)
    #expect(try decode(SymbolState.self) == .waiting)
    #expect(try decode(Verdict.self) == .other)
    #expect(try decode(WhatIfExit.self) == .other)
    #expect(try decode(AlertGroup.self) == .day)
    #expect(try decode(AlertChannelCause.self) == .other)
    #expect(try decode(LabVersionRole.self) == .candidate)
    #expect(try decode(PreflightJobName.self) == .other)
    #expect(try decode(ReadinessCode.self) == .other)
    #expect(try decode(NextSessionV1.Kind.self) == .regular)
  }

  @Test("Known values still decode as themselves")
  func knownValues() throws {
    let states = try Wire.decoder().decode([StopState].self, from: Data(#"["verified","watched"]"#.utf8))
    #expect(states == [.verified, .watched])
    #expect(try Wire.decoder().decode(BotState.self, from: Data(#""running""#.utf8)) == .running)
  }

  @Test("A whole status with a newer bot state still decodes, and never reads as running")
  func statusWithNewerBotState() throws {
    let data = try fixture("status-response-v1.json")
    let text = try #require(String(data: data, encoding: .utf8))
      .replacingOccurrences(of: #""bot_state": "running""#, with: #""bot_state": "hibernating""#)
    let response = try Wire.decoder().decode(StatusResponseV1.self, from: Data(text.utf8))
    let status = try #require(response.status)
    #expect(status.botState == .other)
    #expect(status.botState != .running)
  }

  /// The fixture `name` with each of `changes` made in its text, every one of which it must hold.
  private func document<T: Decodable>(_ type: T.Type, _ name: String, _ changes: [(String, String)]) throws -> T {
    var text = try #require(String(data: fixture(name), encoding: .utf8))
    for (old, new) in changes {
      #expect(text.contains(old), "\(name) holds no \(old)")
      text = text.replacingOccurrences(of: old, with: new)
    }
    return try Wire.decoder().decode(T.self, from: Data(text.utf8))
  }

  @Test("A flow with a newer screener, stage and agreement keeps everything else")
  func flowWithNewerValues() throws {
    let known = try Wire.decoder().decode(FlowV1.self, from: fixture("flow-v1.json"))
    let newer = try document(FlowV1.self, "flow-v1.json", [
      (#""GAINERS""#, #""HALTED""#), (#""stage": "risk""#, #""stage": "model""#),
      (#""agreement": "match""#, #""agreement": "partial""#),
    ])
    #expect(newer.chips.map(\.symbol) == known.chips.map(\.symbol))
    #expect(newer.chips.allSatisfy { !$0.sources.contains(.gainers) })
    #expect(newer.chips.map(\.ranks) == known.chips.map { $0.ranks.filter { $0.kind != .gainers } })
    #expect(newer.stages.map(\.stage) == known.stages.map(\.stage).filter { $0 != .risk })
    #expect(newer.reconcile.agreement == nil)
  }

  @Test("A symbol at a newer stage reads as standing there, in every tab of the stages it reached")
  func symbolsWithNewerStage() throws {
    let known = try Wire.decoder().decode(SymbolsV1.self, from: fixture("symbols-v1.json"))
    let newer = try document(SymbolsV1.self, "symbols-v1.json", [
      (#""stage": "strategy""#, #""stage": "model""#), (#""furthest": "strategy""#, #""furthest": "model""#),
      (#""kind": "GAINERS""#, #""kind": "HALTED""#),
    ])
    #expect(newer.rows.map(\.symbol) == known.rows.map(\.symbol))
    #expect(!newer.stages.map(\.stage).contains(.strategy))
    #expect(newer.rows.map(\.sources) == known.rows.map { $0.sources.filter { $0.kind != .gainers } })
    let row = try #require(newer.rows.first { $0.symbol == "QRST" })
    #expect(row.stage == .other)
    #expect(row.furthest == .other)
    #expect(row.reached.map(\.stage) == [.screeners, .universe, .quote, .bars])
    for (stage, shown) in [(SymbolStage.screeners, true), (.bars, true), (.strategy, false)] {
      for filter in [SymbolsFilter.all, .passed] {
        let rows = SymbolsBoard.rows(newer.rows, stage: stage, filter: filter, sort: .furthest)
        #expect(rows.contains(row) == shown, "\(stage) \(filter)")
      }
    }
    #expect(SymbolsBoard.path(row).map(\.mark) == SymbolStage.allCases.map { row.reached.map(\.stage).contains($0)
      ? .passed : .ahead })
    let dropped = String(localized: L10n.symbolsDropped(String(localized: L10n.symbolStageOther)))
    #expect(SymbolsBoard.outcome(row).badge == dropped)
    // Without a failed check the reason is a code of that newer stage.
    let coded = try document(SymbolsV1.self, "symbols-v1.json", [(#""stage": "universe""#, #""stage": "model""#)])
    let spy = try #require(coded.rows.first { $0.symbol == "SPY" })
    #expect(SymbolsBoard.reason(spy) == String(localized: L10n.reasonOther))
  }

  @Test("Notification settings with a newer channel keep the ones the app knows")
  func alertsWithNewerChannel() throws {
    let newer = try document(AlertsV1.self, "alerts-v1.json", [(#""channel": "telegram""#, #""channel": "watch""#)])
    #expect(newer.channels.map(\.channel) == [.push])
    #expect(!newer.kinds.isEmpty)
  }

  @Test("A candle in a newer part of the day keeps its prices, without the part")
  func chartWithNewerSession() throws {
    let known = try Wire.decoder().decode(ChartV1.self, from: fixture("chart-v1.json"))
    let newer = try document(ChartV1.self, "chart-v1.json", [(#""session": "pre""#, #""session": "overnight""#)])
    #expect(newer.bars.map(\.close) == known.bars.map(\.close))
    #expect(newer.bars.map(\.session) == known.bars.map { $0.session == .pre ? nil : $0.session })
  }

  @Test("A stop in a newer mode keeps its step and its command, without the mode")
  func stopWithNewerMode() throws {
    let change = [(#""mode": "close_and_stop""#, #""mode": "hand_over""#)]
    let response = try document(StatusResponseV1.self, "status-response-v1.closing.json", change)
    let progress = try #require(response.status?.stopProgress)
    #expect(progress.mode == nil)
    #expect(progress.step == .closingPositions)
    let accepted = try document(CommandAcceptedV1.self, "command-accepted-v1.stop-close-and-stop.json", change)
    #expect(accepted.command.mode == nil)
    #expect(accepted.command.kind == .stopBot)
  }

  @Test("An entry size bound by a newer limit keeps the size and the limits the app knows")
  func sizeWithNewerLimit() throws {
    let limit = #"{"limit": "%@", "limit_usd": "1000", "per_share_usd": "5", "shares": "200"}"#
    let limits = ["planned_loss", "sector_cap"].map { limit.replacingOccurrences(of: "%@", with: $0) }
    let newer = try document(WatchingV1.self, "watching-v1.json", [
      (#""binding": null"#, #""binding": "sector_cap""#),
      (#""limits": []"#, #""limits": [\#(limits.joined(separator: ","))]"#),
    ])
    let size = try #require(newer.latestSize)
    #expect(size.binding == nil)
    #expect(size.quantity.text == "200")
    #expect(size.limits.map(\.limit) == [.plannedLoss])
  }

  @Test("Jobs with a newer kind of day boundary read whole, without the countdown")
  func jobsWithNewerBoundary() throws {
    let known = try Wire.decoder().decode(JobsV1.self, from: fixture("jobs-v1.json"))
    let kind = try #require(known.dayBoundary?.kind)
    let newer = try document(JobsV1.self, "jobs-v1.json", [(#""kind": "\#(kind.rawValue)""#, #""kind": "pauses""#)])
    #expect(newer.dayBoundary == nil)
    #expect(newer.servedAt == known.servedAt)
  }

  @Test("A malformed value still fails the document: it is never taken for a newer one")
  func malformedStillFails() throws {
    #expect(throws: DecodingError.self) {
      _ = try document(FlowV1.self, "flow-v1.json", [(#""agreement": "match""#, #""agreement": 1"#)])
    }
  }
}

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
    #expect(try decode(AlertChannelCause.self) == .notConfigured)
    #expect(try decode(LabVersionRole.self) == .candidate)
    #expect(try decode(PreflightJobName.self) == .preflight)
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
    #expect(newer.stages.map(\.stage) == known.stages.map(\.stage).filter { $0 != .risk })
    #expect(newer.reconcile.agreement == nil)
  }

  @Test("A symbol at a newer stage stays on the board at the first stage")
  func symbolsWithNewerStage() throws {
    let known = try Wire.decoder().decode(SymbolsV1.self, from: fixture("symbols-v1.json"))
    let newer = try document(SymbolsV1.self, "symbols-v1.json", [(#""stage": "strategy""#, #""stage": "model""#)])
    #expect(newer.rows.map(\.symbol) == known.rows.map(\.symbol))
    #expect(!newer.stages.map(\.stage).contains(.strategy))
    #expect(newer.rows.allSatisfy { $0.stage != .strategy })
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

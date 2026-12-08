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
}

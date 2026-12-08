import Foundation
import Testing
@testable import TickrKit

@Suite struct LiveFramesTests {
  @Test func eachFrameFixtureReadsAsItsKind() throws {
    let decoder = Wire.decoder()
    let hello = try decoder.decode(LiveFrame.self, from: fixture("live-hello-v1.json"))
    let reply = try decoder.decode(LiveFrame.self, from: fixture("live-reply-v1.json"))
    let doc = try decoder.decode(LiveFrame.self, from: fixture("live-doc-v1.json"))
    let beat = try decoder.decode(LiveFrame.self, from: fixture("live-beat-v1.json"))
    guard case .hello(let h) = hello, case .reply(let r) = reply, case .doc(let d) = doc,
          case .beat(let b) = beat else {
      Issue.record("a frame read as another kind")
      return
    }
    #expect(h.protocol == 1)
    #expect(r.status == 202)
    #expect(d.watch == "pending")
    #expect(b.fresh.map(\.watch) == ["status", "flow"])
  }

  @Test func aFrameOfANewerBotIsKeptAsUnknown() throws {
    let frame = try Wire.decoder().decode(LiveFrame.self, from: Data(#"{"type":"news","x":1}"#.utf8))
    #expect(frame == .unknown("news"))
  }

  @Test func aFrameOfAnotherTypeIsRefusedByItsModel() {
    #expect(throws: DecodingError.self) {
      try Wire.decoder().decode(LiveDocV1.self, from: fixture("live-beat-v1.json"))
    }
  }

  @Test func aDocBodyReadsAsItsRouteModel() throws {
    let doc = try Wire.decoder().decode(LiveDocV1.self, from: fixture("live-doc-v1.json"))
    let pending = try Wire.decoder().decode(PendingCommandsV1.self, from: doc.body.data())
    #expect(pending.commands.map(\.kind) == [.flatten])
  }
}

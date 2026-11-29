import FactoryTesting
import Foundation
import Testing
@testable import TickrKit

/// The build every request names, GET /app-support and the gate a too-old build closes. In the
/// APIClient suite, which runs one test at a time, because they answer through `StubProtocol`.
extension APIClientTests {
  static let support = Data(#"{"min_build_ios": 12, "min_build_macos": 7, "api_version": 1}"#.utf8)
  static let tooOld = Data(#"{"error": "app_update_required", "cause": "ios build 4 is older", "api_version": 1}"#.utf8)

  @Test func headerNamesPlatformVersionAndBuild() {
    var request = URLRequest(url: URL(fileURLWithPath: "/"))
    APIClient.nameBuild(&request, AppBuild(platform: .ios, version: "1.2", build: 45))
    #expect(request.value(forHTTPHeaderField: "Tickr-App") == "ios 1.2 (45)")
    var unnamed = URLRequest(url: URL(fileURLWithPath: "/"))
    APIClient.nameBuild(&unnamed, nil)
    #expect(unnamed.value(forHTTPHeaderField: "Tickr-App") == nil)
  }

  @Test func buildIsServedFromItsPlatformsMinimum() throws {
    let support = try Wire.decoder().decode(AppSupportV1.self, from: Self.support)
    #expect(AppBuild(platform: .ios, version: "1.0", build: 11).isServed(by: support) == false)
    #expect(AppBuild(platform: .ios, version: "1.1", build: 12).isServed(by: support))
    #expect(AppBuild(platform: .macos, version: "0.1", build: 7).isServed(by: support))
    #expect(AppBuild(platform: .macos, version: "0.1", build: 6).isServed(by: support) == false)
  }

  @Test func marketingVersionsCompareNumberByNumber() {
    let build = AppBuild(platform: .ios, version: "1.9", build: 1)
    #expect(build.isOlder(than: "1.10"))
    #expect(build.isOlder(than: "2"))
    #expect(!build.isOlder(than: "1.9.0"))
    #expect(!build.isOlder(than: "1.8.9"))
    #expect(!build.isOlder(than: "1.10 beta"))
    #expect(!AppBuild(platform: .ios, version: "x", build: 1).isOlder(than: "2"))
  }

  @Test func appSupportIsAPlainGet() async throws {
    StubProtocol.answer = (200, Self.support)
    let answer = try await client.appSupport()
    #expect(answer == AppSupportV1(minBuildIos: 12, minBuildMacos: 7))
    let sent = try #require(StubProtocol.seen.first)
    #expect(sent.httpMethod == "GET")
    #expect(sent.url?.absoluteString == "http://127.0.0.1:8766/app-support")
  }

  @MainActor @Test func tooOldRefusalClosesTheGate() async throws {
    let gate = AppUpdateGate(build: AppBuild(platform: .ios, version: "1.0", build: 4))
    Container.shared.appUpdateGate.register { gate }
    StubProtocol.answer = (409, Self.tooOld)
    await #expect(throws: APIError.updateRequired) { try await client.status() }
    // The refusal reaches the gate on the main actor right after.
    for _ in 0..<100 where !gate.blocks { await Task.yield() }
    #expect(gate.blocks)
  }

  @MainActor @Test func checkOpensOrClosesTheGateAndAFailureKeepsIt() async throws {
    Container.shared.urlSession.register { StubProtocol.session() }
    let bot = APIClient.Endpoint(baseURL: try #require(URL(string: "https://api.tickr.bot")), token: "t")
    let gate = AppUpdateGate(build: AppBuild(platform: .ios, version: "1.0", build: 11))
    StubProtocol.answer = (200, Self.support)
    #expect(await gate.check(bot))
    #expect(gate.blocks)
    // No token on the read: it is answered before sign-in too.
    #expect(StubProtocol.seen.last?.value(forHTTPHeaderField: "Authorization") == nil)
    // An unreachable or refused read changes nothing.
    StubProtocol.answer = (503, Data(#"{"error":"unavailable","cause":"down","api_version":1}"#.utf8))
    #expect(await gate.check(bot) == false)
    #expect(gate.blocks)
    // The minimum lowered: the same build is served again.
    StubProtocol.answer = (200, Data(#"{"min_build_ios": 0, "min_build_macos": 0, "api_version": 1}"#.utf8))
    #expect(await gate.check(bot))
    #expect(gate.state == .served)
    #expect(await AppUpdateGate(build: nil).check(bot) == false)
  }
}

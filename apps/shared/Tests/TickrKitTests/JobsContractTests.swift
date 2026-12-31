import Foundation
import Testing
@testable import TickrKit

/// The launchd jobs screen's contract (jobs-v1), beyond the round-trip in `ContractTests`.
@Suite struct JobsContractTests {
  @Test("The next broker check is counted down to only while the bot answers and until it has passed")
  func upcomingReconcile() throws {
    let job = try Wire.decoder().decode(JobsV1.self, from: fixture("jobs-v1.json")).reconcile
    let next = try #require(job.nextAt?.date)
    #expect(job.upcoming(now: next.addingTimeInterval(-1), heard: true) == next)
    #expect(job.upcoming(now: next.addingTimeInterval(-1), heard: false) == nil)
    #expect(job.upcoming(now: next, heard: true) == nil)
  }

  @Test func nightlyFetchJob() throws {
    let jobs = try Wire.decoder().decode(JobsV1.self, from: fixture("jobs-v1.json"))
    #expect(jobs.nightlyFetch.finishedAt != nil)
    #expect(jobs.nightlyFetch.lastDay?.text == "2026-11-13")
    #expect(jobs.nightlyFetch.newSessions == 1)
    #expect(jobs.nightlyFetch.cause == nil)
    let weekend = try Wire.decoder().decode(JobsV1.self, from: fixture("jobs-v1.weekend.json"))
    #expect(weekend.nightlyFetch.lastDay == nil)
    #expect(weekend.nightlyFetch.newSessions == 0)
    #expect(weekend.nightlyFetch.cause != nil)
  }
}

/// GET /jobs `day_boundary`: the next start or end of the bot's trading day, null with its cause.
@Suite struct DayBoundaryContractTests {
  @Test func dayBoundaryDecodes() throws {
    let jobs = try Wire.decoder().decode(JobsV1.self, from: fixture("jobs-v1.json"))
    #expect(jobs.dayBoundary?.kind == .closes)
    #expect(jobs.dayBoundary?.at.text == "2026-11-17T01:00:00.000Z")
    #expect(jobs.dayBoundaryCause == nil && jobs.dayBoundaryCauseCodes.isEmpty)
  }

  @Test("An older API without day_boundary decodes it as nil")
  func olderApi() throws {
    var object = try #require(JSONSerialization.jsonObject(with: fixture("jobs-v1.json")) as? [String: Any])
    for key in ["day_boundary", "day_boundary_cause", "day_boundary_cause_codes"] { object[key] = nil }
    let jobs = try Wire.decoder().decode(JobsV1.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(jobs.dayBoundary == nil && jobs.dayBoundaryCauseCodes.isEmpty)
  }
}

/// GET /jobs `session.first_entry_at`: before the regular open when the bot trades the pre-market.
@Suite struct FirstEntryContractTests {
  @Test func firstEntryDecodes() throws {
    let jobs = try Wire.decoder().decode(JobsV1.self, from: fixture("jobs-v1.no-next-session.json"))
    let session = try #require(jobs.session)
    #expect(session.firstEntryAt?.text == "2026-12-31T09:00:00.000Z")
    #expect(session.flattenAt.date > session.regularClose.date)
    let regular = try Wire.decoder().decode(JobsV1.self, from: fixture("jobs-v1.json"))
    #expect(regular.session?.firstEntryAt?.text == "2026-11-16T14:30:00.000Z")
  }

  @Test("An older API without first_entry_at, or with null, decodes it as nil", arguments: [true, false])
  func olderApi(_ absent: Bool) throws {
    var object = try #require(JSONSerialization.jsonObject(with: fixture("jobs-v1.json")) as? [String: Any])
    var times = try #require(object["session"] as? [String: Any])
    times["first_entry_at"] = absent ? nil : NSNull()
    object["session"] = times
    let jobs = try Wire.decoder().decode(JobsV1.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(jobs.session != nil && jobs.session?.firstEntryAt == nil)
  }
}

/// GET /jobs `next_session`: the next regular open, null with its cause when the calendar cannot answer.
@Suite struct NextSessionContractTests {
  @Test func nextSessionDecodes() throws {
    let jobs = try Wire.decoder().decode(JobsV1.self, from: fixture("jobs-v1.json"))
    #expect(jobs.nextSession?.day.text == "2026-11-17")
    #expect(jobs.nextSession?.kind == .regular)
    #expect(jobs.nextSessionCause == nil)
    let refused = try Wire.decoder().decode(JobsV1.self, from: fixture("jobs-v1.no-next-session.json"))
    #expect(refused.nextSession == nil)
    #expect(refused.nextSessionCauseCodes.map(\.code) == ["calendar_not_covered"])
  }

  @Test("An older API without next_session decodes it as nil")
  func olderApi() throws {
    var object = try #require(JSONSerialization.jsonObject(with: fixture("jobs-v1.json")) as? [String: Any])
    for key in ["next_session", "next_session_cause", "next_session_cause_codes"] { object[key] = nil }
    let jobs = try Wire.decoder().decode(JobsV1.self, from: JSONSerialization.data(withJSONObject: object))
    #expect(jobs.nextSession == nil && jobs.nextSessionCauseCodes.isEmpty)
  }
}

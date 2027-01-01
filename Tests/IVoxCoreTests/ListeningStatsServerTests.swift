import Foundation
import Testing
@testable import IVoxCore

// GET /api/me/listening-stats (server/controllers/MeController.js getListeningStats)
private let statsJSON = #"""
{"totalTime": 93600, "items": {}, "days": {"2026-12-29": 1800, "2026-12-30": 3600, "2026-12-31": 600, "2026-12-20": 900},
 "dayOfWeek": {"Tuesday": 1800}, "today": 600, "recentSessions": []}
"""#

@Test func listeningStatsDecodes() async throws {
    let (base, session) = ABSMockURLProtocol.make { req in
        req.path == "/api/me/listening-stats" ? ABSMockResponse(body: Data(statsJSON.utf8)) : ABSMockResponse(status: 404)
    }
    let s = try await ABSClient(baseURL: base, token: "t", session: session).listeningStats()
    #expect(s.totalTime == 93600)
    #expect(s.today == 600)
    #expect(s.days["2026-12-30"] == 3600)
}

private let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
private let dec31 = utc.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 12))!

@Test func serverDaysGiveWeekAndStreak() {
    let days = ["2026-12-29": 1800.0, "2026-12-30": 3600, "2026-12-31": 600, "2026-12-20": 900]
    let week = ListeningStats.minutesPerDay(serverDays: days, endingOn: dec31, days: 7, calendar: utc)
    #expect(week.count == 7)
    #expect(week.suffix(3).map(\.minutes) == [30, 60, 10])
    #expect(week.prefix(4).allSatisfy { $0.minutes == 0 })
    #expect(ListeningStats.streak(serverDays: days, today: dec31, calendar: utc) == 3)
}

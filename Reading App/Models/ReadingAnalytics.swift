import Foundation
import Observation

struct ReadingSession: Identifiable, Codable, Equatable {
    let id: UUID
    let bookID: Book.ID
    let startedAt: Date
    let endedAt: Date

    init(
        id: UUID = UUID(),
        bookID: Book.ID,
        startedAt: Date,
        endedAt: Date
    ) {
        self.id = id
        self.bookID = bookID
        self.startedAt = startedAt
        self.endedAt = max(endedAt, startedAt)
    }

    var duration: TimeInterval {
        endedAt.timeIntervalSince(startedAt)
    }
}

@MainActor
@Observable
final class ReadingAnalytics {
    private(set) var sessions: [ReadingSession] = []
    private(set) var activeBookID: Book.ID?
    private(set) var activeSessionStartedAt: Date?

    private var ownerID = "signed-out"
    private var storageKey = "readingAnalytics.signed-out"

    init() {}

    func switchOwner(to ownerID: String) {
        guard self.ownerID != ownerID else { return }
        endSession()
        self.ownerID = ownerID
        storageKey = "readingAnalytics.\(ownerID)"
        load()
    }

    func enterSignedOutMode() {
        endSession()
        ownerID = "signed-out"
        storageKey = "readingAnalytics.signed-out"
        sessions = []
        activeBookID = nil
        activeSessionStartedAt = nil
    }

    func beginSession(for bookID: Book.ID, at date: Date = .now) {
        if activeBookID == bookID, activeSessionStartedAt != nil {
            return
        }

        endSession(at: date)
        activeBookID = bookID
        activeSessionStartedAt = date
    }

    func endSession(at date: Date = .now) {
        guard let bookID = activeBookID,
              let startedAt = activeSessionStartedAt else {
            return
        }

        activeBookID = nil
        activeSessionStartedAt = nil

        guard date > startedAt else { return }
        sessions.append(
            ReadingSession(
                bookID: bookID,
                startedAt: startedAt,
                endedAt: date
            )
        )
        pruneOldSessions(referenceDate: date)
        save()
    }

    func secondsRead(
        on date: Date,
        now: Date = .now,
        calendar: Calendar = .autoupdatingCurrent
    ) -> TimeInterval {
        guard let dayInterval = calendar.dateInterval(of: .day, for: date) else {
            return 0
        }

        let completedSeconds = sessions.reduce(0) { total, session in
            total + overlap(
                from: session.startedAt,
                to: session.endedAt,
                with: dayInterval
            )
        }

        guard let activeSessionStartedAt else {
            return completedSeconds
        }

        return completedSeconds + overlap(
            from: activeSessionStartedAt,
            to: now,
            with: dayInterval
        )
    }

    func minutesRead(
        on date: Date,
        now: Date = .now,
        calendar: Calendar = .autoupdatingCurrent
    ) -> Int {
        Int(secondsRead(on: date, now: now, calendar: calendar) / 60)
    }

    func currentWeek(
        now: Date = .now,
        calendar: Calendar = .autoupdatingCurrent
    ) -> [(date: Date, minutes: Int)] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else {
            return []
        }

        return (0..<7).compactMap { offset in
            guard let date = calendar.date(
                byAdding: .day,
                value: offset,
                to: week.start
            ) else {
                return nil
            }
            return (
                date,
                minutesRead(on: date, now: now, calendar: calendar)
            )
        }
    }

    func currentStreak(
        dailyGoalMinutes: Int,
        now: Date = .now,
        calendar: Calendar = .autoupdatingCurrent
    ) -> Int {
        guard dailyGoalMinutes > 0 else { return 0 }

        var date = calendar.startOfDay(for: now)
        if minutesRead(on: date, now: now, calendar: calendar) < dailyGoalMinutes {
            guard let yesterday = calendar.date(
                byAdding: .day,
                value: -1,
                to: date
            ) else {
                return 0
            }
            date = yesterday
        }

        var streak = 0
        while minutesRead(on: date, now: now, calendar: calendar) >= dailyGoalMinutes {
            streak += 1
            guard let previousDay = calendar.date(
                byAdding: .day,
                value: -1,
                to: date
            ) else {
                break
            }
            date = previousDay
        }
        return streak
    }

    func goalDaysThisWeek(
        dailyGoalMinutes: Int,
        now: Date = .now,
        calendar: Calendar = .autoupdatingCurrent
    ) -> Int {
        currentWeek(now: now, calendar: calendar)
            .filter { $0.minutes >= dailyGoalMinutes }
            .count
    }

    private func overlap(
        from start: Date,
        to end: Date,
        with interval: DateInterval
    ) -> TimeInterval {
        let overlapStart = max(start, interval.start)
        let overlapEnd = min(end, interval.end)
        return max(overlapEnd.timeIntervalSince(overlapStart), 0)
    }

    private func pruneOldSessions(
        referenceDate: Date,
        calendar: Calendar = .autoupdatingCurrent
    ) {
        guard let cutoff = calendar.date(
            byAdding: .year,
            value: -2,
            to: referenceDate
        ) else {
            return
        }
        sessions.removeAll { $0.endedAt < cutoff }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(
                [ReadingSession].self,
                from: data
              ) else {
            sessions = []
            return
        }
        sessions = decoded.sorted { $0.startedAt < $1.startedAt }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(sessions) else { return }
        UserDefaults.standard.set(data, forKey: storageKey)
    }
}

import Foundation
import FirebaseAuth
import Testing
@testable import Reading_App

@Suite("Personalized recommendations")
struct PersonalizedRecommendationTests {
    @Test("Selected onboarding interests rank matching books first")
    func matchingInterestRanksFirst() {
        let history = makeBook(
            id: "history",
            title: "A History of Europe",
            subjects: ["History"]
        )
        let mystery = makeBook(
            id: "mystery",
            title: "The Hidden Detective",
            subjects: ["Detective and mystery stories"]
        )

        let ranked = ReadingInterestPreferences.rankedBooks(
            [history, mystery],
            interests: ["mystery"]
        )

        #expect(ranked.map(\.id) == ["mystery", "history"])
    }

    @Test("Recommendation fallback preserves catalog order")
    func fallbackPreservesOrder() {
        let first = makeBook(id: "first", title: "First", subjects: [])
        let second = makeBook(id: "second", title: "Second", subjects: [])

        let ranked = ReadingInterestPreferences.rankedBooks(
            [first, second],
            interests: []
        )

        #expect(ranked.map(\.id) == ["first", "second"])
    }

    @Test("Onboarding interests persist")
    func interestsPersist() throws {
        let suiteName = "ReadingInterestTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        ReadingInterestPreferences.save(["science", "history"], defaults: defaults)

        #expect(ReadingInterestPreferences.load(defaults: defaults) == ["science", "history"])
    }

    private func makeBook(id: String, title: String, subjects: [String]) -> DiscoverBook {
        DiscoverBook(
            id: id,
            title: title,
            author: "Author",
            subjects: subjects,
            popularityScore: 0,
            coverURL: nil,
            epubURL: nil,
            previewURL: nil,
            purchaseURL: nil,
            infoURL: nil
        )
    }
}

@Suite("Reading progress")
struct ReadingProgressTests {
    @Test("PDF progress is calculated and clamped", arguments: [
        (page: 0, total: 100, expected: 0.0),
        (page: 25, total: 100, expected: 0.25),
        (page: 150, total: 100, expected: 1.0),
        (page: 10, total: 0, expected: 0.0),
    ])
    func pdfPercentage(page: Int, total: Int, expected: Double) {
        let progress = ReadingProgress(bookID: UUID(), currentPage: page)
        #expect(progress.percentage(totalPages: total) == expected)
    }

    @Test("EPUB progression takes priority and is clamped", arguments: [
        (progression: -0.2, expected: 0.0),
        (progression: 0.64, expected: 0.64),
        (progression: 1.4, expected: 1.0),
    ])
    func epubPercentage(progression: Double, expected: Double) {
        let progress = ReadingProgress(
            bookID: UUID(),
            currentPage: 1,
            totalProgression: progression
        )
        #expect(progress.percentage(totalPages: 10) == expected)
    }

    @Test("Finished state supports PDF and EPUB progress")
    func finishedState() {
        let pdf = ReadingProgress(bookID: UUID(), currentPage: 100)
        let unfinishedPDF = ReadingProgress(bookID: UUID(), currentPage: 99)
        let epub = ReadingProgress(bookID: UUID(), totalProgression: 0.999)
        let unfinishedEPUB = ReadingProgress(bookID: UUID(), totalProgression: 0.998)

        #expect(pdf.isFinished(totalPages: 100))
        #expect(!unfinishedPDF.isFinished(totalPages: 100))
        #expect(epub.isFinished(totalPages: 1))
        #expect(!unfinishedEPUB.isFinished(totalPages: 1))
    }

    @Test("Negative page values are normalized")
    func negativePageIsNormalized() {
        let progress = ReadingProgress(bookID: UUID(), currentPage: -8)
        #expect(progress.currentPage == 0)
    }
}

@Suite("In-app notifications", .serialized)
@MainActor
struct InAppNotificationStoreTests {
    @Test("Notifications persist read state and avoid duplicates")
    func persistenceAndDeduplication() throws {
        let suiteName = "InAppNotificationTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = InAppNotificationStore(defaults: defaults)
        store.switchOwner(to: "reader")
        store.add(
            sourceID: "download-book",
            title: "Book downloaded",
            message: "Ready to read.",
            kind: .download
        )
        store.add(
            sourceID: "download-book",
            title: "Duplicate",
            message: "Should not be added.",
            kind: .download
        )

        #expect(store.notifications.count == 2)
        #expect(store.notifications.filter { $0.sourceID == "download-book" }.count == 1)
        #expect(store.unreadCount == 2)

        store.markAllRead()

        let restored = InAppNotificationStore(defaults: defaults)
        restored.switchOwner(to: "reader")
        #expect(restored.notifications.count == 2)
        #expect(restored.unreadCount == 0)

        let downloadID = try #require(
            restored.notifications.first { $0.sourceID == "download-book" }?.id
        )
        restored.delete(downloadID)
        #expect(!restored.notifications.contains { $0.sourceID == "download-book" })
    }

    @Test("Notifications remain separated by account")
    func accountSeparation() {
        let suiteName = "InAppNotificationTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            Issue.record("Could not create isolated defaults")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = InAppNotificationStore(defaults: defaults)
        store.switchOwner(to: "first-reader")
        store.add(
            sourceID: "goal-day",
            title: "Daily goal reached",
            message: "Goal completed.",
            kind: .readingGoal
        )

        store.switchOwner(to: "second-reader")
        #expect(store.notifications.count == 1)
        #expect(store.notifications.first?.sourceID == "welcome")
        #expect(!store.notifications.contains { $0.sourceID == "goal-day" })

        store.switchOwner(to: "first-reader")
        #expect(store.notifications.count == 2)
        #expect(store.notifications.contains { $0.sourceID == "goal-day" })
    }
}

@Suite("Book model")
@MainActor
struct BookModelTests {
    @Test("Book always has at least one page")
    func totalPagesAreNormalized() {
        let book = Book(
            id: UUID(),
            title: "Test",
            author: "Reader",
            totalPages: 0,
            dateAdded: .now,
            format: .pdf
        )

        #expect(book.totalPages == 1)
    }

    @Test("Book survives a Codable round trip")
    func codableRoundTrip() throws {
        let original = Book(
            id: UUID(),
            title: "A Book",
            author: "An Author",
            fileName: "book.epub",
            sourceIdentifier: "catalog-id",
            totalPages: 42,
            dateAdded: Date(timeIntervalSince1970: 1_700_000_000),
            format: .epub
        )

        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(Book.self, from: data)

        #expect(decoded == original)
    }
}

@Suite("Reading session")
struct ReadingSessionTests {
    @Test("Session duration cannot be negative")
    func durationIsNonnegative() {
        let start = Date(timeIntervalSince1970: 100)
        let session = ReadingSession(
            bookID: UUID(),
            startedAt: start,
            endedAt: start.addingTimeInterval(-60)
        )

        #expect(session.endedAt == start)
        #expect(session.duration == 0)
    }
}

@Suite("Reading analytics", .serialized)
@MainActor
struct ReadingAnalyticsTests {
    @Test("Completed session contributes reading minutes")
    func completedSession() {
        let analytics = ReadingAnalytics()
        let bookID = UUID()
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let end = start.addingTimeInterval(15 * 60)

        analytics.beginSession(for: bookID, at: start)
        analytics.endSession(at: end)

        #expect(analytics.minutesRead(on: start, now: end) == 15)
        #expect(analytics.sessions.count == 1)
        #expect(analytics.activeBookID == nil)
    }

    @Test("Signing out clears active analytics")
    func signedOutModeClearsState() {
        let analytics = ReadingAnalytics()
        let start = Date(timeIntervalSince1970: 1_700_000_000)

        analytics.beginSession(for: UUID(), at: start)
        analytics.enterSignedOutMode()

        #expect(analytics.sessions.isEmpty)
        #expect(analytics.activeBookID == nil)
        #expect(analytics.activeSessionStartedAt == nil)
    }
}

@Suite("Authentication gate")
@MainActor
struct AuthenticationGateTests {
    @Test("Guest action requests authentication")
    func guestActionIsBlocked() {
        let gate = AuthenticationGate()

        gate.perform(.importDocument, isAuthenticated: false)

        #expect(gate.isShowingAuthentication)
        #expect(!gate.shouldPresentImporter)
        #expect(gate.authenticationReason == "Sign in to import documents into your library.")
    }

    @Test("Authenticated action completes immediately")
    func authenticatedActionCompletes() {
        let gate = AuthenticationGate()

        gate.perform(.createNote, isAuthenticated: true)

        #expect(!gate.isShowingAuthentication)
        #expect(gate.shouldPresentNoteComposer)
    }

    @Test("Pending action resumes after authentication")
    func pendingActionResumes() {
        let gate = AuthenticationGate()

        gate.perform(.downloadCatalogBook, isAuthenticated: false)
        gate.authenticationDidComplete()

        #expect(!gate.isShowingAuthentication)
        #expect(gate.catalogDownloadResumeToken == 1)
    }

    @Test("Signing out dismisses protected presentations")
    func signedOutModeDismissesProtectedState() {
        let gate = AuthenticationGate()
        gate.perform(.importDocument, isAuthenticated: true)
        gate.perform(.createNote, isAuthenticated: true)
        gate.perform(.editProfile, isAuthenticated: true)
        gate.perform(.syncAndBackup, isAuthenticated: true)

        gate.enterSignedOutMode()

        #expect(!gate.isShowingAuthentication)
        #expect(!gate.shouldPresentImporter)
        #expect(!gate.shouldPresentNoteComposer)
        #expect(!gate.shouldPresentProfileEditor)
        #expect(!gate.shouldPresentSyncSettings)
        #expect(gate.presentedReadingRequest == nil)
    }

    @Test("Protected settings actions request authentication")
    func protectedSettingsActionsRequestAuthentication() {
        let profileGate = AuthenticationGate()
        profileGate.perform(.editProfile, isAuthenticated: false)
        #expect(profileGate.isShowingAuthentication)
        #expect(profileGate.authenticationReason == "Sign in to edit your profile.")

        let passwordGate = AuthenticationGate()
        passwordGate.perform(.changePassword, isAuthenticated: false)
        #expect(passwordGate.isShowingAuthentication)
        #expect(passwordGate.authenticationReason == "Sign in to change your password.")

        let syncGate = AuthenticationGate()
        syncGate.perform(.syncAndBackup, isAuthenticated: false)
        #expect(syncGate.isShowingAuthentication)
        #expect(syncGate.authenticationReason == "Sign in to sync and back up your library.")
    }
}

@Suite("Authentication messages")
struct AuthenticationMessageTests {
    @Test("Firebase errors are converted to safe messages")
    func mapsFirebaseErrors() {
        let invalidEmail = NSError(
            domain: AuthErrorDomain,
            code: AuthErrorCode.invalidEmail.rawValue
        )
        let network = NSError(
            domain: AuthErrorDomain,
            code: AuthErrorCode.networkError.rawValue
        )
        let unknown = NSError(domain: "Tests", code: -1)

        #expect(AuthenticationMessage.text(for: invalidEmail) == "Enter a valid email address.")
        #expect(AuthenticationMessage.text(for: network) == "Check your internet connection and try again.")
        #expect(AuthenticationMessage.text(for: unknown) == "Something went wrong. Please try again.")
    }
}

@Suite("Home header")
@MainActor
struct HomeHeaderTests {
    @Test("Greeting follows the local hour")
    func greetingUsesCurrentHour() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))

        func date(hour: Int) throws -> Date {
            try #require(calendar.date(from: DateComponents(
                year: 2026,
                month: 1,
                day: 1,
                hour: hour
            )))
        }

        #expect(TitleView.greeting(at: try date(hour: 7), calendar: calendar) == "GOOD MORNING")
        #expect(TitleView.greeting(at: try date(hour: 14), calendar: calendar) == "GOOD AFTERNOON")
        #expect(TitleView.greeting(at: try date(hour: 21), calendar: calendar) == "GOOD EVENING")
    }

    @Test("Only the first name is displayed")
    func firstNameIsExtracted() {
        #expect(TitleView.firstName(displayName: "Khojimurod Omonkulov", email: nil) == "Khojimurod")
        #expect(TitleView.firstName(displayName: nil, email: "reader@example.com") == "reader")
    }
}

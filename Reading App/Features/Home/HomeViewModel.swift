import Foundation
import Observation

@MainActor
@Observable
final class HomeViewModel {
    private struct LibraryData: Codable {
        let books: [Book]
        let progress: [ReadingProgress]
        let notes: [BookNote]
    }

    private(set) var books: [Book] = []
    private(set) var readingProgress: [ReadingProgress] = []
    private(set) var notes: [BookNote] = []
    private(set) var isLoadingBooks = false
    private(set) var libraryErrorMessage: String?

    private let documentStore: LocalDocumentStore
    private let epubStore: LocalEPUBStore
    private let cloudService: FirebaseLibraryService
    private static let guestOwnerID = "guest"
    private var cloudUserID: String?
    private var libraryOwnerID = HomeViewModel.guestOwnerID
    private var storageKey = "readingLibraryData.guest"
    private var progressSyncTasks: [Book.ID: Task<Void, Never>] = [:]
    private var loadGeneration = 0

    init(
        documentStore: LocalDocumentStore? = nil,
        epubStore: LocalEPUBStore? = nil,
        cloudService: FirebaseLibraryService? = nil
    ) {
        self.documentStore = documentStore ?? LocalDocumentStore()
        self.epubStore = epubStore ?? LocalEPUBStore()
        self.cloudService = cloudService ?? FirebaseLibraryService()
    }

    var currentlyReading: (book: Book, progress: ReadingProgress)? {
        readingProgress
            .sorted { $0.updatedAt > $1.updatedAt }
            .compactMap { progress in
                guard let book = book(for: progress.bookID),
                      !progress.isFinished(totalPages: book.totalPages),
                      (book.format == .epub || progress.currentPage > 0) else {
                    return nil
                }
                return (book, progress)
            }
            .first
    }

    var recommendedBooks: [Book] {
        Array(books.filter { $0.format == .epub }.prefix(6))
    }

    var recentlyImportedBooks: [Book] {
        Array(
            books
                .filter { $0.format == .pdf && $0.sourceIdentifier == nil }
                .sorted { $0.dateAdded > $1.dateAdded }
                .prefix(3)
        )
    }

    var sortedNotes: [BookNote] {
        notes.sorted { $0.createdAt > $1.createdAt }
    }

    func book(for id: Book.ID) -> Book? {
        books.first { $0.id == id }
    }

    func progress(for bookID: Book.ID) -> ReadingProgress? {
        readingProgress.first { $0.bookID == bookID }
    }

    func progressValue(for book: Book) -> Double {
        progress(for: book.id)?.percentage(totalPages: book.totalPages) ?? 0
    }

    func filteredBooks(searchText: String, format: Book.Format?, finishedOnly: Bool) -> [Book] {
        books.filter { book in
            let matchesSearch = searchText.isEmpty
                || book.title.localizedStandardContains(searchText)
                || book.author.localizedStandardContains(searchText)
            let matchesFormat = format == nil || book.format == format
            let matchesFinished = !finishedOnly
                || progress(for: book.id)?.isFinished(totalPages: book.totalPages) == true
            return matchesSearch && matchesFormat && matchesFinished
        }
    }

    func filteredNotes(searchText: String, kind: BookNote.Kind?) -> [BookNote] {
        sortedNotes.filter { note in
            let book = book(for: note.bookID)
            let matchesSearch = searchText.isEmpty
                || note.text.localizedStandardContains(searchText)
                || book?.title.localizedStandardContains(searchText) == true
            let matchesKind = kind == nil || note.kind == kind
            return matchesSearch && matchesKind
        }
    }

    func loadUserLibrary(userID: String) async {
        cancelPendingSync()
        loadGeneration += 1
        let generation = loadGeneration

        isLoadingBooks = true
        libraryErrorMessage = nil
        cloudUserID = userID
        libraryOwnerID = userID
        storageKey = "readingLibraryData.\(userID)"

        if !load() {
            books = []
            readingProgress = []
            notes = []
        }

        do {
            async let fetchedBooks = cloudService.fetchBooks(userID: userID)
            async let fetchedProgress = cloudService.fetchProgress(userID: userID)
            async let fetchedNotes = cloudService.fetchNotes(userID: userID)

            let (cloudBooks, cloudProgress, cloudNotes) = try await (
                fetchedBooks,
                fetchedProgress,
                fetchedNotes
            )
            try ensureActiveLoad(generation: generation, userID: userID)

            try await mergeBooks(cloudBooks, userID: userID, generation: generation)
            try ensureActiveLoad(generation: generation, userID: userID)
            try await mergeProgress(cloudProgress, userID: userID, generation: generation)
            try ensureActiveLoad(generation: generation, userID: userID)
            try await mergeNotes(cloudNotes, userID: userID, generation: generation)
            try ensureActiveLoad(generation: generation, userID: userID)
            save()
        } catch is CancellationError {
            return
        } catch {
            guard generation == loadGeneration, cloudUserID == userID else { return }
            libraryErrorMessage = "Cloud sync could not finish. Your on-device library is still available. \(error.localizedDescription)"
        }

        guard generation == loadGeneration, cloudUserID == userID else { return }
        isLoadingBooks = false
    }

    func enterSignedOutMode() {
        cancelPendingSync()
        loadGeneration += 1
        cloudUserID = nil
        libraryOwnerID = Self.guestOwnerID
        storageKey = "readingLibraryData.guest"
        books = []
        readingProgress = []
        notes = []
        libraryErrorMessage = nil
        isLoadingBooks = false
    }

    func importDocument(_ document: Book, fileURL: URL) async throws {
        libraryErrorMessage = nil
        var localDocument: Book?

        do {
            let importedDocument = try documentStore.importDocument(
                document,
                from: fileURL,
                userID: libraryOwnerID
            )
            localDocument = importedDocument
            var savedDocument = importedDocument

            if let cloudUserID {
                let localURL = try documentStore.fileURL(
                    for: importedDocument,
                    userID: libraryOwnerID
                )
                let cloudDocument = try await cloudService.saveDocument(
                    importedDocument,
                    fileURL: localURL,
                    userID: cloudUserID
                )
                savedDocument = cloudDocument
                savedDocument.localRelativePath = importedDocument.localRelativePath
            }

            books.removeAll { $0.id == savedDocument.id }
            books.append(savedDocument)
            save()
        } catch {
            if let localDocument {
                try? documentStore.deleteDocument(localDocument, userID: libraryOwnerID)
            }
            libraryErrorMessage = "Could not import this PDF. \(error.localizedDescription)"
            throw error
        }
    }

    func containsCatalogBook(_ catalogID: String) -> Bool {
        books.contains { $0.sourceIdentifier == catalogID }
    }

    func catalogBook(for catalogID: String) -> Book? {
        books.first { $0.sourceIdentifier == catalogID }
    }

    func addDownloadedEPUB(
        _ catalogBook: DiscoverBook,
        temporaryURL: URL
    ) async throws -> Book {
        if let existingBook = self.catalogBook(for: catalogBook.id) {
            return existingBook
        }

        let book = Book(
            id: UUID(),
            title: catalogBook.title,
            author: catalogBook.author,
            fileName: "\(UUID().uuidString).epub",
            downloadURL: catalogBook.epubURL,
            coverURL: catalogBook.coverURL,
            sourceIdentifier: catalogBook.id,
            totalPages: 1,
            dateAdded: .now,
            format: .epub
        )
        let savedBook = try epubStore.save(
            book,
            from: temporaryURL,
            userID: libraryOwnerID
        )
        books.append(savedBook)
        let initialProgress = ReadingProgress(
            bookID: savedBook.id,
            totalProgression: 0
        )
        readingProgress.append(initialProgress)
        save()
        scheduleProgressSync(initialProgress)

        if let cloudUserID {
            do {
                try await cloudService.saveDocumentMetadata(savedBook, userID: cloudUserID)
            } catch {
                libraryErrorMessage = "The EPUB was downloaded, but its library record could not sync. \(error.localizedDescription)"
            }
        }
        return savedBook
    }

    func documentURL(for book: Book) async throws -> URL {
        if book.localRelativePath != nil {
            if book.format == .epub,
               let localURL = try? epubStore.fileURL(for: book, userID: libraryOwnerID) {
                return localURL
            }
            if book.format == .pdf,
               let localURL = try? documentStore.fileURL(for: book, userID: libraryOwnerID) {
                return localURL
            }
        }

        if book.format == .epub, let downloadURL = book.downloadURL {
            let (data, response) = try await URLSession.shared.data(from: downloadURL)
            guard let httpResponse = response as? HTTPURLResponse,
                  200..<300 ~= httpResponse.statusCode else {
                throw LocalEPUBStore.StoreError.downloadFailed
            }
            guard data.count >= 2, data[data.startIndex] == 0x50,
                  data[data.index(after: data.startIndex)] == 0x4B else {
                throw LocalEPUBStore.StoreError.invalidFile
            }
            let temporaryURL = FileManager.default.temporaryDirectory
                .appending(path: UUID().uuidString)
                .appendingPathExtension("epub")
            try data.write(to: temporaryURL, options: .atomic)
            defer { try? FileManager.default.removeItem(at: temporaryURL) }
            let localBook = try epubStore.save(
                book,
                from: temporaryURL,
                userID: libraryOwnerID
            )
            if let index = books.firstIndex(where: { $0.id == book.id }) {
                books[index] = localBook
                save()
            }
            return try epubStore.fileURL(for: localBook, userID: libraryOwnerID)
        }

        guard cloudUserID != nil else {
            throw LocalDocumentStore.StoreError.fileUnavailable
        }
        let temporaryURL = try await cloudService.downloadDocument(book)
        defer { try? FileManager.default.removeItem(at: temporaryURL) }

        let localDocument = try documentStore.importDocument(
            book,
            from: temporaryURL,
            userID: libraryOwnerID
        )

        if let index = books.firstIndex(where: { $0.id == book.id }) {
            books[index] = localDocument
            save()
        }

        return try documentStore.fileURL(for: localDocument, userID: libraryOwnerID)
    }

    func addNote(_ note: BookNote) {
        notes.append(note)
        save()

        guard let cloudUserID else { return }
        Task {
            do {
                try await cloudService.saveNote(note, userID: cloudUserID)
            } catch {
                libraryErrorMessage = "The note was saved on this device but could not sync. \(error.localizedDescription)"
            }
        }
    }

    func deleteNote(_ note: BookNote) {
        guard let cloudUserID else {
            removeLocalNote(note)
            return
        }

        Task {
            do {
                try await cloudService.deleteNote(note, userID: cloudUserID)
                guard self.cloudUserID == cloudUserID else { return }
                removeLocalNote(note)
            } catch {
                guard self.cloudUserID == cloudUserID else { return }
                libraryErrorMessage = "This saved item could not be deleted from the cloud, so it remains in your library. \(error.localizedDescription)"
            }
        }
    }

    func deleteDocument(_ book: Book) {
        let ownerID = libraryOwnerID

        guard let cloudUserID else {
            do {
                try removeLocalFile(for: book, ownerID: ownerID)
                removeLocalRecord(for: book)
            } catch {
                libraryErrorMessage = "Could not delete this book. \(error.localizedDescription)"
            }
            return
        }

        Task {
            do {
                try await cloudService.deleteDocument(book, userID: cloudUserID)
                guard self.cloudUserID == cloudUserID,
                      libraryOwnerID == ownerID else { return }

                do {
                    try removeLocalFile(for: book, ownerID: ownerID)
                } catch {
                    libraryErrorMessage = "The cloud copy was deleted, but the local file could not be cleaned up. \(error.localizedDescription)"
                }
                removeLocalRecord(for: book)
            } catch {
                guard self.cloudUserID == cloudUserID else { return }
                libraryErrorMessage = "This book could not be deleted from the cloud, so it remains in your library. \(error.localizedDescription)"
            }
        }
    }

    func updateTotalPages(for bookID: Book.ID, totalPages: Int) {
        guard
            totalPages > 0,
            let index = books.firstIndex(where: { $0.id == bookID }),
            books[index].totalPages != totalPages
        else {
            return
        }

        books[index].totalPages = totalPages
        let updatedBook = books[index]
        save()

        guard let cloudUserID else { return }
        Task {
            try? await cloudService.saveDocumentMetadata(updatedBook, userID: cloudUserID)
        }
    }

    func updateProgress(for bookID: Book.ID, currentPage: Int) {
        let savedProgress: ReadingProgress

        if let index = readingProgress.firstIndex(where: { $0.bookID == bookID }) {
            readingProgress[index].currentPage = max(currentPage, 0)
            readingProgress[index].updatedAt = .now
            savedProgress = readingProgress[index]
        } else {
            let progress = ReadingProgress(bookID: bookID, currentPage: currentPage)
            readingProgress.append(progress)
            savedProgress = progress
        }

        save()
        scheduleProgressSync(savedProgress)
    }

    func updateEPUBProgress(
        for bookID: Book.ID,
        locatorJSON: String,
        chapterTitle: String?,
        totalProgression: Double?
    ) {
        let savedProgress: ReadingProgress
        if let index = readingProgress.firstIndex(where: { $0.bookID == bookID }) {
            readingProgress[index].locatorJSON = locatorJSON
            readingProgress[index].chapterTitle = chapterTitle
            readingProgress[index].totalProgression = totalProgression
            readingProgress[index].currentPage = max(Int((totalProgression ?? 0) * 100), 1)
            readingProgress[index].updatedAt = .now
            savedProgress = readingProgress[index]
        } else {
            let progress = ReadingProgress(
                bookID: bookID,
                currentPage: max(Int((totalProgression ?? 0) * 100), 1),
                locatorJSON: locatorJSON,
                chapterTitle: chapterTitle,
                totalProgression: totalProgression
            )
            readingProgress.append(progress)
            savedProgress = progress
        }
        save()
        scheduleProgressSync(savedProgress)
    }

    func deleteCloudAccountData(userID: String) async throws {
        guard cloudUserID == userID else {
            throw CancellationError()
        }
        try await cloudService.deleteAccountData(userID: userID)
    }

    func removeLocalAccountData(userID: String) {
        cancelPendingSync()
        let localBooks = books

        for book in localBooks {
            try? removeLocalFile(for: book, ownerID: userID)
        }

        UserDefaults.standard.removeObject(forKey: "readingLibraryData.\(userID)")
        UserDefaults.standard.removeObject(forKey: "readingAnalytics.\(userID)")
        enterSignedOutMode()
    }

    func clearLibraryError() {
        libraryErrorMessage = nil
    }

    private func mergeBooks(
        _ cloudBooks: [Book],
        userID: String,
        generation: Int
    ) async throws {
        try ensureActiveLoad(generation: generation, userID: userID)
        let localBooks = books
        var localByID = Dictionary(uniqueKeysWithValues: localBooks.map { ($0.id, $0) })
        let cloudIDs = Set(cloudBooks.map(\.id))

        for localBook in localBooks where !cloudIDs.contains(localBook.id) && localBook.format == .pdf {
            try ensureActiveLoad(generation: generation, userID: userID)
            guard
                localBook.localRelativePath != nil,
                let localURL = try? documentStore.fileURL(for: localBook, userID: userID)
            else {
                continue
            }

            let uploadedBook = try await cloudService.saveDocument(
                localBook,
                fileURL: localURL,
                userID: userID
            )
            try ensureActiveLoad(generation: generation, userID: userID)
            var mergedBook = uploadedBook
            mergedBook.localRelativePath = localBook.localRelativePath
            localByID[localBook.id] = mergedBook
        }

        for cloudBook in cloudBooks {
            var mergedBook = cloudBook
            if let localBook = localByID[cloudBook.id],
               localBook.localRelativePath != nil {
                let localFileExists: Bool
                if localBook.format == .epub {
                    localFileExists = (try? epubStore.fileURL(for: localBook, userID: userID)) != nil
                } else {
                    localFileExists = (try? documentStore.fileURL(for: localBook, userID: userID)) != nil
                }
                if localFileExists {
                    mergedBook.localRelativePath = localBook.localRelativePath
                }
            }
            localByID[cloudBook.id] = mergedBook
        }

        try ensureActiveLoad(generation: generation, userID: userID)
        books = localByID.values.sorted { $0.dateAdded > $1.dateAdded }
    }

    private func mergeProgress(
        _ cloudProgress: [ReadingProgress],
        userID: String,
        generation: Int
    ) async throws {
        try ensureActiveLoad(generation: generation, userID: userID)
        let localProgressSnapshot = readingProgress
        let validBookIDs = Set(books.map(\.id))
        var merged = Dictionary(
            uniqueKeysWithValues: cloudProgress
                .filter { validBookIDs.contains($0.bookID) }
                .map { ($0.bookID, $0) }
        )

        for localProgress in localProgressSnapshot where validBookIDs.contains(localProgress.bookID) {
            try ensureActiveLoad(generation: generation, userID: userID)
            if let remoteProgress = merged[localProgress.bookID] {
                if localProgress.updatedAt > remoteProgress.updatedAt {
                    merged[localProgress.bookID] = localProgress
                    try? await cloudService.saveProgress(localProgress, userID: userID)
                }
            } else {
                merged[localProgress.bookID] = localProgress
                try? await cloudService.saveProgress(localProgress, userID: userID)
            }
        }

        try ensureActiveLoad(generation: generation, userID: userID)
        readingProgress = Array(merged.values)
    }

    private func mergeNotes(
        _ cloudNotes: [BookNote],
        userID: String,
        generation: Int
    ) async throws {
        try ensureActiveLoad(generation: generation, userID: userID)
        let localNotesSnapshot = notes
        let validBookIDs = Set(books.map(\.id))
        var merged = Dictionary(
            uniqueKeysWithValues: cloudNotes
                .filter { validBookIDs.contains($0.bookID) }
                .map { ($0.id, $0) }
        )

        for localNote in localNotesSnapshot where validBookIDs.contains(localNote.bookID) {
            try ensureActiveLoad(generation: generation, userID: userID)
            if merged[localNote.id] == nil {
                merged[localNote.id] = localNote
                try? await cloudService.saveNote(localNote, userID: userID)
            }
        }

        try ensureActiveLoad(generation: generation, userID: userID)
        notes = Array(merged.values)
    }

    private func ensureActiveLoad(generation: Int, userID: String) throws {
        guard !Task.isCancelled,
              generation == loadGeneration,
              cloudUserID == userID,
              libraryOwnerID == userID else {
            throw CancellationError()
        }
    }

    private func removeLocalNote(_ note: BookNote) {
        notes.removeAll { $0.id == note.id }
        save()
    }

    private func removeLocalFile(for book: Book, ownerID: String) throws {
        guard book.localRelativePath != nil else { return }

        if book.format == .pdf {
            try documentStore.deleteDocument(book, userID: ownerID)
        } else if book.format == .epub {
            let url = try epubStore.fileURL(for: book, userID: ownerID)
            try FileManager.default.removeItem(at: url.deletingLastPathComponent())
        }
    }

    private func removeLocalRecord(for book: Book) {
        books.removeAll { $0.id == book.id }
        readingProgress.removeAll { $0.bookID == book.id }
        notes.removeAll { $0.bookID == book.id }
        save()
    }

    private func scheduleProgressSync(_ progress: ReadingProgress) {
        guard let cloudUserID else { return }

        progressSyncTasks[progress.bookID]?.cancel()
        progressSyncTasks[progress.bookID] = Task {
            do {
                try await Task.sleep(for: .milliseconds(750))
                try Task.checkCancellation()
                try await cloudService.saveProgress(progress, userID: cloudUserID)
            } catch is CancellationError {
                return
            } catch {
                libraryErrorMessage = "Reading progress was saved on this device but could not sync. \(error.localizedDescription)"
            }
            progressSyncTasks[progress.bookID] = nil
        }
    }

    private func cancelPendingSync() {
        progressSyncTasks.values.forEach { $0.cancel() }
        progressSyncTasks.removeAll()
    }

    private func load() -> Bool {
        guard let data = UserDefaults.standard.data(forKey: storageKey) else {
            return false
        }

        do {
            let decoded = try JSONDecoder().decode(LibraryData.self, from: data)
            books = decoded.books.filter {
                switch $0.format {
                case .pdf:
                    $0.localRelativePath != nil || $0.storagePath != nil
                case .epub:
                    $0.localRelativePath != nil || $0.downloadURL != nil
                case .book, .document:
                    false
                }
            }
            let availableBookIDs = Set(books.map(\.id))
            readingProgress = decoded.progress.filter { availableBookIDs.contains($0.bookID) }
            notes = decoded.notes.filter { availableBookIDs.contains($0.bookID) }

            if books.count != decoded.books.count
                || readingProgress.count != decoded.progress.count
                || notes.count != decoded.notes.count {
                save()
            }
            return true
        } catch {
            return false
        }
    }

    private func save() {
        let data = LibraryData(
            books: books,
            progress: readingProgress,
            notes: notes
        )

        guard let encoded = try? JSONEncoder().encode(data) else {
            return
        }
        UserDefaults.standard.set(encoded, forKey: storageKey)
    }
}

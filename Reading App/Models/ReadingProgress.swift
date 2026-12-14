import Foundation

struct ReadingProgress: Identifiable, Codable, Hashable {
    let id: UUID
    let bookID: Book.ID
    var currentPage: Int
    var locatorJSON: String?
    var chapterTitle: String?
    var totalProgression: Double?
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        bookID: Book.ID,
        currentPage: Int = 0,
        locatorJSON: String? = nil,
        chapterTitle: String? = nil,
        totalProgression: Double? = nil,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.bookID = bookID
        self.currentPage = max(currentPage, 0)
        self.locatorJSON = locatorJSON
        self.chapterTitle = chapterTitle
        self.totalProgression = totalProgression
        self.updatedAt = updatedAt
    }

    func percentage(totalPages: Int) -> Double {
        if let totalProgression {
            return min(max(totalProgression, 0), 1)
        }
        guard totalPages > 0 else { return 0 }
        return min(max(Double(currentPage) / Double(totalPages), 0), 1)
    }

    func isFinished(totalPages: Int) -> Bool {
        if let totalProgression {
            return totalProgression >= 0.999
        }
        return currentPage >= totalPages
    }
}

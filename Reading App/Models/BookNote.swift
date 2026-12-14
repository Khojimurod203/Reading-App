import Foundation

struct BookNote: Identifiable, Codable, Hashable {
    enum Kind: String, Codable, CaseIterable {
        case highlight
        case bookmark
        case note

        var displayName: String {
            switch self {
            case .highlight:
                "Highlight"
            case .bookmark:
                "Bookmark"
            case .note:
                "My Note"
            }
        }
    }

    let id: UUID
    let bookID: Book.ID
    var text: String
    var page: Int
    var kind: Kind
    var locatorJSON: String?
    var chapterTitle: String?
    var createdAt: Date

    init(
        id: UUID = UUID(),
        bookID: Book.ID,
        text: String,
        page: Int,
        kind: Kind,
        locatorJSON: String? = nil,
        chapterTitle: String? = nil,
        createdAt: Date = .now
    ) {
        self.id = id
        self.bookID = bookID
        self.text = text
        self.page = max(page, 1)
        self.kind = kind
        self.locatorJSON = locatorJSON
        self.chapterTitle = chapterTitle
        self.createdAt = createdAt
    }
}

import Foundation

struct Book: Identifiable, Codable, Hashable {
    enum Format: String, Codable, CaseIterable {
        case book
        case pdf
        case epub
        case document

        var displayName: String {
            switch self {
            case .book:
                "Book"
            case .pdf:
                "PDF"
            case .epub:
                "EPUB"
            case .document:
                "Document"
            }
        }
    }

    let id: UUID
    var title: String
    var author: String
    var fileName: String?
    var storagePath: String?
    var downloadURL: URL?
    var coverURL: URL?
    var sourceIdentifier: String?
    var localRelativePath: String?
    var totalPages: Int
    var dateAdded: Date
    var format: Format

    init(
        id: UUID,
        title: String,
        author: String,
        fileName: String? = nil,
        storagePath: String? = nil,
        downloadURL: URL? = nil,
        coverURL: URL? = nil,
        sourceIdentifier: String? = nil,
        localRelativePath: String? = nil,
        totalPages: Int,
        dateAdded: Date,
        format: Format
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.fileName = fileName
        self.storagePath = storagePath
        self.downloadURL = downloadURL
        self.coverURL = coverURL
        self.sourceIdentifier = sourceIdentifier
        self.localRelativePath = localRelativePath
        self.totalPages = max(totalPages, 1)
        self.dateAdded = dateAdded
        self.format = format
    }
}

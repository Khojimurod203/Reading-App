import Foundation

enum DiscoverCategory: String, CaseIterable, Identifiable, Sendable {
    case fiction = "Fiction"
    case classics = "Classics"
    case science = "Science"
    case philosophy = "Philosophy"
    case economics = "Economics"
    case history = "History"

    var id: Self { self }

    var symbol: String {
        switch self {
        case .fiction: "book"
        case .classics: "building.columns"
        case .science: "flask"
        case .philosophy: "lightbulb"
        case .economics: "chart.bar"
        case .history: "clock.arrow.circlepath"
        }
    }

    var queryValue: String { rawValue.lowercased() }
}

enum DiscoverSort: String, CaseIterable, Identifiable, Sendable {
    case popular = "Popular"
    case newest = "Recently added"
    case alphabetical = "Title"

    var id: Self { self }
}

struct DiscoverBook: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let author: String
    let subjects: [String]
    let popularityScore: Int
    let coverURL: URL?
    let epubURL: URL?
    let previewURL: URL?
    let purchaseURL: URL?
    let infoURL: URL?

    var summary: String {
        subjects.prefix(2).joined(separator: " · ")
    }

    var externalURL: URL? {
        previewURL ?? purchaseURL ?? infoURL
    }
}

struct DiscoverPage: Sendable {
    let books: [DiscoverBook]
    let nextPageURL: URL?
}

enum DiscoverCatalogError: LocalizedError {
    case notConfigured
    case invalidResponse
    case networkFailure
    case serverError(statusCode: Int)
    case unavailableFormat

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            "The Standard Ebooks new-releases feed is not configured."
        case .invalidResponse:
            "The book catalog returned data the app could not read."
        case .networkFailure:
            "The book catalog could not be reached. Check your connection and try again."
        case .serverError(let statusCode):
            "The book catalog returned server error \(statusCode). Please try again."
        case .unavailableFormat:
            "A downloadable EPUB is not available for this title."
        }
    }
}

enum ReadingInterestPreferences {
    static let storageKey = "reading.selectedInterests"

    static func save(_ interests: Set<String>, defaults: UserDefaults = .standard) {
        defaults.set(interests.sorted(), forKey: storageKey)
    }

    static func load(defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: storageKey) ?? [])
    }

    static func rankedBooks(_ books: [DiscoverBook], interests: Set<String>) -> [DiscoverBook] {
        guard !interests.isEmpty else { return books }

        return books.enumerated()
            .map { index, book in
                (book: book, score: score(book, interests: interests), index: index)
            }
            .sorted { lhs, rhs in
                if lhs.score != rhs.score {
                    return lhs.score > rhs.score
                }
                return lhs.index < rhs.index
            }
            .map(\.book)
    }

    private static func score(_ book: DiscoverBook, interests: Set<String>) -> Int {
        let title = book.title.lowercased()
        let subjects = book.subjects.joined(separator: " ").lowercased()
        let searchableText = "\(title) \(subjects)"

        return interests.reduce(into: 0) { total, interest in
            let normalizedInterest = interest.lowercased()
            let terms = keywords[normalizedInterest] ?? [normalizedInterest]

            for term in terms where searchableText.contains(term) {
                total += title.contains(term) ? 4 : 2
            }
        }
    }

    private static let keywords: [String: [String]] = [
        "fiction": ["fiction", "novel", "short stories"],
        "classics": ["classic", "literary", "literature"],
        "science": ["science", "scientific", "nature", "technology"],
        "philosophy": ["philosophy", "ethics", "moral", "metaphysics"],
        "economics": ["economics", "economy", "finance", "business", "wealth"],
        "history": ["history", "historical", "war", "biography"],
        "poetry": ["poetry", "poems", "verse"],
        "adventure": ["adventure", "travel", "sea stories", "exploration"],
        "mystery": ["mystery", "detective", "crime", "suspense"],
        "drama": ["drama", "plays", "theatre", "tragedy", "comedy"]
    ]
}

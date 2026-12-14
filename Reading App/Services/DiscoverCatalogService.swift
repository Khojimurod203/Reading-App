import Foundation

protocol DiscoverCatalogProviding: Sendable {
    var isConfigured: Bool { get }

    func books(
        searchText: String,
        category: DiscoverCategory?,
        sort: DiscoverSort,
        pageURL: URL?
    ) async throws -> DiscoverPage
}

struct StandardEbooksCatalogService: DiscoverCatalogProviding {
    private struct FeedEntry {
        var id = ""
        var title = ""
        var authors: [String] = []
        var subjects: [String] = []
        var coverURL: URL?
        var epubURL: URL?
        var infoURL: URL?
    }

    private final class FeedParser: NSObject, XMLParserDelegate {
        private var entry: FeedEntry?
        private var text = ""
        private var isReadingAuthor = false

        private(set) var entries: [FeedEntry] = []
        private(set) var parsingError: Error?

        func parse(_ data: Data) -> [FeedEntry]? {
            let parser = XMLParser(data: data)
            parser.delegate = self
            parser.shouldProcessNamespaces = true
            guard parser.parse(), parsingError == nil else {
                return nil
            }
            return entries
        }

        func parser(
            _ parser: XMLParser,
            didStartElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?,
            attributes attributeDict: [String: String] = [:]
        ) {
            let name = normalizedName(elementName, qualifiedName: qName)
            text = ""

            switch name {
            case "entry":
                entry = FeedEntry()
            case "author":
                if entry != nil {
                    isReadingAuthor = true
                }
            case "thumbnail":
                if let value = attributeDict["url"] {
                    entry?.coverURL = URL(string: value)
                }
            case "category":
                if let term = attributeDict["term"], !term.isEmpty {
                    entry?.subjects.append(term)
                }
            case "link":
                captureLink(attributes: attributeDict)
            default:
                break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            text += string
        }

        func parser(
            _ parser: XMLParser,
            didEndElement elementName: String,
            namespaceURI: String?,
            qualifiedName qName: String?
        ) {
            let name = normalizedName(elementName, qualifiedName: qName)
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)

            switch name {
            case "id":
                if entry != nil {
                    entry?.id = value
                }
            case "title":
                if entry != nil {
                    entry?.title = value
                }
            case "name":
                if isReadingAuthor, entry != nil, !value.isEmpty {
                    entry?.authors.append(value)
                }
            case "author":
                isReadingAuthor = false
            case "entry":
                if let entry,
                   !entry.id.isEmpty,
                   !entry.title.isEmpty,
                   entry.epubURL != nil {
                    entries.append(entry)
                }
                self.entry = nil
                isReadingAuthor = false
            default:
                break
            }

            text = ""
        }

        func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
            parsingError = parseError
        }

        private func captureLink(attributes: [String: String]) {
            guard entry != nil,
                  let href = attributes["href"],
                  let url = URL(string: href) else {
                return
            }

            let relation = attributes["rel"]
            let type = attributes["type"]
            let title = attributes["title"]

            if relation == "enclosure",
               type == "application/epub+zip",
               title == "Recommended compatible epub" {
                entry?.epubURL = url
            } else if relation == "alternate", type == "application/xhtml+xml" {
                entry?.infoURL = url
            }
        }

        private func normalizedName(_ elementName: String, qualifiedName: String?) -> String {
            let candidate = elementName.isEmpty ? (qualifiedName ?? "") : elementName
            return candidate.split(separator: ":").last.map(String.init) ?? candidate
        }
    }

    private let feedURL: URL?
    private let session: URLSession

    var isConfigured: Bool { feedURL != nil }

    init(
        feedURL: URL? = URL(string: "https://standardebooks.org/feeds/atom/new-releases"),
        session: URLSession = .shared
    ) {
        self.feedURL = feedURL
        self.session = session
    }

    func books(
        searchText: String,
        category: DiscoverCategory?,
        sort: DiscoverSort,
        pageURL: URL?
    ) async throws -> DiscoverPage {
        guard let feedURL else {
            throw DiscoverCatalogError.notConfigured
        }

        var request = URLRequest(url: pageURL ?? feedURL)
        request.timeoutInterval = 30
        request.setValue("application/atom+xml", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw DiscoverCatalogError.networkFailure
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw DiscoverCatalogError.invalidResponse
        }
        guard 200..<300 ~= httpResponse.statusCode else {
            throw DiscoverCatalogError.serverError(statusCode: httpResponse.statusCode)
        }

        guard let entries = FeedParser().parse(data) else {
            throw DiscoverCatalogError.invalidResponse
        }

        let normalizedSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        var books = entries.enumerated().compactMap { index, entry -> DiscoverBook? in
            let author = entry.authors.isEmpty
                ? String(localized: "Unknown author")
                : entry.authors.formatted()

            guard matchesSearch(
                normalizedSearch,
                title: entry.title,
                author: author,
                subjects: entry.subjects
            ), matchesCategory(category, subjects: entry.subjects) else {
                return nil
            }

            return DiscoverBook(
                id: entry.id,
                title: entry.title,
                author: author,
                subjects: entry.subjects,
                popularityScore: entries.count - index,
                coverURL: entry.coverURL,
                epubURL: entry.epubURL,
                previewURL: nil,
                purchaseURL: nil,
                infoURL: entry.infoURL
            )
        }

        switch sort {
        case .popular, .newest:
            break
        case .alphabetical:
            books.sort { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        }

        return DiscoverPage(books: books, nextPageURL: nil)
    }

    private func matchesSearch(
        _ searchText: String,
        title: String,
        author: String,
        subjects: [String]
    ) -> Bool {
        guard !searchText.isEmpty else { return true }

        return title.localizedStandardContains(searchText)
            || author.localizedStandardContains(searchText)
            || subjects.contains { $0.localizedStandardContains(searchText) }
    }

    private func matchesCategory(
        _ category: DiscoverCategory?,
        subjects: [String]
    ) -> Bool {
        guard let category else { return true }

        if category == .classics {
            return true
        }

        return subjects.contains {
            $0.localizedStandardContains(category.queryValue)
        }
    }
}

import Foundation
import Observation

@MainActor
@Observable
final class DiscoverViewModel {
    enum LoadState: Equatable {
        case idle
        case loading
        case loaded
        case empty
        case failed(String)
    }

    private(set) var books: [DiscoverBook] = []
    private(set) var state: LoadState = .idle
    private(set) var downloadingIDs: Set<String> = []
    private(set) var nextPageURL: URL?
    private(set) var isLoadingNextPage = false
    private(set) var paginationErrorMessage: String?

    var searchText = ""
    var selectedCategory: DiscoverCategory?
    var sort: DiscoverSort = .popular

    private let service: any DiscoverCatalogProviding
    private var searchTask: Task<Void, Never>?
    private var loadGeneration = 0
    private var cachedCatalogBooks: [DiscoverBook] = []

    init(service: (any DiscoverCatalogProviding)? = nil) {
        self.service = service ?? StandardEbooksCatalogService()
    }

    var bookOfTheWeek: DiscoverBook? {
        books.first
    }

    var editorsPicks: [DiscoverBook] {
        Array(books.dropFirst().prefix(8))
    }

    var recentlyAdded: [DiscoverBook] {
        Array(books.prefix(7))
    }

    var isConfigured: Bool {
        service.isConfigured
    }

    func load() async {
        loadGeneration += 1
        let generation = loadGeneration

        if books.isEmpty {
            state = .loading
        }

        let query = normalizedSearchText

        do {
            let page = try await service.books(
                searchText: query,
                category: selectedCategory,
                sort: sort,
                pageURL: nil
            )
            guard generation == loadGeneration, !Task.isCancelled else { return }

            if query.isEmpty {
                books = page.books
                if selectedCategory == nil {
                    cachedCatalogBooks = page.books
                }
            } else {
                let existingIDs = Set(books.map(\.id))
                books.append(contentsOf: page.books.filter { !existingIDs.contains($0.id) })
            }
            nextPageURL = page.nextPageURL
            state = books.isEmpty ? .empty : .loaded
        } catch is CancellationError {
            return
        } catch {
            guard generation == loadGeneration else { return }
            nextPageURL = nil
            if books.isEmpty {
                state = .failed(error.localizedDescription)
            } else {
                state = .loaded
            }
        }
    }

    func scheduleSearch() {
        searchTask?.cancel()
        selectedCategory = nil

        // Invalidate any request started for an older query immediately so
        // its response cannot replace the current search results.
        loadGeneration += 1

        let query = normalizedSearchText
        if query.isEmpty {
            if !cachedCatalogBooks.isEmpty {
                books = cachedCatalogBooks
                state = .loaded
            }
        } else {
            // Show matching books already in memory immediately, then merge
            // additional matches returned by the full remote catalog.
            let localMatches = cachedCatalogBooks.filter { book in
                book.title.localizedStandardContains(query)
                    || book.author.localizedStandardContains(query)
                    || book.subjects.contains {
                        $0.localizedStandardContains(query)
                    }
            }
            books = localMatches
            state = localMatches.isEmpty ? .loading : .loaded
        }

        searchTask = Task {
            do {
                try await Task.sleep(for: .milliseconds(350))
                await load()
            } catch is CancellationError {
                return
            } catch {
                return
            }
        }
    }

    func submitSearch() async {
        searchTask?.cancel()
        searchTask = nil
        await load()
    }

    func apply(category: DiscoverCategory?) async {
        searchTask?.cancel()
        searchTask = nil
        selectedCategory = category
        await load()
    }

    func apply(sort: DiscoverSort) async {
        searchTask?.cancel()
        searchTask = nil
        self.sort = sort
        await load()
    }

    func loadNextPage() async {
        guard let nextPageURL, !isLoadingNextPage else { return }

        isLoadingNextPage = true
        paginationErrorMessage = nil
        defer { isLoadingNextPage = false }

        do {
            let page = try await service.books(
                searchText: normalizedSearchText,
                category: selectedCategory,
                sort: sort,
                pageURL: nextPageURL
            )
            let existingIDs = Set(books.map(\.id))
            books.append(contentsOf: page.books.filter { !existingIDs.contains($0.id) })
            self.nextPageURL = page.nextPageURL
        } catch is CancellationError {
            return
        } catch {
            paginationErrorMessage = error.localizedDescription
        }
    }

    func download(
        _ catalogBook: DiscoverBook,
        to library: HomeViewModel
    ) async -> Book? {
        if let existingBook = library.catalogBook(for: catalogBook.id) {
            return existingBook
        }
        guard !downloadingIDs.contains(catalogBook.id) else {
            return nil
        }
        guard let url = catalogBook.epubURL else {
            state = .failed(DiscoverCatalogError.unavailableFormat.localizedDescription)
            return nil
        }

        downloadingIDs.insert(catalogBook.id)
        defer { downloadingIDs.remove(catalogBook.id) }

        do {
            let (data, response) = try await URLSession.shared.data(from: url)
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
            return try await library.addDownloadedEPUB(
                catalogBook,
                temporaryURL: temporaryURL
            )
        } catch {
            state = .failed("Could not download \(catalogBook.title). \(error.localizedDescription)")
            return nil
        }
    }

    private var normalizedSearchText: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

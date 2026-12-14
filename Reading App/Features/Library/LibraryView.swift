import SwiftUI
import FirebaseAuth

struct LibraryView: View {
    @Environment(HomeViewModel.self) private var viewModel
    @Environment(AuthenticationGate.self) private var authenticationGate
    @EnvironmentObject private var authViewModel: AuthViewModel

    @State private var searchText = ""
    @State private var selectedFilter: LibraryFilter = .all
    @State private var selectedSort: LibrarySort = .recent
    @State private var selectedLayout: LibraryLayout = .grid
    @State private var bookPendingDeletion: Book?

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    private var visibleBooks: [Book] {
        let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = viewModel.books.filter { book in
            let progress = viewModel.progressValue(for: book)
            let matchesSearch = term.isEmpty
                || book.title.localizedStandardContains(term)
                || book.author.localizedStandardContains(term)

            let matchesFilter: Bool
            switch selectedFilter {
            case .all:
                matchesFilter = true
            case .reading:
                matchesFilter = progress > 0 && progress < 1
            case .books:
                matchesFilter = book.format == .epub || book.format == .book
            case .pdfs:
                matchesFilter = book.format == .pdf
            case .finished:
                matchesFilter = progress >= 0.999
            }
            return matchesSearch && matchesFilter
        }

        switch selectedSort {
        case .recent:
            return filtered.sorted { $0.dateAdded > $1.dateAdded }
        case .title:
            return filtered.sorted {
                $0.title.localizedStandardCompare($1.title) == .orderedAscending
            }
        case .progress:
            return filtered.sorted {
                viewModel.progressValue(for: $0) > viewModel.progressValue(for: $1)
            }
        }
    }

    private var filterCounts: [LibraryFilter: Int] {
        Dictionary(uniqueKeysWithValues: LibraryFilter.allCases.map { filter in
            let count = viewModel.books.filter { book in
                let progress = viewModel.progressValue(for: book)
                switch filter {
                case .all:
                    return true
                case .reading:
                    return progress > 0 && progress < 1
                case .books:
                    return book.format == .epub || book.format == .book
                case .pdfs:
                    return book.format == .pdf
                case .finished:
                    return progress >= 0.999
                }
            }.count
            return (filter, count)
        })
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    LibraryHeader(onAdd: beginImport)
                        .padding(.horizontal, 20)

                    LibrarySearchBar(searchText: $searchText)
                        .padding(.horizontal, 20)
                        .padding(.top, 16)

                    if let current = viewModel.currentlyReading {
                        LibraryContinueStrip(
                            book: current.book,
                            progress: current.progress.percentage(totalPages: current.book.totalPages),
                            onOpen: { open(current.book) }
                        )
                        .padding(.horizontal, 20)
                        .padding(.top, 20)
                    }

                    LibraryFilterBar(
                        selection: $selectedFilter,
                        counts: filterCounts
                    )
                    .padding(.top, 20)

                    LibraryToolbar(
                        itemCount: visibleBooks.count,
                        sort: $selectedSort,
                        layout: $selectedLayout
                    )
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)

                    if visibleBooks.isEmpty {
                        LibraryEmptyState(hasSearch: !searchText.isEmpty)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 36)
                    } else if selectedLayout == .grid {
                        LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
                            ForEach(visibleBooks) { book in
                                LibraryGridItem(
                                    book: book,
                                    progress: viewModel.progressValue(for: book),
                                    onOpen: { open(book) },
                                    onDelete: { bookPendingDeletion = book }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                    } else {
                        LazyVStack(spacing: 12) {
                            ForEach(visibleBooks) { book in
                                LibraryListRow(
                                    book: book,
                                    progress: viewModel.progressValue(for: book),
                                    onOpen: { open(book) },
                                    onDelete: { bookPendingDeletion = book }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
                .padding(.top, 10)
                .padding(.bottom, 110)
            }
            .background(LibraryPalette.background)
            .navigationBarHidden(true)
            .confirmationDialog(
                "Remove this book?",
                isPresented: Binding(
                    get: { bookPendingDeletion != nil },
                    set: { if !$0 { bookPendingDeletion = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let book = bookPendingDeletion {
                    Button("Remove \(book.title)", role: .destructive) {
                        viewModel.deleteDocument(book)
                        bookPendingDeletion = nil
                    }
                }
                Button("Cancel", role: .cancel) {
                    bookPendingDeletion = nil
                }
            } message: {
                Text("The file, its reading progress, and its notes will be removed.")
            }
            .sheet(
                isPresented: Binding(
                    get: { authenticationGate.shouldPresentImporter },
                    set: { authenticationGate.shouldPresentImporter = $0 }
                )
            ) {
                AddBookView { document, fileURL in
                    try await viewModel.importDocument(
                        document,
                        fileURL: fileURL
                    )
                }
            }
        }
    }

    private func beginImport() {
        authenticationGate.perform(
            .importDocument,
            isAuthenticated: authViewModel.isSignedIn
        )
    }

    private func open(_ book: Book) {
        authenticationGate.perform(
            .read(book),
            isAuthenticated: authViewModel.isSignedIn
        )
    }
}

#Preview {
    LibraryView()
        .environment(HomeViewModel())
        .environment(AuthenticationGate())
        .environmentObject(AuthViewModel())
}

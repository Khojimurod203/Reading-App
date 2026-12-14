import SwiftUI
import FirebaseAuth

struct RecommendedBooksView: View {
    @Environment(HomeViewModel.self) private var library
    @Environment(AuthenticationGate.self) private var authenticationGate
    @EnvironmentObject private var authViewModel: AuthViewModel
    @State private var catalog = DiscoverViewModel()
    @State private var pendingDownload: DiscoverBook?
    let onBrowse: () -> Void

    init(onBrowse: @escaping () -> Void = {}) {
        self.onBrowse = onBrowse
    }

    private var recommendedBooks: [DiscoverBook] {
        ReadingInterestPreferences.rankedBooks(
            catalog.books,
            interests: ReadingInterestPreferences.load()
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Recommended for you")
                        .font(.title3.bold())
                    Text("Free books from the public catalog")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("More", action: onBrowse)
                    .font(.subheadline.bold())
                    .foregroundStyle(HomePalette.green)
            }
            .padding(.horizontal)

            switch catalog.state {
            case .idle, .loading:
                HStack {
                    Spacer()
                    ProgressView("Loading books…")
                    Spacer()
                }
                .frame(height: 156)

            case .loaded:
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(recommendedBooks.prefix(8)) { book in
                            Button {
                                select(book)
                            } label: {
                                RecommendedBookCard(
                                    title: book.title,
                                    author: book.author,
                                    coverURL: book.coverURL,
                                    color: coverColor(for: book.title),
                                    isDownloaded: library.containsCatalogBook(book.id),
                                    isDownloading: catalog.downloadingIDs.contains(book.id)
                                )
                            }
                            .buttonStyle(.plain)
                            .disabled(catalog.downloadingIDs.contains(book.id))
                        }
                    }
                    .padding(.horizontal)
                }

            case .empty, .failed:
                Button("Browse free books", action: onBrowse)
                    .font(.subheadline.bold())
                    .foregroundStyle(HomePalette.green)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 16))
                    .padding(.horizontal)
            }
        }
        .task {
            if catalog.state == .idle {
                await catalog.load()
            }
        }
        .onChange(of: authenticationGate.catalogDownloadResumeToken) {
            guard authViewModel.isSignedIn, let book = pendingDownload else { return }
            pendingDownload = nil
            downloadAndOpen(book)
        }
    }

    private func select(_ book: DiscoverBook) {
        if let downloadedBook = library.catalogBook(for: book.id),
           authViewModel.isSignedIn {
            authenticationGate.perform(
                .read(downloadedBook),
                isAuthenticated: true
            )
            return
        }

        guard authViewModel.isSignedIn else {
            pendingDownload = book
            authenticationGate.perform(
                .downloadCatalogBook,
                isAuthenticated: false
            )
            return
        }

        downloadAndOpen(book)
    }

    private func downloadAndOpen(_ book: DiscoverBook) {
        Task {
            if let downloadedBook = await catalog.download(book, to: library) {
                authenticationGate.perform(
                    .read(downloadedBook),
                    isAuthenticated: true
                )
            }
        }
    }

    private func coverColor(for title: String) -> Color {
        let colors = [
            Color(red: 0.78, green: 0.87, blue: 0.82),
            Color(red: 0.78, green: 0.83, blue: 0.90),
            Color(red: 0.88, green: 0.83, blue: 0.78)
        ]
        return colors[title.count % colors.count]
    }
}

private struct RecommendedBookCard: View {
    let title: String
    let author: String
    let coverURL: URL?
    let color: Color
    let isDownloaded: Bool
    let isDownloading: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            AsyncImage(url: coverURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                color.overlay {
                    Image(systemName: "book.closed")
                        .font(.title2)
                        .foregroundStyle(AppTheme.primaryText.opacity(0.35))
                }
            }
            .frame(width: 108, height: 156)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            Text(title)
                .font(.caption.weight(.semibold))
                .lineLimit(1)
            Text(author)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)

            if isDownloading {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity)
            } else {
                Text(isDownloaded ? "Open" : "Get")
                    .font(.caption2.bold())
                    .foregroundStyle(isDownloaded ? HomePalette.green : .blue)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        isDownloaded ? HomePalette.green.opacity(0.12) : Color.blue.opacity(0.10),
                        in: Capsule()
                    )
            }
        }
        .frame(width: 108)
    }
}

#Preview {
    RecommendedBooksView()
        .environment(HomeViewModel())
        .environment(AuthenticationGate())
        .environmentObject(AuthViewModel())
}

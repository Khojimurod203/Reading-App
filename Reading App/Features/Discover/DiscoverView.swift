import SwiftUI
import FirebaseAuth

private enum DiscoverBookLayout: String, CaseIterable, Identifiable {
    case gallery
    case rows
    case compact

    var id: Self { self }

    var title: LocalizedStringResource {
        switch self {
        case .gallery: "Gallery"
        case .rows: "Rows"
        case .compact: "Compact"
        }
    }

    var symbol: String {
        switch self {
        case .gallery: "square.grid.2x2"
        case .rows: "rectangle.grid.1x2"
        case .compact: "list.bullet"
        }
    }
}

struct DiscoverView: View {
    @Environment(\.openURL) private var openURL
    @Environment(HomeViewModel.self) private var library
    @Environment(AuthenticationGate.self) private var authenticationGate
    @Environment(InAppNotificationStore.self) private var notificationStore
    @EnvironmentObject private var authViewModel: AuthViewModel
    @State private var viewModel = DiscoverViewModel()
    @AppStorage("discoverBookLayout") private var selectedLayout: DiscoverBookLayout = .gallery
    @State private var showsFilters = false
    @State private var pendingDownload: DiscoverBook?
    @FocusState private var isSearchFocused: Bool

    var body: some View {
        NavigationStack {
            ZStack {
                DiscoverPalette.background.ignoresSafeArea()

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        DiscoverHeader()
                            .padding(.horizontal, 20)
                            .padding(.top, 22)

                        DiscoverSearchBar(
                            searchText: $viewModel.searchText,
                            isFocused: $isSearchFocused
                        ) {
                            showsFilters = true
                        }
                        .padding(.horizontal, 20)
                        .padding(.top, 16)

                        DiscoverCollectionsCarousel(books: viewModel.books) { category in
                            Task { await viewModel.apply(category: category) }
                        }
                        .padding(.top, 24)

                        DiscoverCategoriesSection(
                            selectedCategory: viewModel.selectedCategory
                        ) { category in
                            Task { await viewModel.apply(category: category) }
                        }
                        .padding(.top, 26)

                        DiscoverBooksHeader(selectedLayout: $selectedLayout)
                            .padding(.horizontal, 20)
                            .padding(.top, 22)

                        DiscoverResultsSection(
                            state: viewModel.state,
                            layout: selectedLayout,
                            books: viewModel.books,
                            downloadingIDs: viewModel.downloadingIDs,
                            isLoadingNextPage: viewModel.isLoadingNextPage,
                            hasNextPage: viewModel.nextPageURL != nil,
                            paginationErrorMessage: viewModel.paginationErrorMessage,
                            buttonTitle: buttonTitle,
                            action: action,
                            retry: { Task { await viewModel.load() } },
                            loadMore: { Task { await viewModel.loadNextPage() } }
                        )
                        .padding(.horizontal, 20)
                        .padding(.top, 16)

                        DiscoverAttributionView()
                            .padding(.horizontal, 32)
                            .padding(.top, 32)
                    }
                    .padding(.bottom, 36)
                }
                .scrollDismissesKeyboard(.interactively)
                .refreshable {
                    await viewModel.load()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .task {
                if viewModel.state == .idle {
                    await viewModel.load()
                }
            }
            .onChange(of: viewModel.searchText) {
                viewModel.scheduleSearch()
            }
            .onChange(of: authenticationGate.catalogDownloadResumeToken) {
                guard authViewModel.isSignedIn, let book = pendingDownload else { return }
                pendingDownload = nil
                downloadAndOpen(book)
            }
            .sheet(isPresented: $showsFilters) {
                DiscoverFilterSheet(
                    selectedSort: viewModel.sort,
                    selectedCategory: viewModel.selectedCategory
                ) { sort, category in
                    showsFilters = false
                    Task {
                        viewModel.selectedCategory = category
                        await viewModel.apply(sort: sort)
                    }
                }
                .presentationDetents([.medium])
            }
        }
    }

    private func action(for book: DiscoverBook) {
        if book.epubURL == nil, let externalURL = book.externalURL {
            openURL(externalURL)
            return
        }

        if let downloadedBook = library.catalogBook(for: book.id),
           authViewModel.isSignedIn {
            authenticationGate.perform(.read(downloadedBook), isAuthenticated: true)
            return
        }

        guard authViewModel.isSignedIn else {
            pendingDownload = book
            authenticationGate.perform(.downloadCatalogBook, isAuthenticated: false)
            return
        }

        downloadAndOpen(book)
    }

    private func downloadAndOpen(_ book: DiscoverBook) {
        Task {
            let wasAlreadyDownloaded = library.containsCatalogBook(book.id)
            if let downloadedBook = await viewModel.download(book, to: library) {
                if !wasAlreadyDownloaded {
                    notificationStore.add(
                        sourceID: "download-\(book.id)",
                        title: "Book downloaded",
                        message: "\(book.title) is ready to read in your library.",
                        kind: .download
                    )
                }
                authenticationGate.perform(.read(downloadedBook), isAuthenticated: true)
            }
        }
    }

    private func buttonTitle(for book: DiscoverBook) -> String {
        if library.containsCatalogBook(book.id) {
            return "Open"
        }
        if book.epubURL != nil {
            return "Download"
        }
        if book.previewURL != nil {
            return "Read Free"
        }
        if book.purchaseURL != nil {
            return "Buy"
        }
        if book.infoURL != nil {
            return "Details"
        }
        return "Unavailable"
    }
}

private struct DiscoverHeader: View {
    var body: some View {
        Text("Discover")
            .font(.system(size: 34, weight: .bold))
            .tracking(-0.5)
            .foregroundStyle(DiscoverPalette.ink)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct DiscoverSearchBar: View {
    @Binding var searchText: String
    var isFocused: FocusState<Bool>.Binding
    let showFilters: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(DiscoverPalette.muted)

            TextField(
                "",
                text: $searchText,
                prompt: Text("Title, author or topic")
                    .foregroundStyle(DiscoverPalette.muted)
            )
            .focused(isFocused)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .accessibilityLabel("Search books by title, author, or topic")

            Button(action: showFilters) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(DiscoverPalette.ink, in: Circle())
            }
            .accessibilityLabel("Filter books")
        }
        .padding(.leading, 18)
        .padding(.trailing, 7)
        .frame(height: 56)
        .background(DiscoverPalette.card, in: Capsule())
        .overlay {
            Capsule().stroke(DiscoverPalette.line, lineWidth: 1)
        }
    }
}

private struct DiscoverCollectionsCarousel: View {
    private struct Item: Identifiable {
        let category: DiscoverCategory
        let title: LocalizedStringResource
        let color: Color

        var id: DiscoverCategory { category }
    }

    let books: [DiscoverBook]
    let explore: (DiscoverCategory) -> Void
    @State private var selection: DiscoverCategory? = .classics

    private let items = [
        Item(category: .classics, title: "Start with the classics", color: DiscoverPalette.accent),
        Item(category: .science, title: "Big ideas in science", color: Color(red: 0.16, green: 0.20, blue: 0.31)),
        Item(category: .fiction, title: "Fiction for one evening", color: Color(red: 0.66, green: 0.26, blue: 0.18)),
        Item(category: .philosophy, title: "Ideas that shape us", color: Color(red: 0.36, green: 0.29, blue: 0.42))
    ]

    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        DiscoverCollectionCard(
                            title: item.title,
                            color: item.color,
                            book: books.indices.contains(index) ? books[index] : nil
                        ) {
                            explore(item.category)
                        }
                        .containerRelativeFrame(.horizontal, count: 1, spacing: 12)
                        .id(item.id)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollIndicators(.hidden)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $selection)

            HStack(spacing: 6) {
                ForEach(items) { item in
                    Capsule()
                        .fill(selection == item.id ? DiscoverPalette.ink : DiscoverPalette.muted.opacity(0.28))
                        .frame(width: selection == item.id ? 22 : 6, height: 6)
                }
            }
            .animation(.easeInOut(duration: 0.2), value: selection)
            .accessibilityHidden(true)
        }
    }
}

private struct DiscoverCollectionCard: View {
    let title: LocalizedStringResource
    let color: Color
    let book: DiscoverBook?
    let explore: () -> Void

    var body: some View {
        HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 10) {
                Text("COLLECTION")
                    .font(.caption2.weight(.semibold))
                    .tracking(2)
                    .foregroundStyle(.white.opacity(0.78))

                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)

                Button("Explore", action: explore)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DiscoverPalette.accent)
                    .padding(.horizontal, 20)
                    .frame(height: 34)
                    .background(.white, in: Capsule())
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            DiscoverCover(book: book, width: 86)
                .frame(height: 128)
                .shadow(color: .black.opacity(0.3), radius: 9, y: 8)
        }
        .padding(.leading, 24)
        .padding(.trailing, 28)
        .frame(height: 168)
        .background(color, in: RoundedRectangle(cornerRadius: 28))
    }
}

private struct DiscoverCategoriesSection: View {
    @Environment(\.colorScheme) private var colorScheme
    let selectedCategory: DiscoverCategory?
    let select: (DiscoverCategory?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Browse by category")
                    .font(.title3.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("All") {
                    select(nil)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DiscoverPalette.accentDark)
            }
            .padding(.horizontal, 20)

            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(DiscoverCategory.allCases) { category in
                        Button {
                            select(category)
                        } label: {
                            Label(category.rawValue, systemImage: category.symbol)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(DiscoverPalette.ink)
                                .padding(.horizontal, 13)
                                .frame(height: 44)
                                .background(categoryColor(category), in: Capsule())
                                .overlay {
                                    Capsule().stroke(
                                        selectedCategory == category ? DiscoverPalette.ink : DiscoverPalette.ink.opacity(0.08),
                                        lineWidth: selectedCategory == category ? 2 : 1
                                    )
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selectedCategory == category ? .isSelected : [])
                    }
                }
            }
            .contentMargins(.horizontal, 20, for: .scrollContent)
            .scrollIndicators(.hidden)
        }
    }

    private func categoryColor(_ category: DiscoverCategory) -> Color {
        if colorScheme == .dark {
            return DiscoverPalette.card
        }
        return switch category {
        case .fiction: Color(red: 0.85, green: 0.90, blue: 0.96)
        case .classics: Color(red: 0.95, green: 0.88, blue: 0.80)
        case .science: Color(red: 0.84, green: 0.91, blue: 0.88)
        case .philosophy: Color(red: 0.88, green: 0.85, blue: 0.95)
        case .economics: Color(red: 0.95, green: 0.91, blue: 0.75)
        case .history: Color(red: 0.94, green: 0.85, blue: 0.83)
        }
    }
}

private struct DiscoverBooksHeader: View {
    @Binding var selectedLayout: DiscoverBookLayout

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text("All books")
                .font(.title3.weight(.bold))
                .foregroundStyle(DiscoverPalette.ink)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)

            Menu {
                ForEach(DiscoverBookLayout.allCases) { layout in
                    Button {
                        selectedLayout = layout
                    } label: {
                        Label {
                            HStack {
                                Text(layout.title)
                                if selectedLayout == layout {
                                    Image(systemName: "checkmark")
                                }
                            }
                        } icon: {
                            Image(systemName: layout.symbol)
                        }
                    }
                    .accessibilityAddTraits(selectedLayout == layout ? .isSelected : [])
                }
            } label: {
                Label(selectedLayout.title, systemImage: selectedLayout.symbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DiscoverPalette.accentDark)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(DiscoverPalette.card, in: Capsule())
                    .overlay {
                        Capsule().stroke(DiscoverPalette.line, lineWidth: 1)
                    }
            }
            .accessibilityLabel("Book layout")
            .accessibilityValue(Text(selectedLayout.title))
        }
    }
}

private struct DiscoverResultsSection: View {
    let state: DiscoverViewModel.LoadState
    let layout: DiscoverBookLayout
    let books: [DiscoverBook]
    let downloadingIDs: Set<String>
    let isLoadingNextPage: Bool
    let hasNextPage: Bool
    let paginationErrorMessage: String?
    let buttonTitle: (DiscoverBook) -> String
    let action: (DiscoverBook) -> Void
    let retry: () -> Void
    let loadMore: () -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        switch state {
        case .idle, .loading:
            DiscoverLoadingGrid(columns: columns)
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn’t Load Books", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again", action: retry)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
        case .empty:
            ContentUnavailableView(
                "No downloadable EPUBs found",
                systemImage: "book.closed",
                description: Text("Try another title, author, topic, or category. Search currently covers the 15 latest Standard Ebooks releases.")
            )
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
        case .loaded:
            DiscoverBooksLayout(
                layout: layout,
                books: books,
                downloadingIDs: downloadingIDs,
                buttonTitle: buttonTitle,
                action: action
            )

            DiscoverPaginationFooter(
                isLoading: isLoadingNextPage,
                hasNextPage: hasNextPage,
                errorMessage: paginationErrorMessage,
                loadMore: loadMore
            )
        }
    }
}

private struct DiscoverBooksLayout: View {
    let layout: DiscoverBookLayout
    let books: [DiscoverBook]
    let downloadingIDs: Set<String>
    let buttonTitle: (DiscoverBook) -> String
    let action: (DiscoverBook) -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        switch layout {
        case .gallery:
            LazyVGrid(columns: columns, alignment: .leading, spacing: 20) {
                ForEach(books) { book in
                    DiscoverBookGalleryCard(
                        book: book,
                        buttonTitle: buttonTitle(book),
                        isLoading: downloadingIDs.contains(book.id)
                    ) {
                        action(book)
                    }
                }
            }
        case .rows:
            LazyVStack(spacing: 12) {
                ForEach(books) { book in
                    DiscoverBookRowCard(
                        book: book,
                        buttonTitle: buttonTitle(book),
                        isLoading: downloadingIDs.contains(book.id)
                    ) {
                        action(book)
                    }
                }
            }
        case .compact:
            LazyVStack(spacing: 8) {
                ForEach(books) { book in
                    DiscoverBookCompactCard(
                        book: book,
                        buttonTitle: buttonTitle(book),
                        isLoading: downloadingIDs.contains(book.id)
                    ) {
                        action(book)
                    }
                }
            }
        }
    }
}

private struct DiscoverBookGalleryCard: View {
    let book: DiscoverBook
    let buttonTitle: String
    let isLoading: Bool
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { geometry in
                DiscoverCover(book: book, width: geometry.size.width)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
            }
            .aspectRatio(4 / 5, contentMode: .fit)
            .clipped()
            .accessibilityHidden(true)

            Text(book.title)
                .font(.headline)
                .foregroundStyle(DiscoverPalette.ink)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2, reservesSpace: true)

            Text(book.author)
                .font(.subheadline)
                .foregroundStyle(DiscoverPalette.muted)
                .lineLimit(2, reservesSpace: true)

            Spacer(minLength: 0)

            DiscoverBookActionButton(
                title: buttonTitle,
                bookTitle: book.title,
                isLoading: isLoading,
                isUnavailable: book.epubURL == nil && book.externalURL == nil,
                compact: false,
                action: action
            )
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(DiscoverPalette.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(DiscoverPalette.line, lineWidth: 1)
        }
    }
}

private struct DiscoverBookRowCard: View {
    let book: DiscoverBook
    let buttonTitle: String
    let isLoading: Bool
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            cover
            details
        }
        .padding(12)
        .background(DiscoverPalette.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(DiscoverPalette.line, lineWidth: 1)
        }
    }

    private var cover: some View {
        DiscoverCover(book: book, width: dynamicTypeSize.isAccessibilitySize ? 88 : 108)
            .frame(
                width: dynamicTypeSize.isAccessibilitySize ? 88 : 108,
                height: dynamicTypeSize.isAccessibilitySize ? 110 : 135
            )
            .clipped()
            .accessibilityHidden(true)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 10) {
            bookText
            actionButton
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var bookText: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(book.title)
                .font(.headline)
                .foregroundStyle(DiscoverPalette.ink)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2, reservesSpace: true)
            Text(book.author)
                .font(.subheadline)
                .foregroundStyle(DiscoverPalette.muted)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1, reservesSpace: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var actionButton: some View {
        DiscoverBookActionButton(
            title: buttonTitle,
            bookTitle: book.title,
            isLoading: isLoading,
            isUnavailable: book.epubURL == nil && book.externalURL == nil,
            compact: false,
            action: action
        )
    }
}

private struct DiscoverBookCompactCard: View {
    let book: DiscoverBook
    let buttonTitle: String
    let isLoading: Bool
    let action: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 12) {
            cover
            bookText
            actionButton
        }
        .padding(10)
        .background(DiscoverPalette.card, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(DiscoverPalette.line, lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.04), radius: 6, y: 3)
    }

    private var cover: some View {
        DiscoverCover(book: book, width: dynamicTypeSize.isAccessibilitySize ? 64 : 72)
            .frame(
                width: dynamicTypeSize.isAccessibilitySize ? 64 : 72,
                height: dynamicTypeSize.isAccessibilitySize ? 80 : 90
            )
            .clipped()
            .accessibilityHidden(true)
    }

    private var bookText: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(book.title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DiscoverPalette.ink)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 3 : 2, reservesSpace: true)
            Text(book.author)
                .font(.caption)
                .foregroundStyle(DiscoverPalette.muted)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1, reservesSpace: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var actionButton: some View {
        DiscoverBookActionButton(
            title: buttonTitle,
            bookTitle: book.title,
            isLoading: isLoading,
            isUnavailable: book.epubURL == nil && book.externalURL == nil,
            compact: true,
            action: action
        )
    }
}

private struct DiscoverBookActionButton: View {
    let title: String
    let bookTitle: String
    let isLoading: Bool
    let isUnavailable: Bool
    let compact: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if isLoading {
                ProgressView()
                    .tint(.white)
            } else {
                Label(title, systemImage: symbol)
                    .lineLimit(1)
            }
        }
        .font((compact ? Font.caption : Font.subheadline).weight(.semibold))
        .foregroundStyle(.white)
        .padding(.horizontal, compact ? 12 : 14)
        .frame(maxWidth: compact ? nil : .infinity)
        .frame(minHeight: 44)
        .background(isUnavailable ? DiscoverPalette.muted : DiscoverPalette.accentDark, in: Capsule())
        .disabled(isLoading || isUnavailable)
        .accessibilityLabel("\(title) \(bookTitle)")
        .accessibilityValue(isLoading ? "Downloading" : "")
    }

    private var symbol: String {
        if isUnavailable {
            return "xmark"
        }
        switch title {
        case "Open":
            return "book"
        case "Read Free":
            return "book"
        case "Buy":
            return "cart"
        case "Details":
            return "info.circle"
        default:
            return "arrow.down"
        }
    }
}

private struct DiscoverCover: View {
    let book: DiscoverBook?
    let width: CGFloat?

    var body: some View {
        Group {
            if let book {
                AsyncImage(url: book.coverURL) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        DiscoverFallbackCover(title: book.title, author: book.author)
                    }
                }
            } else {
                DiscoverFallbackCover(title: "Pride and Prejudice", author: "Jane Austen")
            }
        }
        .frame(width: width)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .clipped()
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityLabel(book.map { "\($0.title) by \($0.author)" } ?? "Book cover")
    }
}

private struct DiscoverFallbackCover: View {
    let title: String
    let author: String

    var body: some View {
        ZStack {
            Color(red: 0.10, green: 0.16, blue: 0.29)
            VStack(spacing: 8) {
                Rectangle()
                    .frame(width: 34, height: 2)
                Text(title)
                    .font(.system(.headline, design: .serif, weight: .bold))
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                Rectangle()
                    .frame(width: 34, height: 2)
                Text(author)
                    .font(.caption2)
                    .lineLimit(2)
            }
            .foregroundStyle(Color(red: 0.91, green: 0.83, blue: 0.60))
            .padding(12)
        }
    }
}

private struct DiscoverLoadingGrid: View {
    let columns: [GridItem]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 20) {
            ForEach(0..<6, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 10) {
                    RoundedRectangle(cornerRadius: 14)
                        .fill(DiscoverPalette.skeleton)
                        .aspectRatio(4 / 5, contentMode: .fit)
                    Capsule()
                        .fill(DiscoverPalette.skeleton)
                        .frame(width: 120, height: 14)
                    Capsule()
                        .fill(DiscoverPalette.skeleton)
                        .frame(width: 80, height: 12)
                }
                .redacted(reason: .placeholder)
            }
        }
        .accessibilityLabel("Loading books")
    }
}

private struct DiscoverPaginationFooter: View {
    let isLoading: Bool
    let hasNextPage: Bool
    let errorMessage: String?
    let loadMore: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            if isLoading {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Loading more books…")
                }
                .foregroundStyle(DiscoverPalette.muted)
            } else if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Try loading more", action: loadMore)
            } else if hasNextPage {
                Color.clear
                    .frame(height: 1)
                    .onAppear(perform: loadMore)
            } else {
                Text("That’s all for now. New books land here.")
                    .font(.subheadline)
                    .foregroundStyle(DiscoverPalette.muted)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 24)
    }
}

private struct DiscoverAttributionView: View {
    var body: some View {
        VStack(spacing: 6) {
            Text("The latest public-domain EPUB releases are provided by Standard Ebooks.")
                .font(.caption)
                .foregroundStyle(DiscoverPalette.muted)
                .multilineTextAlignment(.center)

            HStack(spacing: 20) {
                Link("Standard Ebooks", destination: URL(string: "https://standardebooks.org")!)
                Link(
                    "Ebook feeds",
                    destination: URL(string: "https://standardebooks.org/feeds")!
                )
            }
            .font(.caption)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct DiscoverFilterSheet: View {
    @State private var selectedSort: DiscoverSort
    @State private var selectedCategory: DiscoverCategory?
    let apply: (DiscoverSort, DiscoverCategory?) -> Void

    init(
        selectedSort: DiscoverSort,
        selectedCategory: DiscoverCategory?,
        apply: @escaping (DiscoverSort, DiscoverCategory?) -> Void
    ) {
        _selectedSort = State(initialValue: selectedSort)
        _selectedCategory = State(initialValue: selectedCategory)
        self.apply = apply
    }

    var body: some View {
        NavigationStack {
            Form {
                Picker("Sort", selection: $selectedSort) {
                    ForEach(DiscoverSort.allCases) { sort in
                        Text(sort.rawValue).tag(sort)
                    }
                }

                Picker("Category", selection: $selectedCategory) {
                    Text("All categories").tag(DiscoverCategory?.none)
                    ForEach(DiscoverCategory.allCases) { category in
                        Text(category.rawValue).tag(Optional(category))
                    }
                }
            }
            .navigationTitle("Filters")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        apply(selectedSort, selectedCategory)
                    }
                }
            }
        }
    }
}

private enum DiscoverPalette {
    static let background = AppTheme.background
    static let card = AppTheme.elevatedSurface
    static let ink = AppTheme.primaryText
    static let muted = AppTheme.secondaryText
    static let line = AppTheme.divider
    static let accent = Color(red: 0.231, green: 0.420, blue: 0.314)
    static let accentDark = AppTheme.accentText
    static let track = AppTheme.subtleFill
    static let skeleton = AppTheme.subtleFill
}

import SwiftUI

private enum NotesGrouping: String, CaseIterable, Identifiable {
    case books = "By book"
    case recent = "Recent"

    var id: Self { self }
}

private enum NotesFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case highlights = "Highlights"
    case notes = "My Notes"
    case bookmarks = "Bookmarks"

    var id: Self { self }

    func includes(_ note: BookNote) -> Bool {
        switch self {
        case .all: true
        case .highlights: note.kind == .highlight
        case .notes: note.kind == .note
        case .bookmarks: note.kind == .bookmark
        }
    }
}

struct NotesView: View {
    @Environment(HomeViewModel.self) private var viewModel
    @Environment(AuthenticationGate.self) private var authenticationGate
    @EnvironmentObject private var authViewModel: AuthViewModel

    @State private var searchText = ""
    @State private var grouping: NotesGrouping = .books
    @State private var selectedFilter: NotesFilter = .all
    @State private var reviewIndex = 0
    @State private var notePendingDeletion: BookNote?
    @State private var deletionNotice: String?

    private var searchResults: [BookNote] {
        let term = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return [] }
        return filteredNotes.filter { note in
            note.text.localizedStandardContains(term)
                || note.chapterTitle?.localizedStandardContains(term) == true
                || viewModel.book(for: note.bookID)?.title.localizedStandardContains(term) == true
                || viewModel.book(for: note.bookID)?.author.localizedStandardContains(term) == true
        }
    }

    private var highlightedNotes: [BookNote] {
        viewModel.sortedNotes.filter { $0.kind == .highlight }
    }

    private var filteredNotes: [BookNote] {
        viewModel.sortedNotes.filter(selectedFilter.includes)
    }

    private var booksWithNotes: [Book] {
        let noteBookIDs = Set(filteredNotes.map(\.bookID))
        return viewModel.books
            .filter { noteBookIDs.contains($0.id) }
            .sorted { first, second in
                latestNoteDate(for: first.id) > latestNoteDate(for: second.id)
            }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 0) {
                    NotesHeader(exportText: exportText)
                    NotesSearchBar(searchText: $searchText)
                        .padding(.top, 16)

                    NotesMainFilterBar(
                        selection: $selectedFilter,
                        notes: viewModel.sortedNotes
                    )
                    .padding(.top, 16)

                    if viewModel.sortedNotes.isEmpty {
                        NotesEmptyState(
                            canContinueReading: viewModel.currentlyReading != nil,
                            onContinue: continueReading
                        )
                        .padding(.top, 20)
                    } else if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        NotesSearchResults(
                            notes: searchResults,
                            books: viewModel.books,
                            onOpen: openNote,
                            onDelete: { notePendingDeletion = $0 }
                        )
                        .padding(.top, 24)
                    } else {
                        if (selectedFilter == .all || selectedFilter == .highlights),
                           !highlightedNotes.isEmpty {
                            DailyReviewCard(
                                note: highlightedNotes[reviewIndex % highlightedNotes.count],
                                book: viewModel.book(
                                    for: highlightedNotes[reviewIndex % highlightedNotes.count].bookID
                                ),
                                position: (reviewIndex % highlightedNotes.count) + 1,
                                total: highlightedNotes.count,
                                onOpen: openNote,
                                onNext: { reviewIndex = (reviewIndex + 1) % highlightedNotes.count }
                            )
                            .padding(.top, 20)
                        }

                        NotesGroupingPicker(selection: $grouping)
                            .padding(.top, 24)

                        if grouping == .books {
                            NotesBookList(
                                books: booksWithNotes,
                                notes: filteredNotes
                            )
                            .padding(.top, 14)
                        } else {
                            NotesCardList(
                                notes: filteredNotes,
                                books: viewModel.books,
                                showsBook: true,
                                onOpen: openNote,
                                onDelete: { notePendingDeletion = $0 }
                            )
                            .padding(.top, 14)
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 110)
            }
            .background(NotesPalette.background)
            .navigationBarHidden(true)
            .overlay(alignment: .bottom) {
                if let deletionNotice {
                    NotesDeletionToast(message: deletionNotice)
                        .padding(.bottom, 96)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .confirmationDialog(
                "Delete this saved item?",
                isPresented: Binding(
                    get: { notePendingDeletion != nil },
                    set: { if !$0 { notePendingDeletion = nil } }
                ),
                titleVisibility: .visible
            ) {
                if let note = notePendingDeletion {
                    Button("Delete \(note.kind.displayName)", role: .destructive) {
                        delete(note)
                    }
                }
                Button("Cancel", role: .cancel) {
                    notePendingDeletion = nil
                }
            } message: {
                Text("This will remove it from this device and your synced library.")
            }
            .navigationDestination(for: Book.self) { book in
                BookNotesDetailView(book: book)
            }
            .sheet(
                isPresented: Binding(
                    get: { authenticationGate.shouldPresentNoteComposer },
                    set: { authenticationGate.shouldPresentNoteComposer = $0 }
                )
            ) {
                NoteComposerView(books: viewModel.books) { note in
                    viewModel.addNote(note)
                }
            }
        }
    }

    private var exportText: String {
        viewModel.sortedNotes.compactMap { note in
            guard let book = viewModel.book(for: note.bookID) else { return nil }
            let location = note.chapterTitle ?? "Page \(note.page)"
            return "## \(book.title)\n\(note.kind.displayName) · \(location)\n\n\(note.text)"
        }.joined(separator: "\n\n---\n\n")
    }

    private func latestNoteDate(for bookID: Book.ID) -> Date {
        viewModel.sortedNotes.first { $0.bookID == bookID }?.createdAt ?? .distantPast
    }

    private func openBook(_ book: Book?) {
        guard let book else { return }
        authenticationGate.perform(.read(book), isAuthenticated: authViewModel.isSignedIn)
    }

    private func openNote(_ book: Book?, note: BookNote) {
        guard let book else { return }
        authenticationGate.perform(
            .readNote(book, note),
            isAuthenticated: authViewModel.isSignedIn
        )
    }

    private func continueReading() {
        openBook(viewModel.currentlyReading?.book)
    }

    private func delete(_ note: BookNote) {
        viewModel.deleteNote(note)
        notePendingDeletion = nil
        let message = "\(note.kind.displayName) deleted"
        withAnimation { deletionNotice = message }
        Task {
            try? await Task.sleep(for: .seconds(2))
            guard deletionNotice == message else { return }
            withAnimation { deletionNotice = nil }
        }
    }
}

private enum NotesPalette {
    static let background = AppTheme.background
    static let ink = AppTheme.primaryText
    static let muted = AppTheme.secondaryText
    static let green = Color(red: 0.18, green: 0.42, blue: 0.31)
    static let greenSoft = AppTheme.subtleFill
    static let chip = AppTheme.subtleFill
    static let highlight = Color(red: 0.97, green: 0.89, blue: 0.63)
}

private struct NotesHeader: View {
    let exportText: String

    var body: some View {
        HStack {
            Text("Notes")
                .font(.largeTitle.bold())
                .foregroundStyle(NotesPalette.ink)
            Spacer()
            ShareLink(item: exportText) {
                Image(systemName: "square.and.arrow.up")
                    .font(.headline)
                    .foregroundStyle(NotesPalette.ink)
                    .frame(width: 44, height: 44)
                    .background(AppTheme.surface, in: Circle())
            }
            .disabled(exportText.isEmpty)
            .accessibilityLabel("Export all notes")
        }
    }
}

private struct NotesSearchBar: View {
    @Binding var searchText: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(NotesPalette.muted)
            TextField(
                "",
                text: $searchText,
                prompt: Text("Search highlights and notes…")
                    .foregroundStyle(NotesPalette.muted)
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(NotesPalette.muted)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 50)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 14))
    }
}

private struct DailyReviewCard: View {
    let note: BookNote
    let book: Book?
    let position: Int
    let total: Int
    let onOpen: (Book?, BookNote) -> Void
    let onNext: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("DAILY REVIEW", systemImage: "arrow.counterclockwise")
                    .font(.caption2.bold())
                    .kerning(1.3)
                Spacer()
                Text("\(position) of \(total)")
                    .font(.caption)
            }
            .foregroundStyle(Color.white.opacity(0.82))

            Text("“\(note.text)”")
                .font(.title3)
                .fontDesign(.serif)
                .lineSpacing(4)

            Text(sourceText)
                .font(.caption)
                .foregroundStyle(Color.white.opacity(0.82))

            HStack(spacing: 10) {
                Button {
                    onOpen(book, note)
                } label: {
                    Text("Open in book")
                        .font(.subheadline.bold())
                        .foregroundStyle(AppTheme.accentText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(AppTheme.surface, in: Capsule())
                }
                .buttonStyle(.plain)

                Button("Next", action: onNext)
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(height: 42)
                    .background(.white.opacity(0.16), in: Capsule())
                    .buttonStyle(.plain)
            }
        }
        .padding(20)
        .foregroundStyle(.white)
        .background(NotesPalette.green, in: RoundedRectangle(cornerRadius: 22))
    }

    private var sourceText: String {
        guard let book else { return note.createdAt.formatted(.relative(presentation: .named)) }
        return "\(book.title) · \(book.author) · \(note.createdAt.formatted(.relative(presentation: .named)))"
    }
}

private struct NotesGroupingPicker: View {
    @Binding var selection: NotesGrouping

    var body: some View {
        HStack(spacing: 3) {
            ForEach(NotesGrouping.allCases) { grouping in
                Button {
                    selection = grouping
                } label: {
                    Text(grouping.rawValue)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selection == grouping ? NotesPalette.ink : NotesPalette.muted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background(
                            selection == grouping ? AppTheme.surface : Color.clear,
                            in: RoundedRectangle(cornerRadius: 9)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == grouping ? .isSelected : [])
            }
        }
        .padding(3)
        .background(NotesPalette.chip, in: RoundedRectangle(cornerRadius: 12))
    }
}

private struct NotesMainFilterBar: View {
    @Binding var selection: NotesFilter
    let notes: [BookNote]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(NotesFilter.allCases) { filter in
                    Button {
                        selection = filter
                    } label: {
                        HStack(spacing: 6) {
                            Text(filter.rawValue)
                            Text("\(notes.filter(filter.includes).count)")
                                .font(.caption2.bold())
                                .foregroundStyle(
                                    selection == filter
                                        ? Color.white.opacity(0.7)
                                        : NotesPalette.muted
                                )
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selection == filter ? .white : NotesPalette.ink)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(
                            selection == filter ? NotesPalette.green : AppTheme.surface,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == filter ? .isSelected : [])
                }
            }
        }
    }
}

private struct NotesBookList: View {
    let books: [Book]
    let notes: [BookNote]

    var body: some View {
        LazyVStack(spacing: 10) {
            ForEach(books) { book in
                NavigationLink(value: book) {
                    NotesBookRow(
                        book: book,
                        notes: notes.filter { $0.bookID == book.id }
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

private struct NotesBookRow: View {
    let book: Book
    let notes: [BookNote]

    var body: some View {
        HStack(spacing: 14) {
            LibraryCoverView(book: book, showsFormatBadge: false)
                .frame(width: 48, height: 70)

            VStack(alignment: .leading, spacing: 5) {
                Text(book.title)
                    .font(.headline)
                    .foregroundStyle(NotesPalette.ink)
                    .lineLimit(1)
                Text("\(book.author) · last added \(latestDate.formatted(.relative(presentation: .named)))")
                    .font(.caption)
                    .foregroundStyle(NotesPalette.muted)
                    .lineLimit(1)
                HStack(spacing: 12) {
                    countLabel("highlighter", count: notes.filter { $0.kind == .highlight }.count)
                    countLabel("pencil", count: notes.filter { $0.kind == .note }.count)
                    countLabel("bookmark", count: notes.filter { $0.kind == .bookmark }.count)
                }
                .font(.caption)
                .foregroundStyle(NotesPalette.muted)
            }

            Spacer(minLength: 2)
            Image(systemName: "chevron.right")
                .foregroundStyle(NotesPalette.muted.opacity(0.65))
        }
        .padding(14)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }

    private var latestDate: Date {
        notes.map(\.createdAt).max() ?? .now
    }

    @ViewBuilder
    private func countLabel(_ image: String, count: Int) -> some View {
        if count > 0 {
            Label("\(count)", systemImage: image)
        }
    }
}

private struct NotesCardList: View {
    let notes: [BookNote]
    let books: [Book]
    let showsBook: Bool
    let onOpen: (Book?, BookNote) -> Void
    let onDelete: (BookNote) -> Void

    var body: some View {
        LazyVStack(spacing: 10) {
            ForEach(notes) { note in
                let book = books.first { $0.id == note.bookID }
                NoteCard(
                    note: note,
                    book: book,
                    showsBook: showsBook,
                    onOpen: { onOpen(book, note) },
                    onDelete: { onDelete(note) }
                )
            }
        }
    }
}

private struct NoteCard: View {
    let note: BookNote
    let book: Book?
    let showsBook: Bool
    let onOpen: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(metadata)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(NotesPalette.muted)
                    .lineLimit(1)
                Spacer()
                Menu {
                    Button("Open in book", systemImage: "book", action: onOpen)
                    ShareLink(item: shareText) {
                        Label("Share", systemImage: "square.and.arrow.up")
                    }
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        onDelete()
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(NotesPalette.muted)
                        .frame(width: 34, height: 34)
                }
                .accessibilityLabel("More actions")
            }

            if note.kind == .bookmark {
                Label(note.text, systemImage: "bookmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(NotesPalette.ink)
            } else if note.kind == .highlight {
                Text(note.text)
                    .font(.body)
                    .fontDesign(.serif)
                    .lineSpacing(4)
                    .padding(.horizontal, 3)
                    .background(NotesPalette.highlight)
            } else {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "pencil")
                        .foregroundStyle(NotesPalette.muted)
                    Text(note.text)
                        .font(.subheadline)
                        .foregroundStyle(Color(red: 0.24, green: 0.24, blue: 0.22))
                }
                .padding(12)
                .background(
                    Color(red: 0.965, green: 0.957, blue: 0.925),
                    in: RoundedRectangle(cornerRadius: 12)
                )
            }

            HStack {
                Text(note.createdAt.formatted(.relative(presentation: .named)))
                    .font(.caption)
                    .foregroundStyle(NotesPalette.muted)
                Spacer()
                Button(action: onOpen) {
                    Label("Open in book", systemImage: "chevron.right")
                        .labelStyle(.titleAndIcon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AppTheme.accentText)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 18))
    }

    private var metadata: String {
        let location = note.chapterTitle ?? "p. \(note.page)"
        guard showsBook, let book else { return location }
        return "\(book.title) · \(location)"
    }

    private var shareText: String {
        "\(book?.title ?? "Book") · \(metadata)\n\n\(note.text)"
    }
}

private struct NotesSearchResults: View {
    let notes: [BookNote]
    let books: [Book]
    let onOpen: (Book?, BookNote) -> Void
    let onDelete: (BookNote) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Results")
                    .font(.title3.bold())
                Spacer()
                Text("\(notes.count) found")
                    .font(.subheadline)
                    .foregroundStyle(NotesPalette.muted)
            }
            if notes.isEmpty {
                ContentUnavailableView(
                    "No matching notes",
                    systemImage: "magnifyingglass",
                    description: Text("Search inside highlights, notes, bookmarks, titles, and authors.")
                )
                .frame(maxWidth: .infinity)
                .padding(.top, 30)
            } else {
                NotesCardList(
                    notes: notes,
                    books: books,
                    showsBook: true,
                    onOpen: onOpen,
                    onDelete: onDelete
                )
            }
        }
    }
}

private struct BookNotesDetailView: View {
    @Environment(HomeViewModel.self) private var viewModel
    @Environment(AuthenticationGate.self) private var authenticationGate
    @EnvironmentObject private var authViewModel: AuthViewModel

    let book: Book
    @State private var filter: NotesFilter = .all
    @State private var notePendingDeletion: BookNote?
    @State private var deletionNotice: String?

    private var allNotes: [BookNote] {
        viewModel.sortedNotes.filter { $0.bookID == book.id }
    }

    private var visibleNotes: [BookNote] {
        allNotes.filter(filter.includes).sorted { $0.page < $1.page }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 16) {
                    LibraryCoverView(book: book, showsFormatBadge: false)
                        .frame(width: 64, height: 94)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(book.title)
                            .font(.title2.bold())
                        Text("\(book.author) · \(allNotes.count) saved")
                            .font(.subheadline)
                            .foregroundStyle(NotesPalette.muted)
                    }
                }

                NotesDetailFilters(
                    selection: $filter,
                    notes: allNotes
                )

                Text("In page order")
                    .font(.subheadline)
                    .foregroundStyle(NotesPalette.muted)

                NotesCardList(
                    notes: visibleNotes,
                    books: [book],
                    showsBook: false,
                    onOpen: { _, note in openBook(note) },
                    onDelete: { notePendingDeletion = $0 }
                )
            }
            .padding(20)
            .padding(.bottom, 40)
        }
        .background(NotesPalette.background)
        .navigationTitle("Notes")
        .navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) {
            if let deletionNotice {
                NotesDeletionToast(message: deletionNotice)
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .confirmationDialog(
            "Delete this saved item?",
            isPresented: Binding(
                get: { notePendingDeletion != nil },
                set: { if !$0 { notePendingDeletion = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let note = notePendingDeletion {
                Button("Delete \(note.kind.displayName)", role: .destructive) {
                    delete(note)
                }
            }
            Button("Cancel", role: .cancel) { notePendingDeletion = nil }
        } message: {
            Text("This will remove it from this device and your synced library.")
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: exportText) {
                    Label("Export", systemImage: "square.and.arrow.up")
                }
            }
        }
    }

    private var exportText: String {
        allNotes.map {
            "\($0.kind.displayName) · \($0.chapterTitle ?? "Page \($0.page)")\n\n\($0.text)"
        }.joined(separator: "\n\n---\n\n")
    }

    private func openBook(_ note: BookNote) {
        authenticationGate.perform(
            .readNote(book, note),
            isAuthenticated: authViewModel.isSignedIn
        )
    }

    private func delete(_ note: BookNote) {
        viewModel.deleteNote(note)
        notePendingDeletion = nil
        let message = "\(note.kind.displayName) deleted"
        withAnimation { deletionNotice = message }
        Task {
            try? await Task.sleep(for: .seconds(2))
            guard deletionNotice == message else { return }
            withAnimation { deletionNotice = nil }
        }
    }
}

private struct NotesDetailFilters: View {
    @Binding var selection: NotesFilter
    let notes: [BookNote]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(NotesFilter.allCases) { filter in
                    Button {
                        selection = filter
                    } label: {
                        HStack(spacing: 6) {
                            Text(filter.rawValue)
                            Text("\(notes.filter(filter.includes).count)")
                                .font(.caption2.bold())
                                .foregroundStyle(
                                    selection == filter
                                        ? Color.white.opacity(0.7)
                                        : NotesPalette.muted
                                )
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(selection == filter ? .white : NotesPalette.ink)
                        .padding(.horizontal, 14)
                        .frame(height: 36)
                        .background(
                            selection == filter ? NotesPalette.green : AppTheme.surface,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct NotesEmptyState: View {
    let canContinueReading: Bool
    let onContinue: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            NotesSelectionDemo()

            VStack(spacing: 6) {
                Text("Your highlights live here")
                    .font(.title3.bold())
                Text("Mark the lines worth keeping while you read. KhojiBook collects them by book so you can find and review them later.")
                    .font(.subheadline)
                    .foregroundStyle(NotesPalette.muted)
                    .multilineTextAlignment(.center)
            }

            VStack(alignment: .leading, spacing: 12) {
                NotesStep(number: 1, text: "Open any book or PDF")
                NotesStep(number: 2, text: "Press and hold on text, then drag to select")
                NotesStep(number: 3, text: "Tap Highlight or Note")
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if canContinueReading {
                Button(action: onContinue) {
                    Label("Continue reading", systemImage: "play.fill")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(NotesPalette.green, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(20)
        .background(AppTheme.surface, in: RoundedRectangle(cornerRadius: 22))
    }
}

private struct NotesDeletionToast: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "checkmark.circle.fill")
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .frame(minHeight: 46)
            .background(NotesPalette.green, in: Capsule())
            .shadow(color: .black.opacity(0.18), radius: 10, y: 5)
            .accessibilityLabel(message)
    }
}

private struct NotesSelectionDemo: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 0) {
                Text("Highlight").padding(.horizontal, 8)
                Divider().frame(height: 16)
                Text("Note").padding(.horizontal, 8)
                Divider().frame(height: 16)
                Text("Copy").padding(.horizontal, 8)
            }
            .font(.caption.bold())
            .foregroundStyle(.white)
            .padding(.vertical, 7)
            .background(NotesPalette.green, in: RoundedRectangle(cornerRadius: 10))
            .frame(maxWidth: .infinity)

            ForEach(0..<5, id: \.self) { line in
                Capsule()
                    .fill(line == 1 || line == 2 ? NotesPalette.highlight : AppTheme.subtleFill)
                    .frame(maxWidth: line == 4 ? 180 : .infinity)
                    .frame(height: line == 1 || line == 2 ? 10 : 7)
            }
        }
        .padding(16)
        .background(
            Color(red: 0.985, green: 0.98, blue: 0.96),
            in: RoundedRectangle(cornerRadius: 14)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .stroke(AppTheme.divider)
        }
    }
}

private struct NotesStep: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(spacing: 12) {
            Text("\(number)")
                .font(.caption.bold())
                .foregroundStyle(AppTheme.accentText)
                .frame(width: 26, height: 26)
                .background(NotesPalette.greenSoft, in: Circle())
            Text(text)
                .font(.subheadline)
                .foregroundStyle(AppTheme.primaryText)
        }
    }
}

private struct NoteComposerView: View {
    let books: [Book]
    let onSave: (BookNote) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedBookID: Book.ID?
    @State private var text = ""
    @State private var page = "1"
    @State private var kind: BookNote.Kind = .note

    var body: some View {
        NavigationStack {
            Form {
                Picker("Book", selection: $selectedBookID) {
                    Text("Select a book").tag(nil as Book.ID?)
                    ForEach(books) { book in
                        Text(book.title).tag(book.id as Book.ID?)
                    }
                }
                Picker("Type", selection: $kind) {
                    ForEach(BookNote.Kind.allCases, id: \.self) { kind in
                        Text(kind.displayName).tag(kind)
                    }
                }
                TextField("Page", text: $page)
                    .keyboardType(.numberPad)
                TextField("Note", text: $text, axis: .vertical)
                    .lineLimit(4...8)
            }
            .navigationTitle("New Note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        guard let selectedBookID else { return }
                        onSave(
                            BookNote(
                                bookID: selectedBookID,
                                text: text.trimmingCharacters(in: .whitespacesAndNewlines),
                                page: Int(page) ?? 1,
                                kind: kind
                            )
                        )
                        dismiss()
                    }
                    .disabled(
                        selectedBookID == nil
                            || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                }
            }
        }
    }
}

#Preview {
    NotesView()
        .environment(HomeViewModel())
        .environment(AuthenticationGate())
        .environmentObject(AuthViewModel())
}

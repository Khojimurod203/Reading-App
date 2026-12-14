#if canImport(ReadiumNavigator) && canImport(ReadiumShared) && canImport(ReadiumStreamer)
import ReadiumNavigator
import ReadiumShared
import ReadiumStreamer
import SwiftUI
import UIKit

@MainActor
@Observable
final class EPUBReaderModel {
    struct Chapter: Identifiable {
        let id = UUID()
        let level: Int
        let link: ReadiumShared.Link
    }

    enum State {
        case loading
        case ready
        case failed(String)
    }

    private(set) var state: State = .loading
    private(set) var chapters: [Chapter] = []
    private(set) var navigator: EPUBNavigatorViewController?
    var showsContents = false
    var noteText = ""
    var showsNoteEditor = false

    private let book: Book
    private let library: HomeViewModel
    private let initialLocatorJSON: String?
    private let focusedNoteID: BookNote.ID?
    private let delegate = EPUBReaderDelegate()
    private var pendingNoteLocator: Locator?
    private var latestLocator: Locator?
    /// True when the end of the publication is visible on screen.
    private var isAtEndOfPublication = false

    var isCurrentLocationBookmarked: Bool {
        guard let json = try? latestLocator?.jsonString() else { return false }
        return library.notes.contains {
            $0.bookID == book.id
                && $0.kind == .bookmark
                && $0.locatorJSON == json
        }
    }

    init(
        book: Book,
        library: HomeViewModel,
        initialLocatorJSON: String? = nil,
        focusedNoteID: BookNote.ID? = nil
    ) {
        self.book = book
        self.library = library
        self.initialLocatorJSON = initialLocatorJSON
        self.focusedNoteID = focusedNoteID
    }

    func load() async {
        guard navigator == nil else { return }
        state = .loading

        do {
            let fileURL = try await library.documentURL(for: book)
            guard let readiumURL = FileURL(url: fileURL) else {
                throw EPUBReaderError.invalidFile
            }

            let httpClient = DefaultHTTPClient()
            let assetRetriever = AssetRetriever(httpClient: httpClient)
            let opener = PublicationOpener(
                parser: DefaultPublicationParser(
                    httpClient: httpClient,
                    assetRetriever: assetRetriever,
                    pdfFactory: DefaultPDFDocumentFactory()
                ),
                contentProtections: []
            )
            let asset = try await assetRetriever.retrieve(url: readiumURL).get()
            let publication = try await opener.open(
                asset: asset,
                allowUserInteraction: false,
                sender: nil
            ).get()

            guard !publication.isRestricted else {
                throw EPUBReaderError.restricted
            }
            guard !publication.readingOrder.isEmpty else {
                throw EPUBReaderError.missingReadingOrder
            }

            let initialLocation = requestedOrRestoredLocator(in: publication)
            latestLocator = initialLocation
            let navigator = try EPUBNavigatorViewController(
                publication: publication,
                initialLocation: initialLocation,
                config: .init(
                    preferences: readerPreferences(),
                    editingActions: EditingAction.defaultActions,
                    disablePageTurnsWhileScrolling: false
                )
            )
            delegate.onLocationChanged = { [weak self] locator in
                self?.latestLocator = locator
                self?.saveProgress(locator)
            }
            delegate.onViewportChanged = { [weak self] viewport in
                self?.updateEndOfPublication(viewport)
            }
            navigator.delegate = delegate
            self.navigator = navigator

            let contents = (try? await publication.tableOfContents().get()) ?? []
            chapters = flatten(contents.isEmpty ? publication.readingOrder : contents)
            applySavedHighlights()
            state = .ready
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func go(to chapter: Chapter) {
        guard let navigator else { return }
        showsContents = false
        Task {
            _ = await navigator.go(to: chapter.link, options: .init(animated: true))
        }
    }

    func addHighlight() {
        guard
            let navigator,
            let selection = navigator.currentSelection,
            let json = try? selection.locator.jsonString()
        else { return }

        let note = BookNote(
            bookID: book.id,
            text: selection.locator.text.highlight ?? "Highlight",
            page: 1,
            kind: .highlight,
            locatorJSON: json,
            chapterTitle: selection.locator.title
        )
        library.addNote(note)
        navigator.clearSelection()
        applySavedHighlights()
    }

    func beginNote() {
        guard let selection = navigator?.currentSelection else { return }
        pendingNoteLocator = selection.locator
        noteText = selection.locator.text.highlight ?? ""
        showsNoteEditor = true
    }

    func addBookmark() {
        guard
            let locator = latestLocator,
            let json = try? locator.jsonString()
        else { return }

        let alreadySaved = library.notes.contains {
            $0.bookID == book.id
                && $0.kind == .bookmark
                && $0.locatorJSON == json
        }
        guard !alreadySaved else { return }

        library.addNote(BookNote(
            bookID: book.id,
            text: locator.title ?? "Saved reading position",
            page: 1,
            kind: .bookmark,
            locatorJSON: json,
            chapterTitle: locator.title
        ))
    }

    func saveNote() {
        guard
            let locator = pendingNoteLocator,
            let json = try? locator.jsonString(),
            !noteText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }

        library.addNote(BookNote(
            bookID: book.id,
            text: noteText.trimmingCharacters(in: .whitespacesAndNewlines),
            page: 1,
            kind: .note,
            locatorJSON: json,
            chapterTitle: locator.title
        ))
        navigator?.clearSelection()
        pendingNoteLocator = nil
    }

    private func saveProgress(_ locator: Locator) {
        guard let json = try? locator.jsonString() else { return }
        // A locator's totalProgression marks the *start* of the visible page, so
        // the last page reports ~0.99 rather than 1. When the end of the book is
        // on screen, record it as fully read so it counts as finished.
        let totalProgression = isAtEndOfPublication ? 1 : locator.locations.totalProgression
        library.updateEPUBProgress(
            for: book.id,
            locatorJSON: json,
            chapterTitle: locator.title,
            totalProgression: totalProgression
        )
    }

    private func updateEndOfPublication(_ viewport: NavigatorViewport?) {
        let isAtEnd = (viewport?.progression.upperBound ?? 0) >= 0.999
        guard isAtEnd != isAtEndOfPublication else { return }
        isAtEndOfPublication = isAtEnd
        // The viewport can update after the location, so re-save with the new state.
        if let latestLocator {
            saveProgress(latestLocator)
        }
    }

    private func readerPreferences() -> EPUBPreferences {
        let defaults = UserDefaults.standard
        let textSize = ReaderTextSize(
            rawValue: defaults.string(forKey: "reader.textSize") ?? ""
        ) ?? .medium
        return EPUBPreferences(
            fontSize: Double(textSize.scale),
            scroll: false
        )
    }

    private func requestedOrRestoredLocator(in publication: Publication) -> Locator? {
        guard
            let json = initialLocatorJSON ?? library.progress(for: book.id)?.locatorJSON,
            let value = try? JSONValue(jsonString: json),
            let locator = try? Locator(json: value),
            publication.readingOrder.contains(where: {
                guard let href = AnyURL(string: $0.href) else { return false }
                return locator.href.isEquivalentTo(href)
            })
        else { return nil }
        return locator
    }

    private func applySavedHighlights() {
        guard let navigator else { return }
        let decorations = library.notes
            .filter {
                $0.bookID == book.id
                    && ($0.kind == .highlight || $0.id == focusedNoteID)
            }
            .compactMap { note -> Decoration? in
                guard
                    let json = note.locatorJSON,
                    let value = try? JSONValue(jsonString: json),
                    let locator = try? Locator(json: value)
                else { return nil }
                return Decoration(
                    id: note.id.uuidString,
                    locator: locator,
                    style: .highlight(
                        tint: note.id == focusedNoteID ? .systemOrange : .systemYellow,
                        isActive: note.id == focusedNoteID
                    )
                )
            }
        navigator.apply(decorations: decorations, in: "khojibook-highlights")
    }

    private func flatten(_ links: [ReadiumShared.Link], level: Int = 0) -> [Chapter] {
        links.flatMap { link in
            [Chapter(level: level, link: link)] + flatten(link.children, level: level + 1)
        }
    }
}

private final class EPUBReaderDelegate: NSObject, EPUBNavigatorDelegate {
    var onLocationChanged: ((Locator) -> Void)?
    var onViewportChanged: ((NavigatorViewport?) -> Void)?

    func navigator(_ navigator: Navigator, locationDidChange locator: Locator) {
        onLocationChanged?(locator)
    }

    func navigator(
        _ navigator: any ViewportObservingNavigator,
        viewportDidChange viewport: NavigatorViewport?
    ) {
        onViewportChanged?(viewport)
    }

    func navigator(_ navigator: Navigator, presentError error: NavigatorError) {}
}

private enum EPUBReaderError: LocalizedError {
    case invalidFile
    case restricted
    case missingReadingOrder

    var errorDescription: String? {
        switch self {
        case .invalidFile:
            "The EPUB file could not be opened."
        case .restricted:
            "This EPUB is protected and cannot be opened."
        case .missingReadingOrder:
            "This EPUB does not contain a readable book order. Please download another copy."
        }
    }
}

struct EPUBReaderView: View {
    @Environment(ReadingAnalytics.self) private var readingAnalytics
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var model: EPUBReaderModel
    let book: Book

    init(
        book: Book,
        library: HomeViewModel,
        initialLocatorJSON: String? = nil,
        focusedNoteID: BookNote.ID? = nil
    ) {
        self.book = book
        _model = State(initialValue: EPUBReaderModel(
            book: book,
            library: library,
            initialLocatorJSON: initialLocatorJSON,
            focusedNoteID: focusedNoteID
        ))
    }

    var body: some View {
        NavigationStack {
            Group {
                switch model.state {
                case .loading:
                    ProgressView("Opening EPUB…")
                case .ready:
                    if let navigator = model.navigator {
                        EPUBNavigatorContainer(navigator: navigator)
                            .ignoresSafeArea(edges: .bottom)
                    }
                case .failed(let message):
                    ContentUnavailableView(
                        "Couldn’t Open Book",
                        systemImage: "book.closed",
                        description: Text(message)
                    )
                }
            }
            .navigationTitle(book.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        model.addBookmark()
                    } label: {
                        Image(systemName: model.isCurrentLocationBookmarked ? "bookmark.fill" : "bookmark")
                            .foregroundStyle(
                                model.isCurrentLocationBookmarked ? Color.orange : Color.primary
                            )
                    }
                    .disabled(model.isCurrentLocationBookmarked)
                    .accessibilityLabel(
                        model.isCurrentLocationBookmarked
                            ? "Current location is bookmarked"
                            : "Bookmark current location"
                    )

                    Button {
                        model.addHighlight()
                    } label: {
                        Image(systemName: "highlighter")
                    }
                    .accessibilityLabel("Highlight selected text")

                    Button {
                        model.beginNote()
                    } label: {
                        Image(systemName: "note.text.badge.plus")
                    }
                    .accessibilityLabel("Add note to selected text")

                    Button {
                        model.showsContents = true
                    } label: {
                        Image(systemName: "list.bullet")
                    }
                    .accessibilityLabel("Table of contents")
                }
            }
        }
        .task { await model.load() }
        .sheet(isPresented: $model.showsContents) {
            NavigationStack {
                List(model.chapters) { chapter in
                    Button {
                        model.go(to: chapter)
                    } label: {
                        Text(chapter.link.title ?? chapter.link.href)
                            .padding(.leading, CGFloat(chapter.level) * 16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
                .navigationTitle("Contents")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { model.showsContents = false }
                    }
                }
            }
        }
        .alert("Add Note", isPresented: $model.showsNoteEditor) {
            TextField("Note", text: $model.noteText)
            Button("Cancel", role: .cancel) {}
            Button("Save") { model.saveNote() }
        } message: {
            Text("Select text in the book before adding a note.")
        }
        .onAppear {
            if scenePhase == .active {
                readingAnalytics.beginSession(for: book.id)
            }
        }
        .onDisappear {
            readingAnalytics.endSession()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                readingAnalytics.beginSession(for: book.id)
            } else {
                readingAnalytics.endSession()
            }
        }
    }
}

private struct EPUBNavigatorContainer: UIViewControllerRepresentable {
    let navigator: EPUBNavigatorViewController

    func makeUIViewController(context: Context) -> EPUBNavigatorViewController {
        navigator
    }

    func updateUIViewController(
        _ uiViewController: EPUBNavigatorViewController,
        context: Context
    ) {}
}
#else
import SwiftUI

struct EPUBReaderView: View {
    @Environment(\.dismiss) private var dismiss
    let book: Book

    init(
        book: Book,
        library: HomeViewModel,
        initialLocatorJSON: String? = nil,
        focusedNoteID: BookNote.ID? = nil
    ) {
        self.book = book
    }

    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Readium Needs Target Access",
                systemImage: "book.pages",
                description: Text("Add the ReadiumShared, ReadiumStreamer, and ReadiumNavigator products to the Reading App target.")
            )
            .navigationTitle(book.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
#endif

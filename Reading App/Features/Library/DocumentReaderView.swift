import SwiftUI
import PDFKit

struct DocumentReaderView: View {
    let book: Book
    let focusedNote: BookNote?

    @Environment(HomeViewModel.self) private var library
    @Environment(ReadingAnalytics.self) private var readingAnalytics
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var fileURL: URL?
    @State private var currentPage: Int
    @State private var totalPages: Int
    @State private var errorMessage: String?
    @State private var showsFocusedNote: Bool

    init(book: Book, initialPage: Int, focusedNote: BookNote? = nil) {
        self.book = book
        self.focusedNote = focusedNote
        _currentPage = State(initialValue: max(initialPage, 1))
        _totalPages = State(initialValue: max(book.totalPages, 1))
        _showsFocusedNote = State(initialValue: focusedNote != nil)
    }

    var body: some View {
        NavigationStack {
            Group {
                if let fileURL {
                    PDFReaderView(
                        fileURL: fileURL,
                        currentPage: $currentPage
                    )
                } else if let errorMessage {
                    ContentUnavailableView(
                        "Document unavailable",
                        systemImage: "doc.badge.exclamationmark",
                        description: Text(errorMessage)
                    )
                } else {
                    ProgressView("Opening document…")
                }
            }
            .navigationTitle(book.title)
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .top, spacing: 0) {
                if let focusedNote, showsFocusedNote {
                    FocusedPDFNoteBanner(
                        note: focusedNote,
                        onDismiss: { showsFocusedNote = false }
                    )
                }
            }
            .safeAreaInset(edge: .bottom) {
                progressBar
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") {
                        saveProgress()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        addBookmark()
                    } label: {
                        Image(systemName: isCurrentPageBookmarked ? "bookmark.fill" : "bookmark")
                            .foregroundStyle(
                                isCurrentPageBookmarked ? Color.orange : Color.primary
                            )
                    }
                    .disabled(isCurrentPageBookmarked)
                    .accessibilityLabel(
                        isCurrentPageBookmarked
                            ? "Current page is bookmarked"
                            : "Bookmark current page"
                    )
                }
            }
            .task {
                await openDocument()
            }
            .onChange(of: currentPage) {
                saveProgress()
            }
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

    private var progressBar: some View {
        HStack(spacing: 16) {
            Button {
                currentPage = max(currentPage - 1, 1)
            } label: {
                Image(systemName: "chevron.left")
            }
            .disabled(currentPage <= 1)

            VStack(spacing: 3) {
                ProgressView(value: Double(currentPage), total: Double(totalPages))
                Text("Page \(currentPage) of \(totalPages)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Button {
                currentPage = min(currentPage + 1, totalPages)
            } label: {
                Image(systemName: "chevron.right")
            }
            .disabled(currentPage >= totalPages)
        }
        .padding()
        .background(.bar)
    }

    private func openDocument() async {
        do {
            let localURL = try await library.documentURL(for: book)
            fileURL = localURL

            if let detectedPageCount = PDFDocument(url: localURL)?.pageCount,
               detectedPageCount > 0 {
                totalPages = detectedPageCount
                currentPage = min(currentPage, detectedPageCount)
                library.updateTotalPages(
                    for: book.id,
                    totalPages: detectedPageCount
                )
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveProgress() {
        library.updateProgress(for: book.id, currentPage: currentPage)
    }

    private var isCurrentPageBookmarked: Bool {
        library.notes.contains {
            $0.bookID == book.id
                && $0.kind == .bookmark
                && $0.page == currentPage
        }
    }

    private func addBookmark() {
        guard !isCurrentPageBookmarked else { return }
        library.addNote(BookNote(
            bookID: book.id,
            text: "Page \(currentPage)",
            page: currentPage,
            kind: .bookmark
        ))
    }
}

private struct FocusedPDFNoteBanner: View {
    let note: BookNote
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: note.kind == .bookmark ? "bookmark.fill" : "highlighter")
                .foregroundStyle(Color(red: 0.45, green: 0.30, blue: 0.02))

            VStack(alignment: .leading, spacing: 3) {
                Text("Saved \(note.kind.displayName) · Page \(note.page)")
                    .font(.caption.bold())
                Text(note.text)
                    .font(.subheadline)
                    .lineLimit(3)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.bold())
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss saved note")
        }
        .foregroundStyle(Color(red: 0.16, green: 0.13, blue: 0.06))
        .padding(14)
        .background(Color(red: 0.98, green: 0.89, blue: 0.54))
    }
}

private struct PDFReaderView: UIViewRepresentable {
    let fileURL: URL
    @Binding var currentPage: Int

    func makeCoordinator() -> Coordinator {
        Coordinator(currentPage: $currentPage)
    }

    func makeUIView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        configureNavigation(for: pdfView)
        pdfView.backgroundColor = .secondarySystemBackground
        pdfView.document = PDFDocument(url: fileURL)
        context.coordinator.observe(pdfView)

        if let page = pdfView.document?.page(at: max(currentPage - 1, 0)) {
            pdfView.go(to: page)
        }
        return pdfView
    }

    func updateUIView(_ pdfView: PDFView, context: Context) {
        configureNavigation(for: pdfView)

        guard
            let document = pdfView.document,
            let visiblePage = pdfView.currentPage,
            let targetPage = document.page(at: max(currentPage - 1, 0)),
            visiblePage != targetPage
        else {
            return
        }
        pdfView.go(to: targetPage)
    }

    private func configureNavigation(for pdfView: PDFView) {
        pdfView.displayMode = .singlePage
        pdfView.displayDirection = .horizontal
        pdfView.usePageViewController(true, withViewOptions: nil)
    }

    static func dismantleUIView(_ pdfView: PDFView, coordinator: Coordinator) {
        coordinator.stopObserving(pdfView)
    }

    final class Coordinator {
        private var currentPage: Binding<Int>

        init(currentPage: Binding<Int>) {
            self.currentPage = currentPage
        }

        func observe(_ pdfView: PDFView) {
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(pageChanged(_:)),
                name: .PDFViewPageChanged,
                object: pdfView
            )
        }

        func stopObserving(_ pdfView: PDFView) {
            NotificationCenter.default.removeObserver(
                self,
                name: .PDFViewPageChanged,
                object: pdfView
            )
        }

        @objc private func pageChanged(_ notification: Notification) {
            guard
                let pdfView = notification.object as? PDFView,
                let page = pdfView.currentPage,
                let pageIndex = pdfView.document?.index(for: page)
            else {
                return
            }
            currentPage.wrappedValue = pageIndex + 1
        }
    }
}

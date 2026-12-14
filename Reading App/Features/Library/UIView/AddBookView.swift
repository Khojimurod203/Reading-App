import SwiftUI
import UniformTypeIdentifiers
import PDFKit

struct AddBookView: View {
    @Environment(\.dismiss) private var dismiss

    let onImport: (Book, URL) async throws -> Void

    @State private var selectedFileURL: URL?
    @State private var title = ""
    @State private var detectedPageCount: Int?
    @State private var isShowingFileImporter = false
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var canImport: Bool {
        selectedFileURL != nil
            && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && detectedPageCount != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("File") {
                    Button {
                        isShowingFileImporter = true
                    } label: {
                        Label(
                            selectedFileURL?.lastPathComponent ?? "Choose PDF",
                            systemImage: "doc.badge.plus"
                        )
                    }
                }

                Section("Document details") {
                    TextField("Title", text: $title)
                    if let detectedPageCount {
                        LabeledContent("Pages", value: detectedPageCount.formatted())
                    }
                }
            }
            .navigationTitle("Import PDF")
            .navigationBarTitleDisplayMode(.inline)
            .fileImporter(
                isPresented: $isShowingFileImporter,
                allowedContentTypes: [.pdf],
                allowsMultipleSelection: false
            ) { result in
                handleFileSelection(result)
            }
            .alert(
                "Could Not Import PDF",
                isPresented: Binding(
                    get: { errorMessage != nil },
                    set: { if !$0 { errorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { }
            } message: {
                Text(errorMessage ?? "")
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                    .disabled(isSaving)
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        Task {
                            await importDocument()
                        }
                    } label: {
                        if isSaving {
                            ProgressView()
                        } else {
                            Text("Import")
                        }
                    }
                    .disabled(!canImport || isSaving)
                }
            }
        }
    }

    private func handleFileSelection(_ result: Result<[URL], Error>) {
        do {
            guard let fileURL = try result.get().first else { return }

            guard fileURL.pathExtension.lowercased() == "pdf" else {
                selectedFileURL = nil
                detectedPageCount = nil
                errorMessage = "Only PDF files are supported. Please choose a PDF file."
                return
            }

            let hasSecurityAccess = fileURL.startAccessingSecurityScopedResource()
            defer {
                if hasSecurityAccess {
                    fileURL.stopAccessingSecurityScopedResource()
                }
            }

            guard let pageCount = PDFDocument(url: fileURL)?.pageCount, pageCount > 0 else {
                selectedFileURL = nil
                detectedPageCount = nil
                errorMessage = "This file is not a readable PDF. Please choose another PDF file."
                return
            }

            selectedFileURL = fileURL
            detectedPageCount = pageCount
            errorMessage = nil

            if title.isEmpty {
                title = fileURL.deletingPathExtension().lastPathComponent
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func importDocument() async {
        guard let detectedPageCount, let selectedFileURL else { return }

        let document = Book(
            id: UUID(),
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            author: "Personal document",
            fileName: selectedFileURL.lastPathComponent,
            totalPages: detectedPageCount,
            dateAdded: .now,
            format: .pdf
        )

        isSaving = true
        errorMessage = nil

        do {
            try await onImport(document, selectedFileURL)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
            isSaving = false
        }
    }
}

#Preview {
    AddBookView { _, _ in }
}

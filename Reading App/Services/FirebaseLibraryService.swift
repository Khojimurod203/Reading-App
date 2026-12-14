import Foundation
import FirebaseFirestore
import FirebaseStorage

final class FirebaseLibraryService {
    enum ServiceError: LocalizedError {
        case missingStoragePath

        var errorDescription: String? {
            switch self {
            case .missingStoragePath:
                "The cloud PDF does not have a valid storage location."
            }
        }
    }

    private let database: Firestore
    private let storage: Storage
    private let fileManager: FileManager

    init(
        database: Firestore = Firestore.firestore(),
        storage: Storage = Storage.storage(),
        fileManager: FileManager = .default
    ) {
        self.database = database
        self.storage = storage
        self.fileManager = fileManager
    }

    func saveDocument(_ document: Book, fileURL: URL, userID: String) async throws -> Book {
        let fileName = document.fileName ?? fileURL.lastPathComponent
        let storagePath = "users/\(userID)/documents/\(document.id.uuidString)/\(fileName)"
        let storageReference = storage.reference(withPath: storagePath)
        let metadata = StorageMetadata()
        metadata.contentType = "application/pdf"

        let accessedSecurityScopedResource = fileURL.startAccessingSecurityScopedResource()
        defer {
            if accessedSecurityScopedResource {
                fileURL.stopAccessingSecurityScopedResource()
            }
        }

        do {
            _ = try await storageReference.putFileAsync(from: fileURL, metadata: metadata)
            let downloadURL = try await storageReference.downloadURL()

            var savedDocument = document
            savedDocument.storagePath = storagePath
            savedDocument.downloadURL = downloadURL

            try await saveDocumentMetadata(savedDocument, userID: userID)
            return savedDocument
        } catch {
            try? await storageReference.delete()
            throw error
        }
    }

    func saveDocumentMetadata(_ document: Book, userID: String) async throws {
        try await documentsCollection(userID: userID)
            .document(document.id.uuidString)
            .setData(firestoreData(for: document), merge: true)
    }

    func fetchBooks(userID: String) async throws -> [Book] {
        let snapshot = try await documentsCollection(userID: userID).getDocuments()
        return snapshot.documents
            .compactMap(decodeBook)
            .filter {
                ($0.format == .pdf && $0.storagePath != nil)
                    || ($0.format == .epub && $0.downloadURL != nil)
            }
            .sorted { $0.dateAdded > $1.dateAdded }
    }

    func downloadDocument(_ document: Book) async throws -> URL {
        guard let storagePath = document.storagePath else {
            throw ServiceError.missingStoragePath
        }

        let temporaryURL = fileManager.temporaryDirectory
            .appending(path: UUID().uuidString)
            .appendingPathExtension("pdf")

        if fileManager.fileExists(atPath: temporaryURL.path(percentEncoded: false)) {
            try fileManager.removeItem(at: temporaryURL)
        }

        return try await storage.reference(withPath: storagePath)
            .writeAsync(toFile: temporaryURL)
    }

    func deleteDocument(_ document: Book, userID: String) async throws {
        if let storagePath = document.storagePath {
            try await storage.reference(withPath: storagePath).delete()
        }

        try await documentsCollection(userID: userID)
            .document(document.id.uuidString)
            .delete()

        try await progressCollection(userID: userID)
            .document(document.id.uuidString)
            .delete()

        let notesSnapshot = try await notesCollection(userID: userID)
            .whereField("bookID", isEqualTo: document.id.uuidString)
            .getDocuments()

        for noteDocument in notesSnapshot.documents {
            try await noteDocument.reference.delete()
        }
    }

    func saveProgress(_ progress: ReadingProgress, userID: String) async throws {
        var data: [String: Any] = [
            "id": progress.id.uuidString,
            "bookID": progress.bookID.uuidString,
            "currentPage": progress.currentPage,
            "updatedAt": Timestamp(date: progress.updatedAt)
        ]
        data["locatorJSON"] = progress.locatorJSON
        data["chapterTitle"] = progress.chapterTitle
        data["totalProgression"] = progress.totalProgression
        try await progressCollection(userID: userID)
            .document(progress.bookID.uuidString)
            .setData(data, merge: true)
    }

    func fetchProgress(userID: String) async throws -> [ReadingProgress] {
        let snapshot = try await progressCollection(userID: userID).getDocuments()
        return snapshot.documents.compactMap { document in
            let data = document.data()
            guard
                let bookIDString = data["bookID"] as? String,
                let bookID = UUID(uuidString: bookIDString),
                let currentPage = (data["currentPage"] as? NSNumber)?.intValue,
                let updatedAt = data["updatedAt"] as? Timestamp
            else {
                return nil
            }

            let id = (data["id"] as? String).flatMap(UUID.init(uuidString:)) ?? UUID()
            return ReadingProgress(
                id: id,
                bookID: bookID,
                currentPage: currentPage,
                locatorJSON: data["locatorJSON"] as? String,
                chapterTitle: data["chapterTitle"] as? String,
                totalProgression: (data["totalProgression"] as? NSNumber)?.doubleValue,
                updatedAt: updatedAt.dateValue()
            )
        }
    }

    func saveNote(_ note: BookNote, userID: String) async throws {
        var data: [String: Any] = [
            "id": note.id.uuidString,
            "bookID": note.bookID.uuidString,
            "text": note.text,
            "page": note.page,
            "kind": note.kind.rawValue,
            "createdAt": Timestamp(date: note.createdAt)
        ]
        data["locatorJSON"] = note.locatorJSON
        data["chapterTitle"] = note.chapterTitle
        try await notesCollection(userID: userID)
            .document(note.id.uuidString)
            .setData(data, merge: true)
    }

    func deleteNote(_ note: BookNote, userID: String) async throws {
        try await notesCollection(userID: userID)
            .document(note.id.uuidString)
            .delete()
    }

    func deleteAccountData(userID: String) async throws {
        let documents = try await documentsCollection(userID: userID).getDocuments()

        for document in documents.documents {
            if let storagePath = document.data()["storagePath"] as? String {
                try await storage.reference(withPath: storagePath).delete()
            }
        }

        try? await storage.reference(withPath: "users/\(userID)/profile/avatar.jpg").delete()

        try await deleteAllDocuments(in: notesCollection(userID: userID))
        try await deleteAllDocuments(in: progressCollection(userID: userID))
        try await deleteAllDocuments(in: documentsCollection(userID: userID))
        try await database.collection("users").document(userID).delete()
    }

    func fetchNotes(userID: String) async throws -> [BookNote] {
        let snapshot = try await notesCollection(userID: userID).getDocuments()
        return snapshot.documents.compactMap { document in
            let data = document.data()
            guard
                let idString = data["id"] as? String,
                let id = UUID(uuidString: idString),
                let bookIDString = data["bookID"] as? String,
                let bookID = UUID(uuidString: bookIDString),
                let text = data["text"] as? String,
                let page = (data["page"] as? NSNumber)?.intValue,
                let kindValue = data["kind"] as? String,
                let kind = BookNote.Kind(rawValue: kindValue),
                let createdAt = data["createdAt"] as? Timestamp
            else {
                return nil
            }

            return BookNote(
                id: id,
                bookID: bookID,
                text: text,
                page: page,
                kind: kind,
                locatorJSON: data["locatorJSON"] as? String,
                chapterTitle: data["chapterTitle"] as? String,
                createdAt: createdAt.dateValue()
            )
        }
    }

    private func deleteAllDocuments(in collection: CollectionReference) async throws {
        let snapshot = try await collection.getDocuments()
        for document in snapshot.documents {
            try await document.reference.delete()
        }
    }

    private func documentsCollection(userID: String) -> CollectionReference {
        database.collection("users").document(userID).collection("documents")
    }

    private func progressCollection(userID: String) -> CollectionReference {
        database.collection("users").document(userID).collection("progress")
    }

    private func notesCollection(userID: String) -> CollectionReference {
        database.collection("users").document(userID).collection("notes")
    }

    private func firestoreData(for document: Book) -> [String: Any] {
        var data: [String: Any] = [
            "id": document.id.uuidString,
            "title": document.title,
            "author": document.author,
            "totalPages": document.totalPages,
            "dateAdded": Timestamp(date: document.dateAdded),
            "format": document.format.rawValue
        ]

        if let fileName = document.fileName {
            data["fileName"] = fileName
        }
        if let storagePath = document.storagePath {
            data["storagePath"] = storagePath
        }
        if let downloadURL = document.downloadURL {
            data["downloadURL"] = downloadURL.absoluteString
        }
        if let coverURL = document.coverURL {
            data["coverURL"] = coverURL.absoluteString
        }
        if let sourceIdentifier = document.sourceIdentifier {
            data["sourceIdentifier"] = sourceIdentifier
        }

        return data
    }

    private func decodeBook(from document: QueryDocumentSnapshot) -> Book? {
        let data = document.data()

        guard
            let idString = data["id"] as? String,
            let id = UUID(uuidString: idString),
            let title = data["title"] as? String,
            let author = data["author"] as? String,
            let totalPages = (data["totalPages"] as? NSNumber)?.intValue,
            let timestamp = data["dateAdded"] as? Timestamp,
            let formatValue = data["format"] as? String,
            let format = Book.Format(rawValue: formatValue)
        else {
            return nil
        }

        let downloadURL = (data["downloadURL"] as? String).flatMap(URL.init(string:))
        let coverURL = (data["coverURL"] as? String).flatMap(URL.init(string:))

        return Book(
            id: id,
            title: title,
            author: author,
            fileName: data["fileName"] as? String,
            storagePath: data["storagePath"] as? String,
            downloadURL: downloadURL,
            coverURL: coverURL,
            sourceIdentifier: data["sourceIdentifier"] as? String,
            totalPages: totalPages,
            dateAdded: timestamp.dateValue(),
            format: format
        )
    }
}

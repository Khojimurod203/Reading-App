import Foundation
import PDFKit

struct LocalDocumentStore {
    enum StoreError: LocalizedError {
        case fileUnavailable
        case documentBelongsToAnotherUser
        case unsupportedFileType

        var errorDescription: String? {
            switch self {
            case .fileUnavailable:
                "The imported file is no longer available."
            case .documentBelongsToAnotherUser:
                "This document belongs to another account."
            case .unsupportedFileType:
                "Only readable PDF files can be imported."
            }
        }
    }

    private let fileManager: FileManager

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    func importDocument(_ document: Book, from sourceURL: URL, userID: String) throws -> Book {
        let hasSecurityAccess = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if hasSecurityAccess {
                sourceURL.stopAccessingSecurityScopedResource()
            }
        }

        guard fileManager.fileExists(atPath: sourceURL.path(percentEncoded: false)) else {
            throw StoreError.fileUnavailable
        }

        guard
            document.format == .pdf,
            sourceURL.pathExtension.lowercased() == "pdf",
            let pageCount = PDFDocument(url: sourceURL)?.pageCount,
            pageCount > 0
        else {
            throw StoreError.unsupportedFileType
        }

        let accountFolder = safeAccountFolder(for: userID)
        let relativeDirectory = "PrivateLibraries/\(accountFolder)/\(document.id.uuidString)"
        let destinationDirectory = try applicationSupportDirectory()
            .appending(path: relativeDirectory, directoryHint: .isDirectory)

        try fileManager.createDirectory(
            at: destinationDirectory,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete]
        )

        let fileName = sanitizedFileName(document.fileName ?? sourceURL.lastPathComponent)
        let destinationURL = destinationDirectory.appending(path: fileName)

        if fileManager.fileExists(atPath: destinationURL.path(percentEncoded: false)) {
            try fileManager.removeItem(at: destinationURL)
        }
        try fileManager.copyItem(at: sourceURL, to: destinationURL)
        try fileManager.setAttributes(
            [.protectionKey: FileProtectionType.complete],
            ofItemAtPath: destinationURL.path(percentEncoded: false)
        )

        var savedDocument = document
        savedDocument.fileName = fileName
        savedDocument.localRelativePath = relativeDirectory + "/" + fileName
        savedDocument.totalPages = pageCount
        return savedDocument
    }

    func deleteDocument(_ document: Book, userID: String) throws {
        let url = try fileURL(for: document, userID: userID)
        let documentDirectory = url.deletingLastPathComponent()
        if fileManager.fileExists(atPath: documentDirectory.path(percentEncoded: false)) {
            try fileManager.removeItem(at: documentDirectory)
        }
    }

    func fileURL(for document: Book, userID: String) throws -> URL {
        guard let relativePath = document.localRelativePath else {
            throw StoreError.fileUnavailable
        }

        let expectedPrefix = "PrivateLibraries/\(safeAccountFolder(for: userID))/"
        guard relativePath.hasPrefix(expectedPrefix) else {
            throw StoreError.documentBelongsToAnotherUser
        }

        let url = try applicationSupportDirectory().appending(path: relativePath)
        guard fileManager.fileExists(atPath: url.path(percentEncoded: false)) else {
            throw StoreError.fileUnavailable
        }
        return url
    }

    private func applicationSupportDirectory() throws -> URL {
        let url = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutableURL = url
        try mutableURL.setResourceValues(values)
        return url
    }

    private func safeAccountFolder(for userID: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let scalars = userID.unicodeScalars.map { allowed.contains($0) ? Character(String($0)) : "_" }
        return String(scalars)
    }

    private func sanitizedFileName(_ fileName: String) -> String {
        let invalidCharacters = CharacterSet(charactersIn: "/:\\")
        return fileName.components(separatedBy: invalidCharacters).joined(separator: "_")
    }
}

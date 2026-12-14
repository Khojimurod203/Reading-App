import Foundation

struct LocalEPUBStore {
    enum StoreError: LocalizedError {
        case invalidFile
        case downloadFailed

        var errorDescription: String? {
            switch self {
            case .invalidFile:
                "The downloaded file is not a valid EPUB file."
            case .downloadFailed:
                "The EPUB download could not be completed."
            }
        }
    }

    private let fileManager: FileManager

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager
    }

    func save(_ book: Book, from sourceURL: URL, userID: String) throws -> Book {
        guard fileManager.fileExists(atPath: sourceURL.path(percentEncoded: false)),
              let handle = try? FileHandle(forReadingFrom: sourceURL) else {
            throw StoreError.invalidFile
        }
        defer { try? handle.close() }

        let signature = try handle.read(upToCount: 4) ?? Data()
        guard signature.count >= 2,
              signature[signature.startIndex] == 0x50,
              signature[signature.index(after: signature.startIndex)] == 0x4B else {
            throw StoreError.invalidFile
        }

        let account = safeAccountFolder(for: userID)
        let relativeDirectory = "PublicLibraries/\(account)/\(book.id.uuidString)"
        let directory = try applicationSupportDirectory()
            .appending(path: relativeDirectory, directoryHint: .isDirectory)
        try fileManager.createDirectory(
            at: directory,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete]
        )

        let fileName = book.fileName ?? "\(book.id.uuidString).epub"
        let destination = directory.appending(path: fileName)
        if fileManager.fileExists(atPath: destination.path(percentEncoded: false)) {
            try fileManager.removeItem(at: destination)
        }
        try fileManager.copyItem(at: sourceURL, to: destination)
        try fileManager.setAttributes(
            [.protectionKey: FileProtectionType.complete],
            ofItemAtPath: destination.path(percentEncoded: false)
        )

        var savedBook = book
        savedBook.fileName = fileName
        savedBook.localRelativePath = relativeDirectory + "/" + fileName
        return savedBook
    }

    func fileURL(for book: Book, userID: String) throws -> URL {
        guard let path = book.localRelativePath,
              path.hasPrefix("PublicLibraries/\(safeAccountFolder(for: userID))/") else {
            throw StoreError.invalidFile
        }
        let url = try applicationSupportDirectory().appending(path: path)
        guard fileManager.fileExists(atPath: url.path(percentEncoded: false)) else {
            throw StoreError.invalidFile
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
        return String(userID.unicodeScalars.map {
            allowed.contains($0) ? Character(String($0)) : "_"
        })
    }
}

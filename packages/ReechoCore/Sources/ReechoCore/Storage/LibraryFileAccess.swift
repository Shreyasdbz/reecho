// Coordinates Studio documents with Finder and file providers, including iCloud Drive.
#if os(macOS)
    import Foundation

    /// Errors a user can resolve in Finder or by reconnecting a library.
    public enum LibraryFolderError: LocalizedError, Equatable {
        case unavailable, readOnly, needsICloudFolder, changedLibrary, waitingForDownload, unresolvedConflict
        case opening, unreadableSelection

        public var errorDescription: String? {
            switch self {
            case .opening: "Opening your Studio library…"
            case .unavailable: "Reconnect your library folder, or choose another in Settings."
            case .readOnly: "Reecho needs a writable folder to save voice memos."
            case .needsICloudFolder:
                "Choose a folder in iCloud Drive. If it is missing from Finder, enable iCloud Drive in System Settings."
            case .changedLibrary:
                "This folder no longer contains the selected library. Choose the folder again to use it."
            case .waitingForDownload:
                "This item is downloading from iCloud Drive. Try again once it is available in Finder."
            case .unresolvedConflict: "This item has conflicting iCloud versions. Resolve them in Finder and try again."
            case .unreadableSelection: "The saved library location could not be read. Choose a library in Settings."
            }
        }
    }

    /// Short, synchronous document transactions. Perform larger file operations away from the UI thread.
    public enum LibraryFileAccess {
        /// Requests a local copy when needed; coordinates against writes by Finder and other processes.
        public static func read<T>(at url: URL, _ body: (URL) throws -> T) throws -> T {
            try prepareResidentItem(url)
            var coordinationError: NSError?
            var result: Result<T, Error>?
            NSFileCoordinator().coordinate(readingItemAt: url, options: .withoutChanges, error: &coordinationError) {
                item in
                result = Result { try body(item) }
            }
            if let coordinationError { throw coordinationError }
            guard let result else { throw LibraryFolderError.unavailable }
            return try result.get()
        }

        /// Coordinates a publish, atomic edit or deletion. A new document's parent must already exist.
        public static func write<T>(
            at url: URL, options: NSFileCoordinator.WritingOptions = [], _ body: (URL) throws -> T
        ) throws -> T {
            // A new document has no provider metadata yet. Check existing items before overwriting them.
            try prepareResidentItem(url)
            var coordinationError: NSError?
            var result: Result<T, Error>?
            NSFileCoordinator().coordinate(writingItemAt: url, options: options, error: &coordinationError) { item in
                result = Result { try body(item) }
            }
            if let coordinationError { throw coordinationError }
            guard let result else { throw LibraryFolderError.unavailable }
            return try result.get()
        }

        private static func prepareResidentItem(_ url: URL) throws {
            guard FileManager.default.isUbiquitousItem(at: url) else { return }
            // A URL can retain its first download status across retries on a worker thread.
            var probe = url
            probe.removeAllCachedResourceValues()
            let values = try probe.resourceValues(forKeys: [
                .ubiquitousItemDownloadingStatusKey, .ubiquitousItemHasUnresolvedConflictsKey,
                .ubiquitousItemDownloadingErrorKey,
            ])
            if let error = values.ubiquitousItemDownloadingError { throw error }
            try ensureResident(
                status: values.ubiquitousItemDownloadingStatus,
                conflict: values.ubiquitousItemHasUnresolvedConflicts == true
            ) {
                try FileManager.default.startDownloadingUbiquitousItem(at: url)
            }
        }

        static func ensureResident(
            status: URLUbiquitousItemDownloadingStatus?, conflict: Bool, download: () throws -> Void
        ) throws {
            guard !conflict else { throw LibraryFolderError.unresolvedConflict }
            if status == .notDownloaded || status == .downloaded {
                try download()
                throw LibraryFolderError.waitingForDownload
            }
        }
    }
#endif

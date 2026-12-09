#if os(macOS)
    import Darwin
    import Foundation
    import OSLog

    enum StudioFilePermissions {
        static var directory: [FileAttributeKey: Any] { [.posixPermissions: 0o700] }
        private static let logger = Logger(subsystem: "app.reecho.mac", category: "StudioFilePermissions")

        static func migrateTree(_ url: URL, excluding excluded: URL?) {
            try? protectTree(url, excluding: excluded) { error in
                logger.warning("Skipped Studio permission migration for an item: \(error.localizedDescription)")
            }
        }

        static func protectTree(
            _ url: URL, excluding excluded: URL? = nil, onError: (any Error) throws -> Void = { throw $0 }
        ) throws {
            if let excluded {
                let path = url.standardizedFileURL.pathComponents
                let excludedPath = excluded.standardizedFileURL.pathComponents
                if path.starts(with: excludedPath) { return }
            }
            let children: [URL]
            do {
                guard try protect(url) else { return }
                children = try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: nil)
            } catch {
                try onError(error)
                return
            }
            for child in children {
                try protectTree(child, excluding: excluded, onError: onError)
            }
        }

        @discardableResult
        static func protect(_ url: URL) throws -> Bool {
            var info = stat()
            guard lstat(url.path, &info) == 0 else { throw failure() }
            let type = info.st_mode & S_IFMT
            guard type == S_IFDIR || (type == S_IFREG && info.st_nlink == 1) else { return false }
            let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
            guard fd >= 0 else { throw failure() }
            defer { close(fd) }
            let isDirectory = type == S_IFDIR
            guard fstat(fd, &info) == 0 else { throw failure() }
            guard info.st_mode & S_IFMT == type, isDirectory || info.st_nlink == 1 else { return false }
            let mode: mode_t = isDirectory ? 0o700 : 0o600
            if info.st_mode & 0o7777 != mode, fchmod(fd, mode) != 0 { throw failure() }
            try removeACL(from: fd)
            return isDirectory
        }

        private static func removeACL(from fd: Int32) throws {
            guard let acl = acl_get_fd_np(fd, ACL_TYPE_EXTENDED) else {
                if errno == ENOENT || errno == ENOTSUP { return }
                throw failure()
            }
            defer { acl_free(acl) }
            var entry: acl_entry_t?
            guard acl_get_entry(acl, ACL_FIRST_ENTRY, &entry) == 0 else {
                if errno == EINVAL { return }
                throw failure()
            }
            guard let empty = acl_init(0) else { throw failure() }
            defer { acl_free(empty) }
            guard acl_set_fd_np(fd, empty, ACL_TYPE_EXTENDED) == 0 else { throw failure() }
        }

        private static func failure() -> POSIXError { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }
#endif

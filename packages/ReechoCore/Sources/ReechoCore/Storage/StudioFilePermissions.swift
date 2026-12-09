#if os(macOS)
    import Darwin
    import Foundation

    enum StudioFilePermissions {
        static var directory: [FileAttributeKey: Any] { [.posixPermissions: 0o700] }

        static func protectTree(_ url: URL, excluding excluded: URL? = nil) throws {
            if let excluded {
                let path = url.standardizedFileURL.pathComponents
                let excludedPath = excluded.standardizedFileURL.pathComponents
                if path.starts(with: excludedPath) { return }
            }
            if try protect(url) {
                for child in try FileManager.default.contentsOfDirectory(
                    at: url, includingPropertiesForKeys: nil)
                {
                    try protectTree(child, excluding: excluded)
                }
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
            return isDirectory
        }

        private static func failure() -> POSIXError { POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }
#endif

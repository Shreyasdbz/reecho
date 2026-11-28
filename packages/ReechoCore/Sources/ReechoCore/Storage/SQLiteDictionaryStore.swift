// SQLiteDictionaryStore.swift
// The personal dictionary in a SQLite file of its own, next to the history
// database and under the same rules (ADR 0005): the system's SQLite, WAL with
// full sync, a schema version in `user_version`, stable identifiers and a
// modification time for a later sync engine. See ADR 0007.

#if canImport(SQLite3)
    import Foundation
    import SQLite3

    /// An error from SQLite, with its message.
    public struct SQLiteDictionaryError: Error, Equatable, CustomStringConvertible {
        public let code: Int32
        public let message: String

        public var description: String { "Dictionary database error \(code): \(message)" }
    }

    /// `DictionaryStore` on a SQLite database file.
    ///
    /// The connection is opened in SQLite's serialized mode, so the pipeline may read while the
    /// Dictionary page writes; that is what makes the unchecked `Sendable` conformance sound.
    public final class SQLiteDictionaryStore: DictionaryStore, @unchecked Sendable {
        /// The schema this build reads and writes, kept in the database as `user_version`.
        public static let schemaVersion: Int32 = 1

        private let database: OpaquePointer
        /// Tells SQLite to copy a bound string, since the Swift string does not outlive the call.
        private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

        /// Opens the database at `url`, creating the file, its directory and the schema when missing.
        /// The directory and file are readable by the user only.
        public init(url: URL) throws {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
            var handle: OpaquePointer?
            let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
            let code = sqlite3_open_v2(url.path, &handle, flags, nil)
            guard code == SQLITE_OK, let handle else {
                let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "cannot open"
                sqlite3_close(handle)
                throw SQLiteDictionaryError(code: code, message: message)
            }
            database = handle
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            try execute("PRAGMA journal_mode = WAL")
            try execute("PRAGMA synchronous = FULL")
            try execute("PRAGMA fullfsync = ON")
            // A deleted word is zeroed in its page, and the checkpoint after a delete removes the
            // copies in the write-ahead log.
            try execute("PRAGMA secure_delete = ON")
            try migrate()
        }

        deinit {
            sqlite3_close(database)
        }

        private func migrate() throws {
            let version = try query("PRAGMA user_version") { sqlite3_column_int($0, 0) }.first ?? 0
            guard version <= Self.schemaVersion else {
                throw SQLiteDictionaryError(
                    code: SQLITE_SCHEMA, message: "written by a newer version of Reecho (schema \(version))")
            }
            guard version < 1 else { return }
            // `folded_term` is unique, so two entries cannot claim the same word. Aliases are a JSON
            // array: they are only ever read and written together with their entry.
            try execute(
                """
                BEGIN;
                CREATE TABLE IF NOT EXISTS entries (
                    id TEXT PRIMARY KEY NOT NULL,
                    created_at REAL NOT NULL,
                    modified_at REAL NOT NULL,
                    term TEXT NOT NULL,
                    folded_term TEXT NOT NULL UNIQUE,
                    aliases TEXT NOT NULL,
                    replacement TEXT
                );
                PRAGMA user_version = 1;
                COMMIT;
                """)
        }

        // MARK: DictionaryStore

        public func entries(matching query: String) throws -> [DictionaryEntry] {
            let terms = HistorySearch.terms(of: query)
            return try self.query(
                "SELECT id, created_at, modified_at, term, aliases, replacement FROM entries"
            ) { row in
                DictionaryEntry(
                    id: UUID(uuidString: Self.text(row, 0) ?? "") ?? UUID(), term: Self.text(row, 3) ?? "",
                    aliases: Self.aliases(fromJSON: Self.text(row, 4) ?? ""), replacement: Self.text(row, 5),
                    createdAt: Date(timeIntervalSince1970: sqlite3_column_double(row, 1)),
                    modifiedAt: Date(timeIntervalSince1970: sqlite3_column_double(row, 2)))
            }
            .filter { $0.matches(terms) }.sorted(by: DictionaryEntry.listOrder)
        }

        @discardableResult public func save(_ entry: DictionaryEntry) throws -> DictionaryEntry {
            let entry = try entry.validated()
            do {
                // `created_at` is left out of the update, so an edit keeps the original date.
                try run(
                    """
                    INSERT INTO entries (id, created_at, modified_at, term, folded_term, aliases, replacement)
                    VALUES (?, ?, ?, ?, ?, ?, ?)
                    ON CONFLICT(id) DO UPDATE SET modified_at = excluded.modified_at, term = excluded.term,
                        folded_term = excluded.folded_term, aliases = excluded.aliases,
                        replacement = excluded.replacement
                    """,
                    [
                        .text(entry.id.uuidString), .real(entry.createdAt.timeIntervalSince1970),
                        .real(entry.modifiedAt.timeIntervalSince1970), .text(entry.term),
                        .text(DictionaryEntry.folded(entry.term)), .text(Self.json(entry.aliases)),
                        entry.replacement.map(Value.text) ?? .null,
                    ])
            } catch let error as SQLiteDictionaryError where error.code == SQLITE_CONSTRAINT {
                throw DictionaryError.duplicate(entry.term)
            }
            return entry
        }

        public func delete(_ id: UUID) throws {
            try run("DELETE FROM entries WHERE id = ?", [.text(id.uuidString)])
            try execute("PRAGMA wal_checkpoint(TRUNCATE)")
        }

        public func deleteAll() throws {
            try run("DELETE FROM entries", [])
            try execute("PRAGMA wal_checkpoint(TRUNCATE)")
        }

        static func json(_ aliases: [String]) -> String {
            (try? JSONEncoder().encode(aliases)).map { String(decoding: $0, as: UTF8.self) } ?? "[]"
        }

        static func aliases(fromJSON text: String) -> [String] {
            (try? JSONDecoder().decode([String].self, from: Data(text.utf8))) ?? []
        }

        // MARK: SQLite

        private enum Value {
            case text(String)
            case real(Double)
            case null
        }

        private func failure(_ code: Int32) -> SQLiteDictionaryError {
            SQLiteDictionaryError(code: code, message: String(cString: sqlite3_errmsg(database)))
        }

        /// Runs statements that take no values and return no rows.
        private func execute(_ sql: String) throws {
            let code = sqlite3_exec(database, sql, nil, nil, nil)
            guard code == SQLITE_OK else { throw failure(code) }
        }

        private func run(_ sql: String, _ values: [Value]) throws {
            _ = try query(sql, values) { _ in () }
        }

        /// Runs one statement and maps each row it returns.
        private func query<Row>(_ sql: String, _ values: [Value] = [], row: (OpaquePointer) -> Row) throws -> [Row] {
            var statement: OpaquePointer?
            let prepared = sqlite3_prepare_v2(database, sql, -1, &statement, nil)
            guard prepared == SQLITE_OK, let statement else { throw failure(prepared) }
            defer { sqlite3_finalize(statement) }
            for (offset, value) in values.enumerated() {
                let index = Int32(offset + 1)
                switch value {
                case .text(let text): sqlite3_bind_text(statement, index, text, -1, Self.transient)
                case .real(let number): sqlite3_bind_double(statement, index, number)
                case .null: sqlite3_bind_null(statement, index)
                }
            }
            var rows: [Row] = []
            while true {
                let code = sqlite3_step(statement)
                if code == SQLITE_ROW {
                    rows.append(row(statement))
                } else if code == SQLITE_DONE {
                    return rows
                } else {
                    // The primary result code, so a unique-constraint failure is recognized as one.
                    throw failure(code & 0xff)
                }
            }
        }

        private static func text(_ row: OpaquePointer, _ column: Int32) -> String? {
            sqlite3_column_text(row, column).map { String(cString: $0) }
        }
    }
#endif

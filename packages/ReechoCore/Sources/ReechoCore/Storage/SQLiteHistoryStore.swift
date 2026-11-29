// SQLiteHistoryStore.swift
// The transcript history in a SQLite file, through the SQLite that ships with
// the system (no package dependency). See ADR 0005 for why SQLite and how the
// schema leaves room for sync. A write returns after SQLite has synced it to
// disk, which is what lets the controller insert only after the transcript is
// safe.

#if canImport(SQLite3)
    import Foundation
    import SQLite3

    /// An error from SQLite, with its message.
    public struct SQLiteHistoryError: Error, Equatable, CustomStringConvertible {
        public let code: Int32
        public let message: String

        public var description: String { "History database error \(code): \(message)" }
    }

    /// `HistoryStore` on a SQLite database file.
    public final class SQLiteHistoryStore: HistoryStore {
        /// The schema this build reads and writes, kept in the database as `user_version`.
        public static let schemaVersion: Int32 = 1

        private let database: OpaquePointer
        /// Tells SQLite to copy a bound string, since the Swift string does not outlive the call.
        private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

        /// Opens the database at `url`, creating the file, its directory and the schema when missing.
        /// The directory and file are readable by the user only.
        public init(url: URL) throws {
            let directory = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            var handle: OpaquePointer?
            let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
            let code = sqlite3_open_v2(url.path, &handle, flags, nil)
            guard code == SQLITE_OK, let handle else {
                let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "cannot open"
                sqlite3_close(handle)
                throw SQLiteHistoryError(code: code, message: message)
            }
            database = handle
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            // WAL keeps a write to one append and one sync. `synchronous = FULL` syncs every commit, and
            // `fullfsync` makes that sync reach the disk on macOS, so a committed transcript survives a
            // kill and a power cut.
            try execute("PRAGMA journal_mode = WAL")
            try execute("PRAGMA synchronous = FULL")
            try execute("PRAGMA fullfsync = ON")
            // Deleted transcripts are overwritten in the file, not only unlinked from the tree.
            try execute("PRAGMA secure_delete = ON")
            try migrate()
        }

        deinit {
            sqlite3_close(database)
        }

        private func migrate() throws {
            let version = try query("PRAGMA user_version") { sqlite3_column_int($0, 0) }.first ?? 0
            guard version <= Self.schemaVersion else {
                throw SQLiteHistoryError(
                    code: SQLITE_SCHEMA, message: "written by a newer version of Reecho (schema \(version))")
            }
            guard version < 1 else { return }
            try execute(
                """
                BEGIN;
                CREATE TABLE IF NOT EXISTS entries (
                    id TEXT PRIMARY KEY NOT NULL,
                    created_at REAL NOT NULL,
                    modified_at REAL NOT NULL,
                    text TEXT NOT NULL,
                    folded TEXT NOT NULL,
                    delivery TEXT NOT NULL,
                    detail TEXT,
                    target_app TEXT
                );
                CREATE INDEX IF NOT EXISTS entries_created_at ON entries (created_at);
                PRAGMA user_version = 1;
                COMMIT;
                """)
        }

        // MARK: HistoryStore

        public func add(_ entry: HistoryEntry) throws {
            try run(
                """
                INSERT INTO entries (id, created_at, modified_at, text, folded, delivery, detail, target_app)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                [
                    .text(entry.id.uuidString), .real(entry.createdAt.timeIntervalSince1970),
                    .real(entry.modifiedAt.timeIntervalSince1970), .text(entry.text),
                    .text(HistorySearch.folded(entry.text)), .text(entry.delivery.rawValue), .optional(entry.detail),
                    .optional(entry.targetApp),
                ])
        }

        public func setDelivery(
            _ delivery: HistoryDelivery, detail: String?, targetApp: String?, of id: UUID, at date: Date
        ) throws {
            try run(
                "UPDATE entries SET delivery = ?, detail = ?, target_app = ?, modified_at = ? WHERE id = ?",
                [
                    .text(delivery.rawValue), .optional(detail), .optional(targetApp),
                    .real(date.timeIntervalSince1970), .text(id.uuidString),
                ])
        }

        public func entries(matching query: String, filter: HistoryFilter = .all, limit: Int) throws -> [HistoryEntry] {
            let terms = HistorySearch.terms(of: query)
            // The folded column is compared, so LIKE only has to find a substring; its wildcards are escaped.
            var conditions = terms.map { _ in "folded LIKE ? ESCAPE '\\'" }
            let deliveries = filter == .all ? [] : filter.deliveries
            if !deliveries.isEmpty {
                conditions.append("delivery IN (\(deliveries.map { _ in "?" }.joined(separator: ", ")))")
            }
            let predicate = conditions.isEmpty ? "" : "WHERE " + conditions.joined(separator: " AND ")
            let patterns = terms.map { term -> Value in
                let escaped = term.replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "%", with: "\\%").replacingOccurrences(of: "_", with: "\\_")
                return .text("%\(escaped)%")
            }
            return try self.query(
                """
                SELECT id, created_at, modified_at, text, delivery, detail, target_app FROM entries \(predicate)
                ORDER BY created_at DESC, rowid DESC LIMIT ?
                """, patterns + deliveries.map { .text($0.rawValue) } + [.integer(Int64(max(limit, 0)))]
            ) { row in
                HistoryEntry(
                    id: UUID(uuidString: Self.text(row, 0) ?? "") ?? UUID(),
                    createdAt: Date(timeIntervalSince1970: sqlite3_column_double(row, 1)),
                    modifiedAt: Date(timeIntervalSince1970: sqlite3_column_double(row, 2)),
                    text: Self.text(row, 3) ?? "",
                    delivery: HistoryDelivery(rawValue: Self.text(row, 4) ?? "") ?? .interrupted,
                    detail: Self.text(row, 5), targetApp: Self.text(row, 6))
            }
        }

        public func delete(_ id: UUID) throws {
            try run("DELETE FROM entries WHERE id = ?", [.text(id.uuidString)])
            try scrubLog()
        }

        public func deleteAll(except id: UUID?) throws {
            try run("DELETE FROM entries WHERE id IS NOT ?", [.optional(id?.uuidString)])
            // Deleted text must not stay readable in freed pages or in the write-ahead log.
            if id == nil { try execute("VACUUM") }
            try execute("PRAGMA wal_checkpoint(TRUNCATE)")
        }

        public func deleteEntries(createdBefore date: Date) throws {
            try run("DELETE FROM entries WHERE created_at < ?", [.real(date.timeIntervalSince1970)])
            try scrubLog()
        }

        public func deleteEntries(with delivery: HistoryDelivery) throws {
            try run("DELETE FROM entries WHERE delivery = ?", [.text(delivery.rawValue)])
            try scrubLog()
        }

        /// Empties the write-ahead log, where frames written before a delete still hold the deleted text.
        /// `secure_delete` has already zeroed it in the pages the checkpoint writes back.
        private func scrubLog() throws {
            guard sqlite3_changes(database) > 0 else { return }
            try execute("PRAGMA wal_checkpoint(TRUNCATE)")
        }

        public func interruptPending(at date: Date) throws {
            try run(
                "UPDATE entries SET delivery = ?, modified_at = ? WHERE delivery = ?",
                [
                    .text(HistoryDelivery.interrupted.rawValue), .real(date.timeIntervalSince1970),
                    .text(HistoryDelivery.pending.rawValue),
                ])
        }

        // MARK: SQLite

        private enum Value {
            case text(String)
            case real(Double)
            case integer(Int64)
            case null

            static func optional(_ text: String?) -> Value { text.map(Value.text) ?? .null }
        }

        private func failure(_ code: Int32) -> SQLiteHistoryError {
            SQLiteHistoryError(code: code, message: String(cString: sqlite3_errmsg(database)))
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
                case .integer(let number): sqlite3_bind_int64(statement, index, number)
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
                    throw failure(code)
                }
            }
        }

        private static func text(_ row: OpaquePointer, _ column: Int32) -> String? {
            sqlite3_column_text(row, column).map { String(cString: $0) }
        }
    }
#endif

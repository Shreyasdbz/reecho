# ADR 0005: Transcript history in SQLite through the system library

Status: accepted, 2026-11-27

## Context

Every transcript has to be on disk before insertion is attempted and its
insertion outcome recorded afterwards, so that a failed insertion, a crash or a
kill never loses text (issue #10, technical findings). The history is local
only (ADR 0003), searchable, has a retention setting that includes keeping
nothing, and must leave room for the iCloud sync planned for Tier 3. No
third-party dependency should be added without a clear reason.

Options considered:

- **A JSON or property-list file rewritten on every change.** No dependency and
  trivially portable, but each dictation rewrites the whole history, search is
  a scan of everything in memory, and a crash-safe write needs a
  write-then-rename of the full file every time.
- **An append-only log file.** Durable and simple to write, but delete and
  retention need compaction, and search still needs an index built in memory.
- **SwiftData or Core Data.** Ships with the OS and has a CloudKit mirror. It
  ties the model to Apple's object graph and to macOS 14 model macros, cannot be
  compiled or tested in the pure-Swift core, gives no direct control over when
  a write is on disk, and its CloudKit mirroring imposes its own schema rules.
- **SQLite through a wrapper package (GRDB, SQLite.swift).** Pleasant API, but a
  third-party dependency for a table with eight columns.
- **SQLite through the system `SQLite3` module.** Ships with macOS, no
  dependency, transactional, and the durability of each write is under our
  control.

## Decision

- **Engine.** SQLite, called directly through the system `SQLite3` module, in
  `SQLiteHistoryStore` (`ReechoCore/Storage`). The file is guarded with
  `#if canImport(SQLite3)`, so the rest of the core still compiles where the
  module is absent. No third-party dependency.
- **Protocol.** `HistoryStore` is the seam: add, set delivery, search, delete
  one, delete all, delete by age and by delivery state, and mark pending
  entries interrupted. `InMemoryHistoryStore` is the second implementation, used
  in tests and as the fallback when the database cannot be opened.
  `TranscriptHistory` sits on top of the protocol and owns the rules
  (record-before-insert, outcome, retention, paste-last); it does not know
  which store it has.
- **Location.** `~/Library/Application Support/Reecho/History/history.sqlite`.
  The directory is created with mode 0700 and the file with 0600.
- **Durability.** WAL journal with `synchronous = FULL` and `fullfsync = ON`:
  `add` returns after the entry has been flushed to the disk, and insertion
  starts only after `add` returns. An entry is written with delivery `pending`;
  the outcome turns it into `inserted` or `failed`. An entry still `pending` at
  the next launch was cut off by a crash or a kill and is marked `interrupted`.
- **Schema.** One table, `entries`: `id` (UUID text, primary key), `created_at`,
  `modified_at`, `text`, `folded` (the text with case, diacritics and width
  folded, for search), `delivery`, `detail` (why it was not inserted),
  `target_app` (bundle identifier). `PRAGMA user_version` carries the schema
  version; a database from a newer version is refused, not rewritten.
- **Search.** Every word of the query must occur in the folded text
  (`LIKE` with escaped wildcards). FTS5 was not used: substring matching finds
  parts of words, needs no second table to keep in step, and a linear scan of a
  personal history is small. FTS can be added behind the same protocol method
  if a measured history size calls for it.
- **Deletion.** `secure_delete = ON`, and delete-all also vacuums and truncates
  the WAL, so deleted text does not stay in the files. A test reads the files
  back to check this.
- **Retention.** Applied by `TranscriptHistory`, not the store: after each
  write, at launch and when the setting changes. "Keep nothing" still writes
  the entry before insertion (the crash guarantee does not depend on the
  setting) and removes it as soon as the insertion succeeds; a transcript that
  was not inserted stays until it is pasted or the next dictation replaces it.
- **Not stored.** Audio, and anything about the target beyond its bundle
  identifier.

## Room for iCloud sync

Nothing here syncs, and no network code is added. What the later sync needs is
already in place: entries have a stable UUID rather than a row number, a
`modified_at` for last-writer-wins merging, and the only mutable fields are the
delivery state and its detail. Sync becomes either another `HistoryStore`
implementation or a component that reads and writes through the protocol;
`TranscriptHistory`, the controller and the UI do not change. Deletions will
need tombstones to propagate, which is a schema version 2 migration through
`user_version`. The database file itself must not be placed in iCloud Drive:
SQLite files are not safe to sync as files.

## Consequences

- The SQL is written by hand and the C API is called directly; the store is
  small and its tests run against a real database file, including the error
  paths.
- On a platform without the `SQLite3` module only the in-memory store exists.
  The app is macOS only, so this affects only builds of the core elsewhere.
- `fullfsync` makes each dictation pay for a real flush to the disk. That cost
  is not measured by an eval yet.

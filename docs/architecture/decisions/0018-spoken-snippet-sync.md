# ADR 0018. Opt-in spoken snippet sync

Status: accepted, 2026-12-09. Tracks [#4](https://github.com/Shreyasdbz/reecho/issues/4).

## Context

Spoken snippets are stored locally as a JSON array with stable UUIDs. Their
names are case-insensitively unique because the dictation command must select
one text block. Snippets can contain private text and must not travel with a
Studio library or the dictionary merely because either of those syncs.

[ADR 0003](0003-local-first-scope.md) sets a local-first policy.
[ADR 0010](0010-studio-library-folders.md) establishes explicitly selected
folders, locally cached data, coordinated file access, and one portable
document per writing Mac. The app does not have an iCloud ubiquity container
or CloudKit entitlement; Studio relies on Finder and the selected provider,
not an app-owned container.

## Decision

- The **Sync spoken snippets** toggle in **Settings → Storage** is off by
  default. Turning it on offers **Create Sync Folder** for the first Mac
  and **Join Existing Folder** for the others. Create writes the identity
  marker without replacing an existing one. Join only reads the existing
  marker. If it hasn't arrived, sync stays off and Settings offers a retry
  after the provider delivers it. Cancelling keeps sync off. The setting
  names the folder and explains that only snippet
  names and insertion text are shared, not recordings, dictation history, or
  dictionary words. Sync never inherits the Studio library or its opt-in.
- Keep one private local replica as the source of truth for editing and
  spoken expansion. Read the legacy array on migration, retaining its UUIDs
  and exact text. Save the versioned replica atomically and keep the legacy
  file intact. Neither a failed migration nor an unavailable transport
  should replace local data with an empty snapshot.
- Sync behind a transport protocol. The initial implementation exchanges
  versioned, bounded JSON documents in the explicitly selected folder, with
  one document per writer, no direct network requests, and no entitlement
  changes. Use coordinated reads and writes and reject malformed documents
  and unexpected folder identities. A file provider may copy those
  documents off this Mac; the UI discloses this before enabling sync.
- Compare per-snippet logical modification timestamps, then stable writer
  IDs to break ties. A tombstone permanently retires an ID; deliberately
  adding the same name again creates a new ID. Retain tombstones while an
  offline replica can still return. Preserve the newer text for concurrent
  edits and record the losing text locally as a conflict. For independent
  IDs with the same normalized name, expose only the deterministic winner
  to the spoken command and record the other as a conflict. Deleting a
  visible name also retires any known hidden duplicates. Alternate text
  can be copied from **Sync conflicts** in the Spoken Snippets editor.
- Turning sync off stops exchanges and leaves the current merged snippets
  on this Mac, where they remain editable. Previously shared documents
  stay in the chosen folder. Changing destinations requires a fresh
  explicit opt-in; the confirmation must say that the current local
  snippets will be shared with the newly selected destination.

## Verification and release gate

Use two independent local stores and one shared test folder to verify
migration, delayed marker delivery, edits in both directions, conflicting
edits and duplicate names, deletion after a peer returns online, and opt-out
without data loss. Check the off, setup choice, waiting, and enabled
settings states on macOS. A local folder and a Mac VM
do not demonstrate cross-device delivery: test two physical Macs using
iCloud Drive before releasing or advertising iCloud snippet sync.

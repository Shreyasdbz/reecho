# ADR 0010. Studio libraries in Finder and iCloud Drive

Accepted 2026-11-28. Extends [ADR 0003](0003-local-first-scope.md) for explicitly saved Studio documents.

## Decision

Studio defaults to a library in Application Support/Reecho/Library. A user can choose iCloud Drive and confirm a parent in Finder. Reecho checks that macOS identifies it as an iCloud item, then opens or creates **Reecho** inside it. Selecting the Reecho folder itself opens it directly. **Choose Folder** opens the exact directory selected in Finder. That directory can be on another volume or managed by another sync provider.

A switch opens another library. Existing recordings stay in their current folder, so choosing iCloud never uploads old recordings as a side effect. To open one library on two Macs, choose the same folder on both. Reecho remembers a bookmark on each Mac and checks the library identifier before use. If a volume disconnects, access is denied, or an expected library is missing, Studio reports the problem. The user can reconnect or choose a different library. Reecho only creates the external library after the user chooses a folder.

Saved memo documents belong here. Regular dictation audio is ephemeral. Transcript history, settings, shortcuts and model caches stay on each Mac. Dictionary syncing requires a separate opt-in to a particular library.

## Dictionary sync

Enabling dictionary sync for the first time seeds a library-specific local replica from the current Mac’s original dictionary. Disabling it restores the original SQLite dictionary. Switching libraries only sends words to a destination that this Mac explicitly enabled. Each Mac can read and edit its cached dictionary while its provider is offline. The hotkey pipeline only reads local memory.

The portable format uses one versioned JSON snapshot per writing Mac in the library’s Dictionary folder. Each entry has a stable ID and a logical generation. A deletion permanently retires the entry ID so a stale device cannot restore a deleted word. Adding the word again creates a fresh ID. For competing edits, higher generations win and the writer ID breaks ties. Independently added entries with equivalent spellings appear once. Deleting such a word records tombstones for every known equivalent entry. Local sync state is saved atomically before an edit is acknowledged. Missing or damaged remote documents leave local words available. The original SQLite database stays in Application Support.

Tombstones propagate to peers when their providers deliver updates; offline Macs can retain earlier data until they reconnect. Turning sync off stops new exchanges and preserves the library’s existing files. Finder and the storage provider own sharing, trash and file-version retention.

## Provider behavior

macOS handles iCloud Drive authentication, storage quota, transport and propagation. Choosing iCloud allows Apple to store the library’s recordings and transcriptions under the user’s Apple Account. Reecho adds no server, credentials or application network request. Finder shows transfer and availability status. A saved file can exist locally before the provider has uploaded it. A file-provider folder chosen as a custom location may also copy documents off the Mac.

Studio uses coordinated file operations to publish and read documents. A known cloud-only item requests a download and reports when it is waiting. An unresolved iCloud conflict leaves the file intact for recovery in Finder. Unique memo folders avoid competing writes to a single shared catalog. External selection stores a bookmark and identifier, leaving personal folder paths outside the synced documents.

[Apple’s iCloud download states](https://developer.apple.com/documentation/foundation/urlubiquitousitemdownloadingstatus) and [file coordination](https://developer.apple.com/documentation/foundation/nsfilecoordinator).

## Verification

`swift test --package-path packages/ReechoCore --filter Library` exercises local fixtures for choosing, reopening, renaming and losing a library. Independent replicas cover edits while disconnected, simultaneous edits, deletion propagation, duplicate spellings and damaged snapshots.

On a Mac with an active iCloud Drive account, set `REECHO_TEST_ICLOUD_PARENT` to a writable iCloud Drive directory and run `swift test --package-path packages/ReechoCore --filter LibraryDriveIntegrationTests`. The test creates a unique temporary folder, waits for iCloud to report a synthetic transcript uploaded, evicts and reads it back, exchanges an invented dictionary word, then removes its files. This checks the actual provider on one Mac. Delivery to a second physical device requires a separate check.

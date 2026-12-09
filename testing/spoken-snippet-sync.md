# Spoken snippet sync

The folder-backed transport is described in
[ADR 0018](../docs/architecture/decisions/0018-spoken-snippet-sync.md).

## Local verification

Run `swift test --package-path packages/ReechoCore --filter SpokenSnippet`.
The sync suite uses two separate local stores and a third folder for
exchange. It covers legacy migration, edits in both directions, concurrent
edits and duplicate names, deletion against an offline edit, opt-out, and
unreadable or replaced destinations. The existing snippet suite covers
speech expansion and preservation of multiline text.

In a Debug app, open **Settings → Storage → Spoken Snippets**. Confirm that
sync starts off, cancelling the folder picker leaves it off, and the
setting identifies where it will copy snippet names and insertion text.
Select a dedicated local folder with invented snippets, then confirm it
is named in Settings. Turn sync off and check that the snippet still
appears in **Dictionary → Spoken Snippets…**.

## Two-Mac release gate

On two physical Macs, use a dedicated test folder in iCloud Drive and
invented snippets. Studio and dictionary sync need not be on.

1. Opt in to the same folder on both Macs. Add a snippet on each Mac.
   Check delivery in both directions and expand each one using dictation.
2. Disconnect one Mac, edit the same snippet on both, then reconnect.
   Check that both have the same active text and can access the alternate
   text under **Sync conflicts**.
3. Delete a snippet while the other Mac is offline. Edit that snippet on
   the offline Mac, reconnect, and check that it is not restored.
4. Turn sync off on one Mac. Check that its current snippets stay
   editable, a later edit does not reach the other Mac, and the shared
   files stay in the chosen folder.

Record macOS versions and whether updates arrived automatically or
required **Sync Now**. A local shared folder verifies file exchange, not
iCloud upload, eviction, or delivery.

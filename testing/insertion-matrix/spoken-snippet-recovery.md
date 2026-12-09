# Spoken snippet insertion and recovery on macOS

On macOS 26.6.2, build Reecho in Debug and set
[`REECHO_DEBUG_AUDIO`](../../apps/mac/README.md) to a synthesized recording of
“Insert snippet email signature.” Save the snippet with the two lines below.
Keep History and Expand Spoken Snippets enabled. Leave Format Text on.

```text
Thanks,
Avery ✨
```

## Without Accessibility

With a blank TextEdit document focused, start and stop Debug dictation.
Recognition and expansion ran, but the document stayed blank. History listed
the new TextEdit transcript as **Not inserted** with the reason “Not inserted:
Accessibility permission is missing.” When the rebuilt app’s old permission
no longer matched its code signature, System Settings required administrator
authentication to grant it again.

Selecting that new row in History and choosing **Copy Transcript** recovered
the expanded snippet. A UTF-8 byte comparison passed against both the
clipboard contents and the TextEdit document after manual paste, including
the line break and emoji. This confirms recovery when Accessibility is
missing, not delivery through Reecho’s insertion chain.

## With Accessibility

After adding the rebuilt Debug app in System Settings → Privacy & Security →
Accessibility, run the same cue with a blank TextEdit document focused. Repeat
in a blank Stickies note. Both fields contained the saved snippet byte for byte,
including the newline and emoji (`5468616e6b732c0a417665727920e29ca8`). History
recorded both insertions as **Inserted**.

To check **Re-insert Transcript**, focus a new blank TextEdit document, open
Reecho History, and choose **Re-insert Transcript** on the earlier failed
entry. Reecho closed History and inserted the exact saved bytes in TextEdit.
The original History entry changed from failed to inserted, and its old
permission error cleared. This check did not use manual paste.

Live-microphone checks are separate release gates.

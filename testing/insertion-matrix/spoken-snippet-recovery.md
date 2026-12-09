# Spoken snippet recovery on macOS

On macOS 26.6.2, build Reecho in Debug and set
[`REECHO_DEBUG_AUDIO`](../../apps/mac/README.md) to a synthesized recording of
“Insert snippet email signature.” Save the snippet with the two lines below.
Keep History and Expand Spoken Snippets enabled. Leave Format Text on.

```text
Thanks,
Avery ✨
```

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

Still open: after granting Accessibility to the current Debug build, repeat
with TextEdit and another native multiline field, and verify **Re-insert
Transcript** from History. Live-microphone checks are separate release gates.

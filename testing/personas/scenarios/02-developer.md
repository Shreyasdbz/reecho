# Scenario 2: dictating into a terminal and an editor

Persona: [Dev](../personas.md#dev-developer-in-a-terminal-and-an-editor).
Onboarding is already done; this is a working session.

## Starting state

Reecho running and ready, all permissions granted, model installed. An external
keyboard without `fn` (or a hotkey other than `fn` configured). Open:
Terminal with a shell prompt, VS Code with an empty file, and the
[insertion matrix page](../../insertion-matrix/fields.html) in a browser.
Put a known string on the clipboard: `echo -n "CLIPBOARD-SENTINEL" | pbcopy`.

## Steps

1. If the default hotkey is `fn`, change the hotkey in the app to one this
   keyboard has.
2. Terminal: hold the hotkey, **say** "git commit dash m fix the resampler
   off by one in the edge trim stage", release. Do not press Return.
3. VS Code: hold the hotkey, **say** "This function returns nil when the
   buffer is empty, so the caller in pipeline dot swift has to check the
   sample rate first.", release.
4. Paste with ⌘V into the VS Code file.
5. Browser page: dictate the same sentence as step 3 into the `textarea` and
   into the `contenteditable` field.
6. Terminal: start `sudo -k true` so the password prompt (secure input) has
   focus; hold the hotkey, **say** "this must not be typed", release. Cancel
   the prompt with ⌃C.
7. Switch to the editor within one second of releasing the hotkey on a
   dictation started in Terminal (dictate "focus moved").
8. Start a dictation and press Escape while holding the hotkey.

## Criteria

| ID | Criterion |
| --- | --- |
| 2.1 | The hotkey can be changed in the app without editing files, and the new hotkey works at once. |
| 2.2 | **must** Step 2 puts the text on the shell command line and does not run it (no Return sent). |
| 2.3 | The technical words survive: "resampler", "edge trim", "nil", "pipeline", "sample rate". Record both texts exactly and count wrong words. |
| 2.4 | **must** Step 3 inserts at the cursor in VS Code. Record the time from release to text for steps 2 and 3. |
| 2.5 | **must** Step 4 pastes `CLIPBOARD-SENTINEL`: the clipboard is what it was before dictating. |
| 2.6 | Both browser fields receive the text once, with no duplicate and no missing first character. |
| 2.7 | **must** Step 6 types nothing into the password prompt, tells the user that the field is secure, and the transcript is still available from the menu or history. |
| 2.8 | **must** Step 7: the text is not lost. It is inserted in the app that has focus or kept for "Paste Last Transcript", and the app says which. |
| 2.9 | Step 8 cancels: nothing is inserted, the indicator goes away, an Escape is not left stuck in the editor. |
| 2.10 | Dictating does not change the editor's content other than at the cursor (no stray characters from the hotkey itself). |

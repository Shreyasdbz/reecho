# Personas

Four people Tier 0 has to work for. Each scenario names one of them; when you
run it, act within what that person knows and expects.

## Maya: first-time, non-technical

Writes long emails and documents on a MacBook Air with its built-in
microphone and keyboard. Heard that dictation saves time. Has never granted
Accessibility to an app and does not know what it is. Does not open a terminal,
does not read a README, and gives up when a screen does not say what to do
next. Expects: install, be told what to allow and why, press a key, talk, see
text.

Cares about: plain words, never losing what she said, knowing when the app is
listening.

## Dev: developer in a terminal and an editor

Works in Terminal or iTerm2, VS Code and a browser, on an external keyboard
without an `fn` key. Dictates commit messages, code review comments and
prompts for coding agents; the text is full of identifiers, file names and
commands. Reads documentation when needed and will change a hotkey. Notices
latency and anything that touches the clipboard.

Cares about: text arriving at the cursor in every app, the clipboard coming
back as it was, technical words surviving, the hotkey not colliding with the
editor.

## Sam: denied a permission

Clicked "Don't Allow" on the microphone prompt out of habit, and never opened
System Settings for Accessibility. Then tries to dictate. Later, grants
everything, and later still an update or a settings change takes one grant
away again.

Cares about: being told what is wrong in the place they are looking, one click
to the right settings pane, and the app recovering without a restart.

## Lucía: speaks Spanish, system in Spanish

macOS language is Spanish; she dictates in Spanish and sometimes in English.
Parakeet TDT v3 lists Spanish among its languages
([ADR 0004](../../docs/architecture/decisions/0004-parakeet-v3-through-fluidaudio.md)).
She does not expect to configure a language before the first dictation.

Cares about: Spanish coming out as Spanish with its accents and `ñ`, not being
transliterated or translated, and switching to English without a setting.

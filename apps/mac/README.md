# Reecho for macOS

The app target: views, lifecycle and system integration. Logic lives in
[`packages/ReechoCore`](../../packages/ReechoCore).

```sh
brew install xcodegen
cd apps/mac && xcodegen     # generates Reecho.xcodeproj (not committed)
open Reecho.xcodeproj
```

Requires macOS 14 or later and Xcode 16 or later.

## Hotkey permissions

The global hotkey needs Accessibility (or, to observe keys without consuming
them, Input Monitoring). The menu offers to request it when it is missing. A
locally built app is ad-hoc signed, so each rebuild changes its identity and
macOS drops the grant: switch Reecho off and on again in System Settings >
Privacy & Security > Accessibility, or run
`tccutil reset Accessibility app.reecho.mac` and grant it again.

Session transitions are logged:
`log stream --info --predicate 'subsystem == "app.reecho.mac"'`.

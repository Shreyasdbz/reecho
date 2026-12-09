# Tier 1 personalization acceptance

[Board #10](https://github.com/users/Shreyasdbz/projects/10) and
[epic #2](https://github.com/Shreyasdbz/reecho/issues/2) track Tier 1.
The two cards still In Progress after #168 merged were **App formatting and
pipeline** and **Format spoken numbers in dictation**. The first was waiting
for the Pipeline search and timing work to merge; the second was waiting for
review and merge. Both are complete within the VM scope.

| Area | Evidence |
| --- | --- |
| Spoken snippets and Dictionary | [Direct multiline insertion and History recovery](spoken-snippet-recovery.md) verified TextEdit, Stickies, Copy Transcript and Re-insert Transcript. |
| Correction review | [#161](https://github.com/Shreyasdbz/reecho/pull/161) verified suggestion, replacement, empty, unchanged and unsupported states. Learning still requires explicit confirmation. |
| App formatting | [Field verification](../../docs/product/app-formatting.md#design-and-verification) covered TextEdit document and Save As fields, Safari Smart Search, Finder Go to Folder, and a native editable combo box. |
| Dictation Pipeline | [#163](https://github.com/Shreyasdbz/reecho/pull/163) verified stage-name search and observed a skipped Dictionary stage in Latest Dictation Timings. The timings exclude capture and insertion. |
| Spoken numbers | [#168](https://github.com/Shreyasdbz/reecho/pull/168) added contextual year and phone cases and toggle and protection tests. The [corpus report](../../packages/ReechoEvals/Reports/spoken-numbers.md) found no change in hypotheses. |

## Format Text in TextEdit on the merged build

On macOS 26.6.2, use the Debug build containing #168 and the
[file-driven dictation source](../../apps/mac/README.md#driving-the-interface-without-a-microphone-debug-builds).
For each run, focus a fresh TextEdit document, leave App Formatting at its
default for TextEdit, and play the same synthesized fixture:

```sh
say -r 118 -o /tmp/reecho-tier1.aiff 'During the year seventeen fifty five. The tenth time. Their local phone number is four zero eight six three six two.'
```

| Format Text | Inserted text |
| --- | --- |
| Off | `During the year 1755, the tenth time, their local phone number is 4086362.` |
| On | `During the year 1755, the 10th time, their local phone number is 4086362.` |

The ordinal changed only with Format Text enabled. Parakeet already wrote the
year and phone digits in both runs. This verifies real-field delivery,
the toggle, and that already-written digits are left alone; it does not
exercise spoken year or phone conversion in the app. Those positive cases
are covered by the formatter tests. No Accessibility re-grant was needed.

Physical keyboard verification ([#32](https://github.com/Shreyasdbz/reecho/issues/32)),
the two-Mac/live-microphone release assessment ([#34](https://github.com/Shreyasdbz/reecho/issues/34)),
two-client iCloud delivery ([#85](https://github.com/Shreyasdbz/reecho/issues/85)),
signed History and scheduled-install dogfood ([#51](https://github.com/Shreyasdbz/reecho/issues/51)),
and signing and notarization remain open. Decoder-level Dictionary biasing
is deferred until a speech engine supports it.

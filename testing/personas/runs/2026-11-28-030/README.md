# Reecho 0.3.0 interface and installation review

The native candidate was built from `04de8cf`. The [review criteria](../../../../docs/design/interface-review.md) describe the tasks and the evidence each needs.

## Interface iterations

An engineer exercised the native Studio on an Apple M5 Pro using invented recordings. With three memos in the library, the selected row owned the displayed transcript, playback and deletion. Pausing retained the playhead. Seeking, resuming and choosing a different memo operated on the selected recording. The narrow-window pass exposed a clipped library row. The revised layout was checked again at the minimum window size in light and dark appearance. The [Studio image](../../../../docs/images/voice-memo-studio.webp) shows the resulting interface.

The first run of the public 0.2.1 build on a clean guest raised the system Accessibility request over the welcome screen. The 0.3.0 fix defers the global keyboard probe until the person reaches the permission step or has granted access. Its regression test failed before the fix and passed afterward.

The profile-switching, interrupted recording and iCloud provider runs have [separate evidence](../2026-11-28-studio/README.md). These are engineering walkthroughs. No independent participant or spoken VoiceOver study was run.

## Release artifact

Reecho 0.3.0 (build 5), SHA-256 `145e8ab922a19eec32220c52cf110a192aa43364bc755de18d11386755d7694a`. Apple notarized the personal-team Developer ID build. The stapled app passed signature verification, Gatekeeper and the host pre-distribution check. The universal archive contains arm64 and x86_64. Runtime checks below used arm64 macOS 26.6.2 guests on one physical host.

The upgrade guest ran the published 0.2.1 from Applications. Its Check for Updates dialog read a locally staged, separately signed feed and showed the embedded release notes. Install Update, then Install and Relaunch, replaced the app with build 5. The running app retained its completed setup preference. Its code-directory hash matched the notarized app. The public feed uses the same ZIP and signing key.

The install guest started without Reecho preferences, data, models or permission grants. Finder moved the quarantined app into Applications. Gatekeeper, configured for the App Store and known developers, accepted the app and displayed the standard downloaded-app confirmation. The first windows in order were Welcome, Microphone access, and Type in other apps. macOS requested the microphone and Accessibility only after their respective buttons were pressed. A previous candidate prompted over Welcome when the default output was a duplex virtual device. A process sample located that prompt in sound cue preparation. The final candidate opened Welcome without it.

The clean guest downloaded and loaded Balanced through setup. A synthesized sentence was played through a virtual Core Audio input under the release app’s normal microphone permission. Holding Control–Option via the guest keyboard put “Bring the blue notebook to the library on Tuesday.” into the practice field. Open Reecho took the user to Quick Guide. Repeating the shortcut in TextEdit inserted the same sentence in a new line, confirmed by reading the saved document. Studio recorded the same input, saved its CAF and transcript, and played the selected memo. The test used a virtual input and keyboard. Acoustic microphone quality, physical Intel execution and delivery between two physical Macs remain unverified.

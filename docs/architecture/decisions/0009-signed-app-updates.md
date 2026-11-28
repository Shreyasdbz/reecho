# ADR 0009: Signed macOS updates

Status: accepted, 2026-11-28. Extends [ADR 0003](0003-local-first-scope.md).

## Decision

Reecho accepts an optional update connection to its release website. The
updater checks on demand by default. Users can choose daily or weekly checks
and separately opt into background installation. Sparkle owns scheduling,
download, verification, installation, and relaunch. Reecho postpones
update-driven relaunch while a dictation or setup is in progress.

The app pins a Reecho-specific Ed25519 public key. Sparkle requires a signed
appcast with Reecho's bundle identifier and verifies the archive before
extraction. Each release ZIP contains the personal team's Developer ID-signed,
notarized app. The signing key stays in the owner's login Keychain. Only the
public key, signed appcast, and public release files are distributable.

The appcast rides with the website build and points to immutable, versioned
ZIPs on its release volume. Deploy the matching appcast and ZIP together.
The network sees ordinary connection metadata. Sparkle system profiling is
disabled. Dictation, audio, transcript history, and dictionary entries remain
on-device.

## Alternatives

A custom updater would need to implement signature verification, safe
extraction, and installation and relaunch across supported macOS versions.
Sparkle provides those mechanisms and its native update dialogs. App Store
distribution is outside the project’s direct-distribution decision.

[Official Sparkle documentation](https://sparkle-project.org/documentation/)

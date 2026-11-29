# macOS direct distribution

Reecho ships from [reechovoice.com](https://reechovoice.com/) and GitHub. Both channels use the same
Developer ID-signed, notarized ZIP. The app uses macOS Accessibility for
global dictation and insertion at the cursor.

## Archive

From the repository root, run:

```sh
infra/macos/archive.sh "$PWD/Reecho-local.xcarchive"
```

This generates the Xcode project, archives Release for generic macOS, and
checks the archived executable and privacy manifest. This unsigned archive
is for local preflight. The archive uses the bundle ID and version settings in
[`apps/mac/project.yml`](../../apps/mac/project.yml).

## Sign and package

1. Build the release archive in Xcode using the owner's personal Apple
   Developer team and `app.reecho.mac`. In Organizer, distribute using
   Developer ID and export the notarized app. Check the selected team before
   signing. [Apple signing guidance](https://developer.apple.com/developer-id/)
2. Confirm the exported app has a stapled ticket. If necessary, staple the
   notarized app with `xcrun stapler staple /path/to/Reecho.app`.
   [Apple notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow)
3. Package the exported app with the personal team ID and a versioned filename.

   ```sh
   app=/path/to/Reecho.app
   version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
   infra/macos/package.sh "$app" PERSONAL_TEAM_ID "$PWD/Reecho-${version}-macOS.zip"
   ```

   The command checks the bundle identifier, signature, team, stapled ticket
   and Gatekeeper assessment before creating the ZIP. Keep the printed
   SHA-256 with the release notes.

## Test and publish

- Install the final ZIP as a download on a clean Mac. Verify Gatekeeper,
  onboarding, microphone and Accessibility permission, the pinned model
  download, physical-key dictation into another app, and history recovery.
  Verify each claimed architecture at runtime. The archive's slices only
  establish build coverage.
- Review the Git history, branches, issue content, and third-party notices
  before opening the repository. Keep credentials, archives, diagnostics,
  and personal transcripts out of the repository. Make the privacy policy
  accessible to downloaders.
- Publish the same ZIP and checksum to GitHub Releases and the website.
  Identify the source tag used to build it. GitHub protects published `v*`
  tags against updates and deletion. Publish corrections under a new version.
  Keep signing keys and
  notarization credentials in the owner's personal account and keychain.

Xcode's Custom distribution flow can select a team for an archive without
team metadata. Choose Direct Distribution, Upload, the personal team,
and automatic signing. If that team has granted cloud-managed Developer ID
access, Xcode can sign and notarize using the team's cloud certificate.
Export after notarization succeeds, then run the packaging checks above.
See [Apple's Developer ID roles](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/).

## Publish a software update

Make the build number (`CURRENT_PROJECT_VERSION` in `apps/mac/project.yml`)
strictly greater than the previous release. Use the same Developer ID team
and Sparkle public key. After packaging and passing Gatekeeper, place the
ZIP by itself in a release staging directory and run Sparkle's
`generate_appcast` from the same pinned version as the app:

```sh
generate_appcast --account app.reecho.mac.updates --maximum-deltas 0 --embed-release-notes \
  --download-url-prefix https://reechovoice.com/downloads/ \
  --link https://reechovoice.com/ /path/to/release-staging
# Add <sparkle:bundleIdentifier>app.reecho.mac</sparkle:bundleIdentifier>
# directly inside the generated <channel>, then sign again.
sign_update --account app.reecho.mac.updates /path/to/release-staging/appcast.xml
sign_update --account app.reecho.mac.updates --verify /path/to/release-staging/appcast.xml
```

The generated feed and archive already have signatures. Keep that XML
byte-for-byte as `apps/web-gtm/public/appcast.xml`. Include the short release note beside the archive as a same-named .txt file before generating the feed. Check that the previous app displays it in the install dialog. Regenerate the signature
if the feed or release notes change. Ship the feed with the website build
and seed its ZIP and checksum at the same time using the
[website release procedure](../../apps/web-gtm/README.md).
Re-download and verify the published files. Test with an updater-enabled
build whose build number is lower. Existing versions through 0.1.1 require
one manual download to get the updater.

Older updater-enabled builds still poll
`https://reecho-production.up.railway.app/appcast.xml`. Keep the Railway
hostname attached to the same service so those builds can fetch the feed
and the older signed enclosure URLs still work. Keep the existing signed
feed unchanged for a site-only migration; the next signed feed can use the
canonical domain without breaking older clients.

The private signing key is stored in the owner's login Keychain under the
Sparkle account `app.reecho.mac.updates`. Keep key backups in owner-controlled
secret storage. The website and Railway do not need a private signing key.
[Signing Sparkle updates](https://sparkle-project.org/documentation/)

Beta features are labeled inside the app and ship in the regular signed feed. Use the same download on the website and GitHub Releases.

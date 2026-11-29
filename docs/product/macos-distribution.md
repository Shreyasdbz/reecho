# macOS direct distribution

Reecho ships from [reechovoice.com](https://reechovoice.com/) and GitHub. Both channels use the same
Developer ID-signed, notarized ZIP. The app uses macOS Accessibility for
global dictation and insertion at the cursor.

## Release checklist

Use this checklist for every macOS release, including fixes. Keep the existing
download and signed feed live until the replacement ZIP and feed are ready.

### Prepare and review — release maintainer

- [ ] Review changes since the last published tag. Bump `MARKETING_VERSION`
  and increase `CURRENT_PROJECT_VERSION` beyond the latest signed appcast
  in [the Mac project](../../apps/mac/project.yml).
- [ ] Add `releases/<version>.md` for the GitHub release and
  `releases/<version>.txt` for the short in-app update notes (paths relative
  to this guide). Add the versioned [blog post](../../apps/web-gtm/README.md#publish-a-blog-update);
  set its date to the publication day before shipping.
- [ ] Update the [feature set](feature-set.md) with a link to the versioned
  notes, and update affected onboarding, privacy, and help docs. Check
  shipped issues and outstanding follow-ups on the
  [project board](https://github.com/users/Shreyasdbz/projects/10).
- [ ] Update homepage and guide copy, design, and screenshots where the
  shipping workflow changed. Capture before/after for changed visual
  surfaces and after-only for new ones. Use invented content in captures.
- [ ] Run `scripts/release-check.sh <version>` and the
  [browser suite](../../apps/web-gtm/README.md#app-examples-and-browser-checks).
  Run `scripts/ci-local.sh` on the exact PR head on a Mac and complete the
  relevant persona, audio, and insertion checks before merging. Record the
  source commit to be tagged as `v<version>`; do not move published tags.

### Sign and validate — owner's Mac

- [ ] Archive the tested release source, then sign with the owner's
  Developer ID, notarize, staple, and [package](#sign-and-package). Supply
  the ZIP and its SHA-256 sidecar; do not share signing credentials.
- [ ] Install that ZIP on a clean Mac and follow the
  [release test](#test-and-publish). Generate and verify the
  [Sparkle appcast](#publish-a-software-update) with the pinned tool version,
  the owner's Keychain signing key, and the `reechovoice.com` enclosure URL.
  Test installation from the previous signed build and check its in-app
  release notes. Hand off only the public ZIP, checksum, and signed XML.

### Publish and verify — release maintainer

- [ ] Publish the tested source tag and GitHub Release with the prepared
  Markdown notes and the exact signed ZIP and checksum.
- [ ] Stage the signed XML unchanged and seed the same ZIP and checksum
  into the [Railway release volume](../../apps/web-gtm/README.md#download-link).
  Keep older files and the volume mount. Set the build-time
  `REECHO_DOWNLOAD_URL` to the new enclosure URL and deploy the matching
  feed, blog, homepage and guide together. Do not trigger a separate deploy
  when setting the variable.
- [ ] On the live site, open the homepage, guide, blog and privacy policy.
  Check the version link, canonical URL, sitemap and robots file. Fetch the
  appcast, ZIP and checksum on the canonical host and the legacy Railway
  host, compare the feed bytes and verify the downloaded ZIP against the
  checksum from both Railway and GitHub. Verify an older build discovers
  and installs the live update on a Mac. Record results and finish the
  release-related issue and board updates.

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
   shasum -a 256 "Reecho-${version}-macOS.zip" > "Reecho-${version}-macOS.zip.sha256"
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
ZIP in a release staging directory and copy `releases/<version>.txt` from
beside this guide to `Reecho-<version>-macOS.txt` next to the ZIP. Run Sparkle's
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
byte-for-byte as `apps/web-gtm/public/appcast.xml`. Check that the previous
app displays the notes in the install dialog. Regenerate the signature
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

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
- [ ] Before releasing spoken snippet sync, verify delivery in both directions
  on two Macs using iCloud Drive, including an offline edit, a deletion, and
  opt-out. Follow the [snippet sync test](../../testing/spoken-snippet-sync.md).

### Sign and validate — owner's Mac

- [ ] Complete the [one-time setup](#one-time-setup), then run the
  [release command](#per-release-one-command) on the tested commit. It signs,
  notarizes, staples, packages, and verifies the update.
- [ ] Install the output ZIP on a clean Mac and follow the
  [release test](#test-and-publish). Test installation from the previous
  signed build and check its in-app release notes. Hand off only the public
  ZIP, checksum, signed XML, and release notes; do not share credentials.

### Publish and verify — release maintainer

- [ ] Publish the tested source tag and GitHub Release with the prepared
  Markdown notes and the exact signed ZIP and checksum.
- [ ] Stage the signed XML unchanged and seed the same ZIP and checksum
  into the [Railway release volume](../../apps/web-gtm/README.md#download-link).
  Keep older files and the volume mount. Check the volume has room for the
  new ZIP and checksum before deploying. Startup copies the files before
  the website can serve traffic. Set the build-time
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

### One-time setup

1. Install full Xcode, select it in Xcode → Settings → Locations, open it to
   finish setup, and run `brew install xcodegen`.
2. Install your **Developer ID Application** certificate and private key in
   your login Keychain. Confirm `security find-identity -v -p codesigning`
   lists it. If there are multiple Developer ID Application identities, use
   `--identity SHA1` or `REECHO_DEVELOPER_IDENTITY` to pick the correct team.
3. Store the notarization credentials in Keychain. The command prompts for
   credentials; use an app-specific password for your Apple ID, not your
   normal password. Confirm the profile works:

   ```sh
   xcrun notarytool store-credentials reecho-notary
   xcrun notarytool history --keychain-profile reecho-notary
   ```

4. Download the official Sparkle **2.10.1** tools, matching the app's pin:

   ```sh
   tools_dir="$HOME/.local/share/reecho/Sparkle-2.10.1"
   mkdir -p "$tools_dir"
   curl -fL https://github.com/sparkle-project/Sparkle/releases/download/2.10.1/Sparkle-2.10.1.tar.xz |
     tar -xJ -C "$tools_dir"
   "$tools_dir/bin/generate_keys" --account app.reecho.mac.updates -p
   ```

   Restore the **existing** Sparkle private key to your login Keychain under
   `app.reecho.mac.updates` if it isn't present. Use `generate_keys --account
   app.reecho.mac.updates -f /secure/path/to/key-backup` if you have a Sparkle
   key backup. Do not generate a replacement: the app requires the public
   key already in `apps/mac/project.yml`. Never store the backup in the repo.

For cloud-managed Developer ID, sign in to the owner's personal team in
Xcode → Settings → Accounts. Xcode signs and submits the archive using that
account, so steps 2 and 3 are only needed for local Developer ID signing.

### Per release: one command

From a clean checkout of the tested release commit, run:

```sh
scripts/release-sign.sh 0.5.0
```

For the same cloud-managed Developer ID used by previous releases, pass
`--cloud-team TEAM_ID`. Use the team ID from `codesign -dv /path/to/previous/Reecho.app`
and confirm Xcode has access to that team. The cloud dry run checks the shared
prerequisites. Xcode checks account access when export begins.

The default requires `HEAD` to match current `origin/main`. To sign an
explicitly approved commit instead, check it out first and pass
`--sha FULL_TESTED_COMMIT_SHA`. Use `--dry-run` to check prerequisites
(including Keychain credentials and the remote tag) without building,
submitting for notarization, or writing output. Use `--notary-profile NAME`
or `REECHO_NOTARY_PROFILE` for a different profile, and `--sparkle-tools DIR`
or `REECHO_SPARKLE_TOOLS` for a different directory containing the pinned
tools.

If release tooling is reviewed separately from the app commit, invoke the
reviewed script with `--source-dir /path/to/clean/checkout` and the approved
`--sha`. The archive and its release inputs come from that checkout.

On success, `dist/0.5.0/` contains `Reecho-0.5.0-macOS.zip`,
`Reecho-0.5.0-macOS.zip.sha256`, `Reecho-0.5.0-macOS.txt`, and `appcast.xml`.
Keep these together, test before publishing, and tag the printed source
commit after validation. The script does not create a tag, upload a release,
or deploy the website.

### Manual fallback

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
`generate_appcast` from the same pinned version as the app. Copy the current
signed feed into staging first so Sparkle keeps the existing items and URLs:

```sh
cp apps/web-gtm/public/appcast.xml /path/to/release-staging/appcast.xml
sign_update --account app.reecho.mac.updates --verify /path/to/release-staging/appcast.xml
generate_appcast --account app.reecho.mac.updates --maximum-versions 0 --maximum-deltas 0 --embed-release-notes \
  --download-url-prefix https://reechovoice.com/downloads/ \
  --link https://reechovoice.com/ /path/to/release-staging
sign_update --account app.reecho.mac.updates --verify /path/to/release-staging/appcast.xml
```

Check that the channel retains `<sparkle:bundleIdentifier>app.reecho.mac</sparkle:bundleIdentifier>`
and the previous signed items. The generated feed and archive already have signatures. Keep that XML
byte-for-byte as `apps/web-gtm/public/appcast.xml`. Check that the previous
app displays the notes in the install dialog. Regenerate the signature
if the feed or release notes change. Ship the feed with the website build
and seed its ZIP and checksum at the same time using the
[website release procedure](../../apps/web-gtm/README.md).
Re-download and verify the published files. Test with an updater-enabled
build whose build number is lower. Existing versions through 0.1.1 require
one manual download to get the updater.

Reecho 0.5.0 and later use `https://reechovoice.com/appcast.xml`. Earlier updater-enabled
builds still poll `https://reecho-production.up.railway.app/appcast.xml`.
Serve the same signed feed on both hosts and keep the Railway hostname attached
so existing installs can update and older signed enclosure URLs still work.

The private signing key is stored in the owner's login Keychain under the
Sparkle account `app.reecho.mac.updates`. Keep key backups in owner-controlled
secret storage. The website and Railway do not need a private signing key.
[Signing Sparkle updates](https://sparkle-project.org/documentation/)

Beta features are labeled inside the app and ship in the regular signed feed. Use the same download on the website and GitHub Releases.

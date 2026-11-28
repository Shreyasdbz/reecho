# macOS direct distribution

Reecho ships from the project website and GitHub. Both channels use the same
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
   infra/macos/package.sh /path/to/Reecho.app PERSONAL_TEAM_ID "$PWD/Reecho-0.1.0-macOS.zip"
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
  Identify the source tag used to build it. Keep signing keys and
  notarization credentials in the owner's personal account and keychain.

Xcode's Custom distribution flow can select a team for an archive without
team metadata. Choose Direct Distribution, Upload, the personal team,
and automatic signing. If that team has granted cloud-managed Developer ID
access, Xcode can sign and notarize using the team's cloud certificate.
Export after notarization succeeds, then run the packaging checks above.
See [Apple's Developer ID roles](https://developer.apple.com/help/account/certificates/create-developer-id-certificates/).

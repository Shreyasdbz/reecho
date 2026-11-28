# macOS release preflight

From the repository root, run:

```sh
infra/macos/archive.sh "$PWD/Reecho-local.xcarchive"
```

The command generates the Xcode project, archives Release for generic macOS,
and checks the archived executable and privacy manifest. It uses a new output
path and omits distribution signing. Keep the archive and build logs local.
The archive uses the bundle identifier and versions in
[`apps/mac/project.yml`](../../apps/mac/project.yml).

## Mac App Store compatibility

| Area | Current behavior | What a store build needs |
| --- | --- | --- |
| App Sandbox and insertion | The app uses `AXUIElement` to inspect the focused control, detect secure fields, write selected text and try to verify the result. Fallbacks can post keyboard events. | Choose a delivery workflow that fits App Sandbox. Apple's DTS says a sandboxed dictation app has no supported way to identify the focused editable or secure field or confirm a posted paste, with system-wide Secure Event Input as a partial signal. [App Sandbox requirements](https://developer.apple.com/documentation/security/protecting-user-data-with-app-sandbox) · [Apple DTS on sandboxed dictation](https://developer.apple.com/forums/thread/848711) |
| Global keys | The event tap can observe and consume keys. Dictation and insertion rely on permissions checked during setup and continually afterward. | Prototype the store hotkey and its permission recovery without relying on assistive Accessibility. Verify the actual key gestures on supported macOS versions. |
| Model delivery | The first-run model is a pinned download of precompiled Core ML assets. | Bundle the pinned default model for initial review unless Apple confirms the current delivery is acceptable. Preserve model attribution and verify a clean install with networking unavailable. [App Review Guidelines, 2.4.5](https://developer.apple.com/app-store/review/guidelines/#hardware-compatibility) |
| Files and microphone | History, settings and dictionary are local. Dictionary import and export use file pickers. Recording uses the microphone entitlement and usage description. | Use container-relative Application Support, verify the App Sandbox microphone and user-selected file entitlements, and test setup, import, export and retention inside the signed sandboxed build. [Sandbox configuration](https://developer.apple.com/documentation/xcode/configuring-the-macos-app-sandbox) |
| Privacy | The app manifest declares app-private preferences and local timing. The existing policy lives in a private repo. | Review linked SDK API use and actual model delivery before filing privacy answers. Publish a public policy URL and make it accessible from the app. [Required reasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitype) · [App Store Connect privacy](https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-privacy) |
| Signing | No Apple distribution identity was available during local preflight. | Use the owner's personal Apple Developer team. Confirm ownership of the bundle ID, the corresponding App Store Connect record and the distribution signing setup before validating a signed archive in Xcode. [Apple signing guidance](https://developer.apple.com/documentation/xcode/creating-distribution-signed-code-for-the-mac/) |

The archive can compile for an architecture without proving that Parakeet
transcribes on that architecture. Verify the model and live flow on each
architecture and supported macOS version claimed in the listing.

## Product decision

The current delivery promise includes typing at the caret, recognizing a
secure field, and verifying delivery where the destination exposes its text.
Adding App Sandbox alone invalidates that workflow.

The safest store starting point is explicit Copy followed by the user's own
paste, with the transcript still available in history. A separately notarized
direct build can preserve the existing insertion flow. If caret insertion
is essential in the store build, prototype system-supported event posting
with a strict recovery policy and decide whether the reduced target
validation is acceptable before shipping it. The current archive leaves the
user-facing behavior intact.

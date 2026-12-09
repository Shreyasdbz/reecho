# macOS interface polish audit

References: Apple’s [Menus](https://developer.apple.com/design/human-interface-guidelines/menus),
[Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons),
[Alerts](https://developer.apple.com/design/human-interface-guidelines/alerts),
and [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)
guidelines. Use title case for menu commands, sentence case for status and
instructions, and an ellipsis when a command needs more input before it acts.
Prefer labels that name the action and its object, including for icon-only controls.

| Surface | Findings and changes |
| --- | --- |
| Menu bar | Named the recording submenu **Record in Studio** so it is distinct from dictation. **Open Reecho**, **Quit Reecho**, and the disabled **Copy Last Dictation** command keep their names and shortcuts. Starting a memo acts immediately; **Start Meeting…** opens setup. The recording submenu still disappears during processing; a stable disabled presentation needs a follow-up. |
| First run | Explain where processing happens and what the one-time speech model download enables. Give both progress indicators names and call the native practice editor **Dictation practice**. The progress step already has a single accessibility label; the editor’s Tab handling and consent sequence are unchanged. |
| Settings | Describe when processing feedback can move near the cursor and what **Stream dictation text** does. Let the native toggle expose its visible name. Existing settings search and keyboard shortcuts are unchanged. |
| History | Distinguish **No dictations yet**, **History is off**, and no search matches. Name what the reset button clears. The selected-row copy and delete commands are unchanged. |
| Dictionary and Spoken Snippets | Tell users which words to add rather than showing a slogan. Match the **Spoken Snippets…** command to the sheet title. Explain that the snippet command needs its own dictation, and add a spoken hint to links that open the snippet editor. |
| Studio | Give the empty library a heading that names its main action. Label the search focus button **Search Recordings**; keep its existing ⌘F shortcut. Match the swipe delete command to **Delete Recording…** in the menu, since both open confirmation. |
| Alerts and empty states | Put History and Dictionary alert titles in sentence case and keep the existing detail and recovery controls. Shared library empty states already expose their title as a heading and hide decorative symbols from assistive technology. |

## Accessibility follow-up

- **Keyboard and VoiceOver:** Reviewed view order, shortcuts, and accessibility
  labels in source. The native accessibility tree can confirm what a control
  exposes, but does not substitute for a spoken VoiceOver walkthrough or a
  Full Keyboard Access pass over all screens and destructive dialogs.
- **Large text:** Reusable empty states use semantic fonts; the setup window
  and some sheets and editors have fixed dimensions. Check with macOS Larger
  Text where supported and display scaling before changing the layouts.
- **Contrast:** The views use semantic foreground styles for most text.
  Quantitative contrast checks, including tinted controls and secondary text
  in light, dark, and Increase Contrast appearances, remain open.
- **Reduce Motion:** Setup, History, Dictionary, and Studio recording views
  already consult Reduce Motion. This pass adds no motion. A live check of
  setup transitions and recording feedback with the system setting enabled
  remains open.

## Reproduce the visual checks

In a Debug build, drive setup and the library with
`apps/mac/scripts/debug-interface.sh`. Use `onboarding=welcome` for the local
processing message, `onboarding=model health=modelDownloading` for the
progress indicator, and `window=main page=general` for the Dictation section.
Open Dictionary → Spoken Snippets to read the instruction and inspect a
snippet link. For a no-results check in History, search for text that isn’t
in the fixture transcripts, then press **Clear Search and Filter**. Open the
Reecho status menu to inspect **Record in Studio**. Don’t delete existing data
to reach an empty state.

## VM evidence

| Surface | Before | After |
| --- | --- | --- |
| Reecho status menu | [Record](polish-audit/before-menu.png) | [Record in Studio](polish-audit/after-menu.png) |
| First run | [Welcome](polish-audit/before-setup.png) | [Welcome](polish-audit/after-setup.png), [model download](polish-audit/after-model.png) |
| General settings | [Dictation](polish-audit/before-settings.png) | [Dictation](polish-audit/after-settings.png) |
| Dictionary | [Toolbar](polish-audit/before-dictionary.png) | [Toolbar](polish-audit/after-dictionary.png) |
| Spoken Snippets | [Instructions](polish-audit/before-snippets.png) | [Instructions](polish-audit/after-snippets.png) |
| History | — | [No results](polish-audit/after-history-no-results.png) |
| Studio | — | [Populated library](polish-audit/after-studio-search.png) |

The macOS accessibility tree exposed **Downloading speech model** with a
progress value and **Dictation practice** as the focused text area. Pressing
**Search Recordings** focused the Studio search field; pressing **Clear Search
and Filter** cleared the History query and brought the fixture rows back.
The Studio launch view and the never-used library states were reviewed in
source only; this VM had existing fixtures. The spoken hint and alerts were
not checked with VoiceOver.

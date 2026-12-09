# Reviewing the Reecho interface

A first-time user wants to record something, leave the app and find it again. Before changing the library, that person also needs to know what will happen to the recording they already made. Use those tasks to judge the window and its words. A screenshot of the happy path answers neither question by itself.

## What the research contributes

| Evidence | Application in Reecho |
| --- | --- |
| In a controlled essay-writing experiment, Padmakumar and He found that writers who accepted suggestions from InstructGPT produced more similar content across authors. The effect depended on the model and came mainly from its contributions. The experiment measured essays, so it supplies no authorship test for a button label. [ICLR paper](https://arxiv.org/abs/2309.05196) | Look for sentences that could appear in any utility and ask which decision each one supports. Keep conventional control names like Play and Cancel. Inventing a distinctive synonym for a familiar action makes the product harder to learn. |
| On a technical website, Morkes and Nielsen observed faster tasks, fewer errors and better recall after rewriting promotional text into shorter, scannable, factual content. The interventions were bundled and the study concerned web reading. Its results do not establish a universal word limit. [Original study](https://www.nngroup.com/articles/applying-writing-guidelines-web-pages/) | Lead with the difference between the choices. Someone considering Accurate needs the download size and which profile they are using today. A revision hash belongs with the files. |
| Calò and colleagues examined generated web interfaces and found labels that passed structural checks while communicating little about the control. The work used an automated evaluator with a preliminary human comparison. [CHI extended abstract](https://tommasocalo.github.io/papers/26-semacces-chiea.pdf) | Inspect the Mac accessibility tree and operate the control. A named trash button still fails if its name suggests deleting a transcript while its action also deletes the audio. |
| In a benchmark of five generative UI tools, Imteyaz and colleagues found discrepancies between their explanations and the behavior of the generated interfaces, especially on functional requirements. These are results from a web-tool preprint. [Study and method](https://arxiv.org/abs/2607.22928) | Treat an action label, progress message or privacy promise as a claim about the build. Cancel a transcription, relaunch and play the saved file before accepting the words “Recording saved.” |

Apple’s writing sessions show how to name a button by its consequence and how the same voice changes when reporting a failure. Microsoft Fluent gives the most important action visual priority and reserves ordinary buttons for secondary actions. Google Material asks writers to match tone to the user’s situation. GOV.UK pairs validation errors with a specific way forward. These are design practices. The pass conditions below are Reecho’s engineering judgments. [Apple UX writing](https://developer.apple.com/videos/play/wwdc2022/10037/) · [Fluent buttons](https://fluent2.microsoft.design/components/web/react/core/button/usage) · [Material writing exercises](https://codelabs.developers.google.com/codelabs/material-communication-guidance) · [GOV.UK error guidance](https://design-system.service.gov.uk/components/error-message/)

Apple’s Voice Memos gives a selected recording its own playback controls. That pattern helps with ownership: navigation chooses a collection, selection chooses a recording, and playback acts on that selection. Reecho also needs to distinguish actions on the recording from actions on its transcript. [Voice Memos playback](https://support.apple.com/guide/voice-memos/vma2c8c0a040/mac) · [Apple sidebar guidance](https://developer.apple.com/design/human-interface-guidelines/sidebars)

## Pass conditions for a changed surface

Mark each applicable row **pass**, **fail** or **unverified**. Record the build, initial state, action, expected result and observed result. For a failure, save the shortest reproduction. Record the reason when a row does not apply. A good score elsewhere cannot compensate for an action with the wrong target, an untrue data-handling claim, or an unreachable primary control.

| Check | Test and pass condition |
| --- | --- |
| Finding the task | Begin at the menu or main window without the guide open. Find the place to record, retrieve a dictation, or change the library. The selected destination is identifiable by name. Moving between a settings form and a collection keeps the sidebar rows and window controls in position. |
| Knowing what an action affects | Read only the dialog title and action labels, then predict what each choice will do. With two distinct recordings, play and copy the second, cancel deletion, and confirm both remain. Delete that recording and confirm the first still opens. The confirmation identifies the affected audio and text at the correct location. |
| Reading the state | Follow a memo through recording, saving, transcription, cancellation, and completion. Each in-progress message corresponds to active work. When work stops, the screen identifies the saved object and the next available action. Play the file after a transcription failure. |
| Choosing a model | With Balanced active, inspect Accurate without applying it. The screen identifies the active choice and any required download before commitment. A failed switch keeps the current engine available. Check the active name again after a successful switch and relaunch. |
| Understanding storage and permission | Before confirming a folder, answer where new recordings will go and where the previous memo will be. Switch folders, then reopen the first to check the prediction. Read setup and privacy copy with both local and iCloud libraries in mind. Distinguish recording, on-device recognition, file transfer and dictionary opt-in wherever the difference affects consent. |
| Cutting unhelpful text | Temporarily hide each explanatory sentence in the review screenshot. Keep it when its removal hides the next action, the data affected, a cost, a meaningful difference between options, or how to recover. Keep examples that can actually be tried. Remove repeated directions and unsupported praise. Apply this test to text added to compensate for a confusing layout, then try moving the control. |
| Using the available space | Inspect the 780 × 560 pt default window and the 660 × 420 pt minimum (see [Layout.swift](../../apps/mac/Reecho/Design/Layout.swift)) in light and dark appearance. Try an empty library and a populated one with a multi-line transcript. The current state, record/stop control and selected item remain legible. The transcript scrolls without displacing the primary controls. Selection and state remain distinguishable without relying solely on color. |
| Operating without a pointer | With macOS Keyboard navigation enabled, reach the selected destination, recording action, list, playback and confirmation. Escape cancels a destructive dialog. Inspect accessible names, roles, values and selection. Repeat the changed journey with VoiceOver when evaluating spoken usability. A tree inspection alone supplies evidence only for the exposed semantics. [Apple accessibility testing](https://developer.apple.com/documentation/accessibility/performing-accessibility-testing-for-your-app) |

For Studio, start with an empty disposable library and no summary model. Use
**Import Audio…** to choose a short audio fixture, turn off speaker detection,
then confirm the destination and import. Verify that the new recording is
selected and the transcript appears before the summary controls. Close and
reopen Studio, then play it beside a second recording with different audio.
Changing selection must stop the first recording and play only the newly
selected audio. Cancel the picker and the confirmation sheet separately;
neither should add a recording.

## Copy review on the 0.3.0 source baseline

These examples came from commit `73e6060`. Each includes an observable way to reject a proposed fix.

| Earlier wording or layout | What a reviewer should try |
| --- | --- |
| “The audio is saved. A transcript is pending.” | Stop transcription and wait. Nothing is scheduled. A revised state should say what was saved and offer transcription. Reserving progress language for active work prevents a person from waiting indefinitely. |
| “Audio and text stay on this Mac.” | Choose an iCloud Drive library. “Reecho transcribes on this Mac” describes recognition accurately for either location. At the storage decision, state which files the provider can copy. |
| “Practice follows your History settings.” | Dictate the supplied example, then open History with retention enabled. Someone who reads the practice instruction should be able to predict whether the words will appear there. Also check the setting that discards delivered text. |
| Models showed the preview in a segmented picker, with the active name explained in a footer. | Inspect another profile, close the page and dictate. The user should be able to predict which model receives that recording without reading implementation details. |
| Studio used a library header, a list, and a transcript below a horizontal divider, even with one short memo. | Compare a single memo and a longer collection. The layout should make it easy to find another recording and read the selected transcript, without dedicating most of a small window to blank list rows. |

For an independent usability session, give the participant a goal such as “Save a spoken reminder for tomorrow and find it again after reopening the app.” Avoid naming the destination or control. Record the first choice, wrong turns, requests for help, and the participant’s prediction before an irreversible action. Keep an engineer walkthrough, a keyboard test, and feedback from a new user separately identifiable in the results. Re-run the same task after changing a label or moving a control. [GOV.UK moderated testing method](https://www.gov.uk/service-manual/user-research/using-moderated-usability-testing)

Store observations with the [persona runs](../../testing/personas/runs/). A passing unit test can establish that cancelled transcription keeps the file. Only an observed interface run establishes what the person sees at that moment.

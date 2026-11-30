# Delight in the Library

Take Arc’s sense of place, not its chrome. Reecho should feel like a small
workbench: open it, know where you are, and pick up where you left off.

| Moment | Direction |
| --- | --- |
| Find your place | Keep the native source list anchored. Give Library (Studio, History, Dictionary) precedence over preferences and help. Restore the last page; a direct link still takes you straight to its destination. A soft hover tint and a small spring on the selected icon acknowledge intent without moving the list. |
| Jump without the mouse | Make the command bar discoverable. **⌘K** searches destinations and the menu bar's **Start Memo** and **Start Meeting** actions; arrow keys move, Return opens and Escape closes. **⌘1–3** go straight to the three library pages. |
| Nothing here yet | Give each empty state one warm line that names what belongs here and a useful next step. Use plain accent outline symbols, not tinted tiles. No dead ends when a search finds nothing. |
| Open a recording | Make the recording title the reader’s heading. Keep playback and actions anchored to the chosen item, and distinguish copying or sharing its transcript from changing what an assistant can access. |
| Find something you said | Put the transcript first. Use the destination app’s icon, a relative time and a word count as cues; filter by delivery status. Keep Copy, Re-insert and Add Word next to the selected transcript. |
| Teach Reecho a word | Start with the way it should be written. Show sounds-like spellings and replacement text only when supplied. In History, offer words from the selected transcript but let the person edit and confirm before saving. |
| Capture something | Put Memo and Meeting above the library. Keep the input meter, elapsed time and Stop & Save together in a compact bar across main-window destinations. Let real input move the meter and mark live passages as a preview until the saved audio is transcribed. |

## Studio capture layouts considered

- **Chosen: empty-state launchpad and a persistent session bar.** Memo
  starts immediately; Meeting opens setup. The cards sit at the center of an
  empty Studio; with recordings, the same actions move to the window toolbar.
  The capture actions make room for the recording bar during a session. The live
  transcript gets its own view without taking away the library or the sidebar.
  The bar returns you to the transcript, or stops and saves without switching
  pages.
- **Dedicated start screen with a separate Library tab.** More room for the
  two choices, but puts another navigation step between recording and browsing.
- **Separate recorder window.** Keeps the whole main window clear, but adds
  another window to find and manage, especially when a call is already open.

Use SwiftUI controls and materials, semantic text and status colours and the
violet-maroon identity accent. Keep room around headlines and use regular
weights for reading. Use a short spring to acknowledge a change of focus or a
new passage, not to move the whole window. With Reduce Motion, make the change
immediate; text, elapsed time and state labels still carry the meaning.
Check these choices in light and dark, at the minimum window size and with the
keyboard. Keep familiar action names; put personality in the invitation.

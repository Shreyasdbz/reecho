// Crawlable instructions for the public Mac release.
import Image from "next/image";
import { pageMetadata, repository } from "../site";

export const metadata = pageMetadata("/guide/", "How to dictate offline on Mac with Reecho",
  "Set up Reecho, grant microphone and Accessibility access, dictate into another app, and recover a transcript from History.");

export default function DictationGuide() {
  return (
    <>
      <header className="wrap policy-nav"><a className="text-link" href="/">← Reecho</a></header>
      <main className="wrap policy guide">
        <h1>Dictate on your Mac</h1>
        <p>Try your first sentence in Notes. Once it lands there, the same shortcut works in an email draft, a code comment or a chat prompt.</p>
        <h2>Set up offline dictation</h2>
        <ol>
          <li><a href="/">Download Reecho for Mac</a>, unzip it, and drag Reecho into Applications. Open the app to start setup. Reecho requires macOS 14 or later.</li>
          <li>Allow Microphone so Reecho can hear you. In System Settings → Privacy &amp; Security → Accessibility, enable Reecho so it can handle the shortcut and insert text.</li>
          <li>Download the speech model in setup. Once it is ready, dictation works offline. Take the optional Quick Guide tour, try the practice field, or move straight to Notes.</li>
        </ol>
        <h2>Write a sentence with your voice</h2>
        <p>Click in a note. Hold <kbd>fn</kbd>, say “Meet me at the library at ten,” then release. The pill pulses while Reecho transcribes and stays still with Reduce Motion. Your words appear at the cursor. On a keyboard without fn, hold Control and Option together.</p>
        <p>To insert text in short bursts, turn on <strong>Stream dictation text</strong> in General. It’s off by default and works for eligible single- or multi-line dictation in supported TextEdit documents and Stickies notes. One Undo reverses the whole insertion. Other apps use their usual insertion behavior, and Reecho never inserts into password fields.</p>
        <p>When Reecho can locate the focused field reliably, it can show a small processing indicator near it without taking focus. In secure fields or when the target can’t be verified, it uses the usual pill.</p>
        <h2>Record hands-free</h2>
        <p>In Hold to Talk mode, enable double-press to lock in Keys. Press the dictation shortcut twice, speak, then press it again to finish. Escape cancels a recording.</p>
        <h2>Recover a sentence or fix a spelling</h2>
        <p>If you switched apps and the text missed its destination, click the intended field and press Control–Command–V to paste the last transcript. For an older sentence, choose Open Reecho from the menu bar, then History. Search or filter by insertion status, then use History Actions to copy, re-insert, or add a word to Dictionary.</p>
        <p>For names that keep coming out wrong, search Dictionary or add the spelling you want, then put the form Reecho heard under Sounds Like. Try the sentence again in Notes.</p>
        <p>Choose <strong>Review Correction</strong> in History to check a proposed spelling before saving it to Dictionary. Use <strong>App Formatting</strong> for per-app or field-specific rules, and <strong>Dictation Pipeline</strong> to see your stages and change their controls.</p>
        <h2 id="spoken-snippets">Reuse text with spoken snippets</h2>
        <p>Open Dictionary → <strong>Spoken Snippets…</strong> and save a name and text. In its own dictation, say “Insert snippet email signature” to insert the saved text for that name.</p>
        <p>Sync is off by default. In <strong>Storage → Sync spoken snippets</strong>, choose <strong>Create Sync Folder</strong> on the first Mac and <strong>Join Existing Folder</strong> on the others. Pick the same folder; if setup hasn’t arrived, wait for the provider and choose <strong>Try Again</strong>. The provider may copy snippet names and insertion text off the Mac. Turning sync off keeps local snippets, and doesn’t remove copies already shared.</p>
        <h2>Record a memo or meeting in Studio</h2>
        <p>Choose Memo or Meeting in an empty Studio or from the toolbar above saved recordings. You can also start from the menu bar. With your speech model ready, a provisional transcript appears in passages in Live Transcript. Use the recording bar to pause, return to Live Transcript, or Stop &amp; Save while you browse. Hover over the icons to see their names in a narrow window.</p>
        <p>In the Reecho window, press <kbd>⇧⌘N</kbd> to start a memo or <kbd>⌥⌘N</kbd> to set up a meeting. Both actions are in the Studio menu and <kbd>⌘K</kbd>. A conflicting global shortcut takes precedence.</p>
        <Image src="/interface/recording-from-history-0.5.0.webp" width={1050} height={690}
          className="article-image" sizes="(max-width: 44rem) calc(100vw - 2rem), 42rem"
          alt="History open while a Studio memo is recording. The recording bar remains at the bottom of the window." />
        <p>Stop &amp; Save keeps the audio. Reecho transcribes the full recording on your Mac and saves the final text instead of the preview.</p>
        <p>You can still play the saved audio if you stop transcription. Select a memo to move through the recording or copy its transcript.</p>
        <p>For a headphone call on macOS 15 or later, choose Meeting, turn on Include audio from a call app, then pick the app playing the call. For people in the room, leave it off. Turn on Meeting overlay in General if you want floating recording controls while another app is in front.</p>
        <p>Studio adjusts levels for new microphone recordings and adjusts call audio separately before mixing. If your voice is still hard to hear, check the input in macOS Sound settings and move closer to the microphone.</p>
        <Image src="/interface/studio-shortcuts-0.5.1.webp" width={780} height={560}
          className="article-image" sizes="(max-width: 44rem) calc(100vw - 2rem), 42rem"
          alt="The Reecho command palette shows Record Memo with ⇧⌘N and Record Meeting with ⌥⌘N." />
        <h2>Browse saved recordings</h2>
        <p>Open the menu next to <strong>Recordings</strong> to sort by Newest, Oldest, Longest or Title, or filter by All, Memos, Meetings or Has summary. Studio remembers your choices. Each row shows the saved summary when available, or the start of the transcript.</p>
        <p>Swipe right on a saved memo or meeting to pin or unpin it. Swipe left to reveal Delete; Reecho asks before removing a recording. You can also right-click for Pin, Rename, Share Transcript or Delete.</p>
        <Image src="/interface/studio-recording-actions-0.5.2.webp" width={780} height={560}
          className="article-image" sizes="(max-width: 44rem) calc(100vw - 2rem), 42rem"
          alt="A pinned meeting’s context menu shows Unpin, Rename, Share Transcript and Delete Recording." />
        <p>The <strong>Pinned</strong> section follows your search, filters and sort order. With a visible recording selected, use the Studio menu or <kbd>⌘K</kbd> to pin or unpin it. Pins sync with the library.</p>
        <h2 id="summarize-a-recording">Summarize a recording</h2>
        <p>When a summary model is ready, Studio can create a <strong>Summary</strong> after Stop &amp; Save. It describes what came up and any explicit decisions or next steps in a short, generated paragraph. For a saved memo or meeting, choose <strong>Generate Summary</strong> in the reader, including to replace a 0.5.0 excerpt-based summary. Use the transcript to check important details.</p>
        <p>Studio prefers Apple Intelligence on macOS 26 or later when ready. If it isn’t ready on an Apple silicon Mac, enable Apple Intelligence in System Settings if supported, or choose <strong>Download Summary Model</strong> (1.12 GB) under <strong>Models → Studio Summaries</strong> to install the Qwen model. Reecho never downloads it automatically, and both models run on your Mac.</p>
        <p>Turn off <strong>Automatic summaries</strong> in <strong>General</strong> to generate only on demand. Use the summary’s menu to regenerate, hide or delete it without changing the transcript.</p>
        <h2>Name a speaker in a meeting</h2>
        <p>Open Notes &amp; Speakers and choose Speaker estimates. Click a turn to listen. Choose Rename Speaker, pick the number and type a name. Clear the name to use the number again. If one person has several numbers in an older recording, choose Recheck Speakers before naming anyone. <a href="/blog/name-meeting-speakers/">See the speaker controls in Studio.</a></p>
        <p>To let Claude Desktop or ChatGPT Desktop read a meeting transcript and its speaker names, open Library Options → Assistant Access. Each client needs its own grant. For a memo that Studio marked as a meeting, also choose Include in Assistant Access on the recording. Follow the <a href={repository + "/blob/main/docs/product/studio-meetings.md#give-an-assistant-access"}>desktop setup instructions</a> to connect or update the client.</p>
        <h2 id="studio-captions">Record a screen and export captions</h2>
        <p>On macOS 15 or later, choose <strong>New Screen Recording</strong> in a local Studio library (beta). Pick a display or window in the macOS picker. Reecho records the selected screen and microphone, not system audio or camera video.</p>
        <p>Correct a speaker label on the passage that needs it. Select a saved recording with timed passages and choose <strong>File → Export Captions</strong> for SRT or WebVTT. For a saved screen recording, <strong>Export Video with Captions…</strong> saves a separate copy. If a transcript has no timings, choose <strong>Generate Playback Timings</strong> under the transcript first.</p>
        <h2 id="read-aloud">Listen to a transcript or summary</h2>
        <p>Choose <strong>Read Aloud</strong> in Studio for a transcript or summary. Pause, resume or stop without playing the original recording. Choose an installed voice and speed in General → Read Aloud. If VoiceOver is on, use VoiceOver’s own reading commands, such as <kbd>VO–A</kbd>, instead.</p>
        <h2>Choose where to keep memos</h2>
        <p>In Storage, choose On My Mac, iCloud Drive, or a folder in Finder. Switching folders opens a different library. Earlier memos stay where you recorded them. Open the same iCloud library on another Mac to see its memos.</p>
        <h2>Change the speech model</h2>
        <p>Open Models to compare Fast, Balanced and Accurate. You can inspect each choice before applying it. Fast and Balanced share a download. Accurate downloads a separate model and takes longer to transcribe.</p>
        <h2>Find a page or setting</h2>
        <p>Use the native macOS sidebar to switch pages. Press Command–K in the Reecho window to jump to a page or start a recording. In General, choose Find a Setting (Command–F) to find a specific control, such as Meeting overlay or Check Now.</p>
        <h2>Where your words go</h2>
        <p>Reecho processes ordinary dictation on your Mac and discards its audio. Set how long to keep text in History, or delete an individual entry there.</p>
      </main>
      <footer className="wrap footer"><a href="/">Reecho for Mac</a><a href="/privacy/">Privacy policy</a><a href={repository}>Source on GitHub ↗</a></footer>
    </>
  );
}

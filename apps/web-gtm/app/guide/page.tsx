// Crawlable instructions for the public Mac release.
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
          <li>Download the speech model in setup. Once it is ready, dictation works offline. Try the practice field or move straight to Notes.</li>
        </ol>
        <h2>Write a sentence with your voice</h2>
        <p>Click in a note. Hold <kbd>fn</kbd>, say “Meet me at the library at ten,” then release. The listening pill changes while Reecho transcribes. Your words appear at the cursor. On a keyboard without fn, hold Control and Option together.</p>
        <h2>Record hands-free</h2>
        <p>In Hold to Talk mode, enable double-press to lock in Keys. Press the dictation shortcut twice, speak, then press it again to finish. Escape cancels a recording.</p>
        <h2>Recover a sentence or fix a spelling</h2>
        <p>If you switched apps and the text missed its destination, click the intended field and press Control–Command–V to paste the last transcript. Open History from the menu bar to find an older sentence.</p>
        <p>For names that keep coming out wrong, open Dictionary, add the spelling you want, then add the form Reecho heard under Sounds Like. Try the sentence again in Notes.</p>
        <h2>Save a voice memo</h2>
        <p>Open Studio and choose Record Memo. When you choose Stop &amp; Save, Reecho keeps the audio even if you stop transcription. Select a memo to play it, move through the recording, or copy its transcript.</p>
        <p>Using the <a href="/blog/meetings-in-studio-beta/">meetings beta</a>? For a headphone call on macOS 15 or later, choose Record Meeting, turn on Include audio from a call app, then pick the app playing the call. For people in the room, leave it off. Play a recording to follow its transcript.</p>
        <h2>Name a speaker in a meeting</h2>
        <p>Open Notes &amp; Speakers and choose Speaker estimates. Click a turn to listen. Choose Rename Speaker, pick the number and type a name. Clear the name to use the number again. If one person has several numbers in an older recording, choose Recheck Speakers before naming anyone. <a href="/blog/name-meeting-speakers/">See the speaker controls in Studio.</a></p>
        <p>To let Claude Desktop or ChatGPT Desktop read a meeting transcript and its speaker names, open Library Options → Assistant Access. Each client needs its own grant. For a memo that Studio marked as a meeting, also choose Include in Assistant Access on the recording. Follow the <a href={repository + "/blob/main/docs/product/studio-meetings.md#give-an-assistant-access"}>desktop setup instructions</a> to connect or update the client.</p>
        <h2>Choose where to keep memos</h2>
        <p>In Storage, choose On My Mac, iCloud Drive, or a folder in Finder. Switching folders opens a different library. Earlier memos stay where you recorded them. Open the same iCloud library on another Mac to see its memos.</p>
        <h2>Change the speech model</h2>
        <p>Open Models to compare Fast, Balanced and Accurate. You can inspect each choice before applying it. Fast and Balanced share a download. Accurate downloads a separate model and takes longer to transcribe.</p>
        <h2>Where your words go</h2>
        <p>Reecho processes ordinary dictation on your Mac and discards its audio. Set how long to keep text in History, or delete an individual entry there.</p>
      </main>
      <footer className="wrap footer"><a href="/">Reecho for Mac</a><a href="/privacy/">Privacy policy</a><a href={repository}>Source on GitHub ↗</a></footer>
    </>
  );
}

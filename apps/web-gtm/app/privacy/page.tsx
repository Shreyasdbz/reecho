// Describes the data handled by the Mac app and the marketing site.
import { pageMetadata } from "../site";

export const metadata = pageMetadata("/privacy/", "Reecho privacy policy",
  "Learn how Reecho handles microphone audio, transcript history, model downloads, update checks, and website requests.");

export default function Privacy() {
  return (
    <>
      <header className="wrap policy-nav"><a className="text-link" href="/">← Back to Reecho</a></header>
      <main className="wrap policy">
        <h1>Privacy</h1>
        <h2>Dictation and local storage</h2>
        <p>Reecho transcribes on your Mac. Recorded audio is held in memory during dictation and discarded after transcription. By default, Reecho keeps your transcript history, dictionary, and settings on your Mac. You can change the history retention period and delete transcripts from the app.</p>
        <p>If pasting fails, Reecho may leave the dictation on the clipboard so you can paste it yourself.</p>
        <h2>Spoken snippets</h2>
        <p>Snippet names and insertion text stay on your Mac unless you turn on spoken snippet sync and choose a folder. If the folder is shared or managed by a provider, that provider may copy the snippet files off your Mac. Turning sync off keeps your local snippets and does not remove copies already shared. This setting does not sync dictation history, recordings, or Dictionary entries.</p>
        <h2>Studio libraries</h2>
        <p>When you stop and save a voice memo, Reecho keeps its audio in your Studio library. Reecho adds the transcript when recognition finishes. Pins are stored with the recording and sync when the library syncs. The default library is on your Mac. Choosing iCloud Drive lets Apple sync those files under your Apple Account. A custom folder may also be shared or managed by another provider. You can opt into syncing dictionary entries separately. Ordinary dictation history stays on the Mac.</p>
        <h2>Model download</h2>
        <p>Reecho downloads its speech model from Hugging Face and its file servers on first setup, when you select an additional speech model, or when a model file is missing or damaged. Those servers receive ordinary connection details such as your IP address. The model download carries no audio or transcript text.</p>
        <p>The optional Qwen model uses the same download hosts and is fetched only when you choose Download Summary Model. Studio paraphrases the transcript on your Mac, without sending it to a server. The generated summary can appear as a recording subtitle, but is stored separately from the transcript. It syncs if your chosen library syncs and isn’t shared with authorized assistants.</p>
        <h2>Software updates</h2>
        <p>Reecho connects to this site when you check for updates or choose scheduled checks. The requests carry ordinary connection details, such as your IP address and the updater’s HTTP user agent. Update requests contain no audio, transcripts, dictionary entries or system profile.</p>
        <h2>System permissions</h2>
        <p>Microphone access lets Reecho hear dictation. Accessibility access lets it handle the dictation key and insert text into the focused app. Opening Reecho at login is optional.</p>
        <p>When you start a Studio screen recording (beta), macOS asks what display or window to share. Studio saves that screen and your microphone in a local library, not the camera or system audio. Read Aloud uses a voice already installed on your Mac.</p>
        <h2>This website</h2>
        <p>The demo uses a fixed sentence. The site has no accounts, signup forms, microphone access, or analytics scripts. The hosting service processes ordinary web requests to deliver the page.</p>
        <h2>Studio meetings beta</h2>
        <p>For a headphone call, select the app playing it in the macOS sharing picker. Studio saves that app’s audio and your microphone. If you select a browser, sound from its other tabs can be included.</p>
        <p>Calendar access is optional. Choosing an event copies its title. Speaker detection runs on your Mac. The selected library keeps any notes, speaker numbers, names you enter and timestamps with the recording.</p>
        <p>In Studio, you can authorize a desktop assistant to read shared meeting transcripts and their speaker names. Its provider may receive that text. Memos automatically marked as meetings require a separate sharing choice on the recording. You can revoke a client’s access in Studio.</p>
      </main>
    </>
  );
}

// Introduces Reecho, with a download link when a package has been released.
import Image from "next/image";
import { DictationDemo } from "./demo";

function releaseDownload() {
  const configured = process.env.REECHO_DOWNLOAD_URL;
  if (!configured) return null;
  const url = new URL(configured);
  if (url.protocol !== "https:" || url.username || url.password) {
    throw new Error("REECHO_DOWNLOAD_URL must be a public HTTPS download URL.");
  }
  return url.href;
}

export default function Home() {
  const download = releaseDownload();

  return (
    <>
      <a className="skip" href="#main">Skip to content</a>
      <header className="masthead wrap">
        <a className="brand" href="/">
          <Image src="/reecho-icon.png" width={36} height={36} alt="" />
          Reecho
        </a>
        <nav aria-label="Main navigation">
          <a href="#how-it-works">How it works</a>
          <a href="/privacy/">Privacy</a>
        </nav>
      </header>
      <main className="wrap" id="main">
        <section className="hero" aria-labelledby="headline">
          <div className="hero-copy">
            <h1 id="headline">Dictation for Mac.</h1>
            <div>
              <p className="lead">Hold a key and speak. Release it to put words at your cursor. Reecho transcribes on your Mac.</p>
              {download && <a className="download" href={download}>Download for Mac <span aria-hidden="true">↓</span></a>}
            </div>
          </div>
          <DictationDemo />
        </section>
        <section className="details" id="how-it-works" aria-label="How Reecho works">
          <div>
            <h2>In the app you have open</h2>
            <p>Put the cursor in a note, a message, or a draft. Hold <kbd>fn</kbd> or <kbd>Control–Option</kbd> to dictate. If text can’t be inserted, it’s still available in Reecho’s history.</p>
          </div>
          <div>
            <h2>Your words stay on your Mac</h2>
            <p>After the first model download, Reecho transcribes offline. It discards the audio after transcription and keeps your history on your Mac.</p>
          </div>
        </section>
      </main>
      <footer className="wrap footer">
        <span>Requires macOS 14 or later</span>
        <a href="/privacy/">Privacy policy</a>
      </footer>
    </>
  );
}

// Introduces Reecho, with a download link when a package has been released.
import Image from "next/image";
import { DictationDemo } from "./demo";

const steps = [
  ["Dictation key", "Place the cursor where the text belongs. Hold fn or Control–Option to start."],
  ["Recording pill", "The recording pill shows when Reecho is listening. Pause when you need to."],
  ["Text at your cursor", "Reecho formats the transcript and types it where your cursor is. History keeps it available if insertion fails."],
];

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
        <a className="brand" href="/" aria-label="Reecho home"><Image src="/reecho-icon.png" width={36} height={36} alt="" />Reecho</a>
        <nav aria-label="Main navigation"><a href="#workflow">How it works</a><a href="#privacy">Privacy</a></nav>
        <a className="header-action" href={download ?? "#demo"}>{download ? "Download for Mac" : "Try the demo"} <span aria-hidden="true">↗</span></a>
      </header>
      <main id="main">
        <section className="hero" aria-labelledby="headline" data-enter>
          <div className="wrap hero-grid">
            <div className="hero-copy">
              <h1 id="headline">Dictation<br/><em>for your Mac.</em></h1>
              <p className="lead">Hold a key, speak, and let go. Reecho transcribes on-device and puts the words at your cursor.</p>
              <div className="hero-actions">
                <a className="button primary" href={download ?? "#demo"}>{download ? "Download for Mac" : "Try the demo"} <span aria-hidden="true">↘</span></a>
                {download && <a className="text-link" href="#demo">Try the demo</a>}
              </div>
            </div>
            <DictationDemo />
          </div>
        </section>
        <section className="workflow" id="workflow" aria-labelledby="workflow-title">
          <div className="wrap workflow-grid">
            <div>
              <h2 id="workflow-title">Dictation in<br/><em>three steps.</em></h2>
              <p className="lead">In a note, a message, or the draft you already have open.</p>
              <div className="key-example" data-visual aria-label="Default shortcut: Function or Control–Option"><kbd>fn</kbd><span>or</span><kbd>⌃</kbd><kbd>⌥</kbd></div>
            </div>
            <ol className="steps">
              {steps.map(([title, detail], index) => (
                <li key={title}><span aria-hidden="true">{String(index + 1).padStart(2, "0")}</span><div><h3>{title}</h3><p>{detail}</p></div></li>
              ))}
            </ol>
          </div>
        </section>
        <section className="privacy-band" id="privacy" aria-labelledby="privacy-title">
          <div className="wrap privacy-grid">
            <h2 id="privacy-title">Your words stay<br/>on <em>your Mac.</em></h2>
            <div className="privacy-copy">
              <p>Reecho downloads its speech model during setup. After that, it transcribes offline. Audio stays in memory during dictation and is discarded after transcription.</p>
              <p>Transcript history stays on your Mac. Set how long to keep it, or delete it from Reecho.</p>
              <a className="button policy-link" href="/privacy/">Read the privacy policy <span aria-hidden="true">↗</span></a>
            </div>
          </div>
        </section>
      </main>
      <footer className="wrap footer"><a className="brand" href="/"><Image src="/reecho-icon.png" width={28} height={28} alt="" />Reecho</a><a href="/privacy/">Privacy policy</a></footer>
    </>
  );
}

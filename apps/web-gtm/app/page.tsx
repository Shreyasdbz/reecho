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
          <a href="#demo">Try it</a>
          <a href="/privacy/">Privacy</a>
        </nav>
      </header>
      <main id="main">
        <section className="hero" aria-labelledby="headline">
          <div className="wrap hero-copy">
            <h1 id="headline">Talk instead<br />of typing.</h1>
            <p className="lead">Offline dictation for Mac. Hold a key, speak, and release to type at the cursor.</p>
            {download && <a className="download" href={download}>Download for Mac</a>}
          </div>
          <Waveform />
        </section>
        <div className="wrap">
          <DictationDemo />
          <section className="details" id="how-it-works" aria-label="How it works">
            <div className="workflow">
              <div>
                <h2>Use it where you write.</h2>
                <p>Click into a note, an email, or a message. Use the same shortcut in each app.</p>
              </div>
              <dl className="keys-preview" aria-label="Default Reecho shortcuts">
                <div><dt>Dictation key</dt><dd><kbd>fn</kbd><span>or</span><kbd>⌃</kbd><kbd>⌥</kbd></dd></div>
                <div><dt>Paste last transcript</dt><dd><kbd>⌃</kbd><kbd>⌘</kbd><kbd>V</kbd></dd></div>
                <div><dt>Cancel recording</dt><dd><kbd>esc</kbd></dd></div>
              </dl>
            </div>
            <div className="privacy-summary">
              <h2>On your Mac.</h2>
              <p>Download the speech model once. Reecho transcribes offline and discards the audio when it’s done. Your text stays in local History until you clear it or it expires.</p>
            </div>
          </section>
        </div>
      </main>
      <footer className="wrap footer">
        <span>Requires macOS 14 or later</span>
        <a href="/privacy/">Privacy policy</a>
      </footer>
    </>
  );
}

const waveform = [
  4, 5, 3, 7, 8, 5, 9, 12, 7, 9, 16, 32, 51, 29, 15, 44, 69, 100, 70, 44, 28, 40, 61, 31,
  28, 19, 16, 11, 8, 10, 16, 20, 35, 76, 63, 46, 27, 41, 39, 66, 94, 64, 53, 26, 35, 46,
  19, 15, 24, 20, 9, 7, 12, 28, 43, 36, 54, 28, 20, 29, 18, 12, 9, 7, 10, 5, 3, 4,
];

function Waveform() {
  return (
    <svg className="hero-wave" viewBox="0 0 816 216" preserveAspectRatio="none" aria-hidden="true">
      {waveform.map((height, index) => (
        <line key={index} x1={6 + index * 12} x2={6 + index * 12} y1={108 - height} y2={108 + height} />
      ))}
    </svg>
  );
}

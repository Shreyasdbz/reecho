// Introduces Reecho, with a download link when a package has been released.
import { WaveCanvas } from "./wave-canvas";
import { Examples } from "./examples";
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
      <a className="skip" href="#main">
        Skip to content
      </a>
      <header className="masthead wrap">
        <a className="brand" href="/">
          <Image src="/reecho-icon.png" width={36} height={36} alt="" />
          Reecho
        </a>
        <nav aria-label="Main navigation">
          <a href="#demo">Try it</a>
          <a href="/privacy/">Privacy</a>
          <a
            href="https://github.com/Shreyasdbz/reecho"
            aria-label="Reecho source on GitHub"
          >
            GitHub ↗
          </a>
        </nav>
      </header>
      <main id="main" className="score">
        <WaveCanvas />
        <section className="hero" aria-labelledby="headline">
          <div className="hero-copy">
            <h1 id="headline">
              Talk instead
              <br />
              of typing.
            </h1>
            <div className="hero-intro">
              <p className="lead">
                Offline dictation for Mac. Hold a key, speak, and release to
                type at the cursor.
              </p>
              {download && (
                <a className="download" href={download}>
                  Download for Mac
                </a>
              )}
            </div>
          </div>
          <div className="wave-seat" aria-hidden="true" />
        </section>
        <div className="wrap">
          <div className="demo-scene">
            <div className="wave-seat" aria-hidden="true" />
            <DictationDemo />
          </div>
          <Examples />
          <section
            className="details"
            id="how-it-works"
            aria-label="How it works"
          >
            <div className="workflow">
              <div className="shortcut-copy">
                <div>
                  <h2>Use it where you write.</h2>
                  <p>
                    Click into a note, an email, or a message. Use the same
                    shortcut in each app.
                  </p>
                </div>
                <dl
                  className="keys-preview"
                  aria-label="Default Reecho shortcuts"
                >
                  <div>
                    <dt>Dictation key</dt>
                    <dd>
                      <kbd>fn</kbd>
                      <span>or</span>
                      <kbd>⌃</kbd>
                      <kbd>⌥</kbd>
                    </dd>
                  </div>
                  <div>
                    <dt>Paste last transcript</dt>
                    <dd>
                      <kbd>⌃</kbd>
                      <kbd>⌘</kbd>
                      <kbd>V</kbd>
                    </dd>
                  </div>
                  <div>
                    <dt>Cancel recording</dt>
                    <dd>
                      <kbd>esc</kbd>
                    </dd>
                  </div>
                </dl>
              </div>
              <div className="wave-seat" aria-hidden="true" />
            </div>
            <div className="privacy-summary">
              <div className="wave-seat" aria-hidden="true" />
              <div>
                <h2>On your Mac.</h2>
                <p>
                  Download the speech model once. Reecho transcribes offline and
                  discards the audio when it’s done. Your text stays in local
                  History until you clear it or it expires.
                </p>
              </div>
            </div>
          </section>
        </div>
      </main>
      <footer className="wrap footer">
        <span>Requires macOS 14 or later</span>
        <a href="https://github.com/Shreyasdbz/reecho">Source on GitHub ↗</a>
        <a href="/privacy/">Privacy policy</a>
      </footer>
    </>
  );
}

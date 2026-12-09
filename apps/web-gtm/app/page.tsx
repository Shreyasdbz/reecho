// Introduces Reecho, with a download link when a package has been released.
import { WaveCanvas } from "./wave-canvas";
import { CodeScene, ReviewScene, PromptScene, DocumentScene } from "./examples";
import Image from "next/image";
import { DictationDemo } from "./demo";

import { description, origin, pageMetadata, product, repository, shareImage } from "./site";

export const metadata = pageMetadata("/", product, description);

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

  const structuredData = {
    "@context": "https://schema.org",
    "@graph": [
      { "@type": "WebSite", name: "Reecho", url: origin + "/" },
      { "@type": "SoftwareApplication", name: "Reecho", url: origin + "/", description,
        operatingSystem: "macOS 14 or later", applicationCategory: "ProductivityApplication",
        featureList: ["Offline dictation", "Voice memos with transcripts", "Optional iCloud Drive memo storage", "Selectable on-device speech models"],
        image: origin + shareImage, sameAs: repository, ...(download && { downloadUrl: download }),
        offers: { "@type": "Offer", price: "0", priceCurrency: "USD" } },
    ],
  };
  return (
    <>
      <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: JSON.stringify(structuredData).replace(/</g, "\\u003c") }} />
      <a className="skip" href="#main">
        Skip to content
      </a>
      <header className="masthead wrap">
        <a className="brand" href="/">
          <Image src="/reecho-icon.png" width={36} height={36} alt="" />
          <span>
            Reecho
            <span className="brand-subtitle" aria-hidden="true">Voice</span>
          </span>
        </a>
        <nav aria-label="Main navigation">
          <a href="#demo">Try it</a>
          <a href="#studio">Studio</a>
          <a href="/blog/">Blog</a>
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
                Hold a key to dictate into your Mac apps. Or open Studio to save
                a voice memo or meeting. Both work offline after setup.
              </p>
              {download && (
                <a className="download" href={download}>
                  Download for Mac
                </a>
              )}
            </div>
          </div>
          <div className="hero-print" aria-hidden="true" />
        </section>
        <div className="wrap">
          <div className="demo-scene">
            <DictationDemo />
          </div>
          <section className="studio-feature" id="studio" aria-labelledby="studio-heading">
            <div className="scene-copy studio-intro">
              <p className="app-name">Studio</p>
              <h2 id="studio-heading">Record a memo or meeting.</h2>
              <p>Choose Memo or Meeting and read along while you talk.
                The recording bar stays available as you browse.
                When you save, Studio keeps the audio and makes a final transcript on your Mac.</p>
              <p>Skim a short, generated recap in its own words. Saved summaries appear under recording titles,
                and the Recordings menu remembers how you sort and filter the list.</p>
              <p>Keep a memo or meeting at the top by pinning it. Swipe right to pin or unpin, or swipe left
                to reveal Delete. Pins follow the library when it syncs.</p>
              <p>Export timed captions or listen to a transcript with a Mac voice. On macOS 15 or later,
                record a display or window with your microphone (beta) and export a separate video with captions.</p>
              <p>Start a memo with ⇧⌘N or set up a meeting with ⌥⌘N in the Reecho window,
                unless another Reecho shortcut already uses those keys.</p>
              <p>Summaries run on your Mac with Apple Intelligence when ready or an optional Qwen model
                on Apple silicon. Reecho never downloads it automatically.</p>
              <div className="studio-links">
                <a href="/blog/reusable-dictation-and-studio-captions/">What’s new in Reecho →</a>
                <a href="/blog/pin-studio-recordings/">Pin a recording →</a>
                <a href="/blog/studio-summaries-and-shortcuts/">Skim your recordings →</a>
                <a href="/blog/read-along-in-studio/">Inside Studio →</a>
                <a href="/guide/#summarize-a-recording">Summarize a recording →</a>
                <a href="/blog/separate-mic-and-headphones/">Record a headphone call →</a>
                <a href="/blog/name-meeting-speakers/">Name a speaker →</a>
              </div>
            </div>
            <a className="screen-capture studio-capture" href="/interface/studio-library-0.5.2.webp"
              aria-label="View the Studio screenshot at full size">
              <Image src="/interface/studio-library-0.5.2.webp" width={780} height={560}
                sizes="(max-width: 44rem) calc(100vw - 2rem), (max-width: 72rem) 57vw, 40rem"
                alt="Reecho’s native macOS sidebar and Studio with a pinned meeting, summary subtitles, and a generated recap above the transcript." />
            </a>
            <div className="studio-settings">
              <div>
                <h3>Where memos live</h3>
                <p>Memos start on your Mac. In Storage, choose iCloud Drive or a folder
                  of your own. Earlier recordings stay in their original library.</p>
              </div>
              <div>
                <h3>Speech models</h3>
                <p>Balanced is the default. Fast uses the same download for quick replies.
                  For technical names and dates, try Accurate. It downloads Whisper and takes longer to transcribe.</p>
              </div>
            </div>
          </section>
          <CodeScene />
          <ReviewScene />
          <PromptScene />
          <DocumentScene />
        </div>
      </main>
      <footer className="wrap footer">
        <span>Free · macOS 14 or later</span>
        <a href="/guide/">Mac dictation guide</a>
        <a href="https://github.com/Shreyasdbz/reecho">Source on GitHub ↗</a>
        <a href="/privacy/">Privacy policy</a>
      </footer>
    </>
  );
}

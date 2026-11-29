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
          <div className="hero-print" aria-hidden="true" />
        </section>
        <div className="wrap">
          <div className="demo-scene">
            <DictationDemo />
          </div>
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

// Pairs a spoken passage with the place the user is writing.
"use client";

import { useState } from "react";
import Image from "next/image";

const examples = [
  {
    title: "Code comments",
    app: "Visual Studio Code",
    file: "swift-comment.webp",
    alt: "Swift source with the comment: Start recording when the key goes down. Insert the transcript when it comes back up.",
    color: "code",
  },
  {
    title: "Pull requests",
    app: "GitHub · illustrative mockup",
    file: null,
    alt: "",
    color: "github",
  },
  {
    title: "AI prompts",
    app: "Claude or ChatGPT · illustrative mockup",
    file: null,
    alt: "",
    color: "chat",
  },
  {
    title: "Documents",
    app: "TextEdit",
    file: "listening-notes.webp",
    alt: "Listening notes in TextEdit. The final line reads: Keep the pause at the beginning. It makes the whole take work.",
    color: "document",
  },
] as const;

export function Examples() {
  const [index, setIndex] = useState(0);
  const example = examples[index];
  return (
    <section className="examples" aria-labelledby="examples-title">
      <div className="examples-menu">
        <h2 id="examples-title">Where the words land.</h2>
        <div
          role="group"
          aria-label="Choose a dictation example"
          className="example-options"
        >
          {examples.map((item, i) => (
            <button
              key={item.title}
              type="button"
              aria-controls="example-frame"
              aria-pressed={index === i}
              onClick={() => setIndex(i)}
            >
              {item.title}
              <span aria-hidden="true">→</span>
            </button>
          ))}
        </div>
        <div className="wave-seat" aria-hidden="true" />
      </div>
      <figure
        id="example-frame"
        className="example-frame"
        data-example={example.color}
      >
        <div className="example-image">
          {example.file ? (
            <Image
              src={"/examples/" + example.file}
              alt={example.alt}
              width={1000}
              height={556}
            />
          ) : example.color === "github" ? (
            <div className="review-example">
              <span>Pull request description</span>
              <h3>Restore focus after closing settings</h3>
              <p>
                Pressing Escape now puts the cursor back in the editor. You can
                keep typing without reaching for the mouse.
              </p>
              <div>☑ &nbsp; Tested with the keyboard</div>
            </div>
          ) : (
            <div
              className="prompt-example"
              aria-label="Illustrative AI prompt composer"
            >
              <div className="chat-quote">“Can you send me the notes?”</div>
              <div className="prompt-draft">
                <span>Draft prompt</span>
                <p>
                  Pull the decisions out of this thread and put them in a
                  checklist. Keep the open questions at the end.
                </p>
                <i aria-hidden="true">↑</i>
              </div>
            </div>
          )}
          <div className="insertion-mark" aria-hidden="true">
            <span className="wave">
              <i />
              <i />
              <i />
              <i />
              <i />
            </span>
            Reecho · Text inserted
          </div>
        </div>
        <figcaption aria-live="polite">{example.app}</figcaption>
      </figure>
    </section>
  );
}

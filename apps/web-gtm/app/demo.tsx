// Demonstrates Reecho’s press-and-release gesture with a scripted sentence.
"use client";

import { useRef, useState } from "react";

const sample = "Can we move tomorrow’s call to ten?";

export function DictationDemo() {
  const [listening, setListening] = useState(false);
  const [inserted, setInserted] = useState(false);
  const spaceHeld = useRef(false);

  function start() {
    setInserted(false);
    setListening(true);
  }

  function insert() {
    setListening(false);
    setInserted(true);
  }

  function cancel() {
    spaceHeld.current = false;
    setListening(false);
  }

  return (
    <section className="specimen" aria-labelledby="demo" aria-describedby="demo-note">
      <header className="specimen-header">
        <h2 id="demo">Try Reecho</h2>
        <p id="demo-note">A sample dictation</p>
      </header>
      <div className="draft">
        <p className="sr-only" role="status">
          {listening ? "Listening." : inserted ? "Inserted: " + sample : ""}
        </p>
        <p className="transcript" aria-hidden="true">
          Hey, Maya!{" "}
          {inserted && <span className="inserted">{sample}</span>}
          {listening ? (
            <span className="voice-mark"><i /><i /><i /><i /><i /></span>
          ) : (
            <span className="caret" />
          )}
        </p>
      </div>
      <div className="specimen-controls">
        <div className="recording" data-listening={listening} aria-hidden="true">
          <span className="wave"><i /><i /><i /><i /><i /></span>
          {listening ? "Listening" : inserted ? "Text inserted" : "Ready"}
        </div>
        <button
          className="shortcut"
          data-listening={listening}
          type="button"
          aria-describedby="demo-note"
          aria-keyshortcuts="Space"
          onPointerDown={(event) => {
            if (event.isPrimary && event.button === 0) {
              event.currentTarget.setPointerCapture(event.pointerId);
              start();
            }
          }}
          onPointerCancel={cancel}
          onClick={() => {
            if (listening) {
              insert();
            } else {
              start();
            }
          }}
          onBlur={cancel}
          onKeyDown={(event) => {
            if (event.key === " ") {
              event.preventDefault();
              if (!spaceHeld.current) {
                spaceHeld.current = true;
                start();
              }
            }
          }}
          onKeyUp={(event) => {
            if (event.key === " " && spaceHeld.current) {
              event.preventDefault();
              spaceHeld.current = false;
              insert();
            }
          }}
        >
          <span className="keycap" aria-hidden="true">fn</span>
          <span>{listening ? "Release to insert" : inserted ? "Hold to replay" : "Hold to dictate"}</span>
        </button>
      </div>
    </section>
  );
}

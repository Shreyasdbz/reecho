// Demonstrates Reecho’s press-and-release gesture with a scripted sentence.
"use client";

import { useEffect, useRef, useState } from "react";

import { shortcutListeningMs } from "./demo-phrases";

const sample = "Can we move tomorrow’s call to ten?";

export function DictationDemo() {
  const controls = useRef<HTMLDivElement>(null);
  const spaceHeld = useRef(false);
  const [phase, setPhase] = useState<"ready" | "preview" | "listening" | "inserted" | "cancelled">("ready");
  const listening = phase === "preview" || phase === "listening";
  const inserted = phase === "inserted";

  const previewAvailable = phase === "ready" || phase === "preview";
  useEffect(() => {
    if (!previewAvailable || !controls.current ||
        !("IntersectionObserver" in window)) return;

    const motion = matchMedia("(prefers-reduced-motion: reduce)");
    const observer = new IntersectionObserver(([entry]) => {
      if (entry.intersectionRatio >= 0.95 && !motion.matches) {
        setPhase(current => current === "ready" ? "preview" : current);
      } else {
        setPhase(current => current === "preview" ? "ready" : current);
      }
    }, { threshold: 0.95 });
    const target = controls.current;
    function observe() {
      observer.disconnect();
      if (motion.matches) {
        setPhase(current => current === "preview" ? "ready" : current);
      } else {
        observer.observe(target);
      }
    }
    observe();
    motion.addEventListener("change", observe);
    return () => {
      observer.disconnect();
      motion.removeEventListener("change", observe);
    };
  }, [previewAvailable]);

  useEffect(() => {
    if (phase !== "preview") return;
    const release = window.setTimeout(() => {
      setPhase(current => current === "preview" ? "inserted" : current);
    }, shortcutListeningMs);
    return () => window.clearTimeout(release);
  }, [phase]);

  function start() { setPhase("listening"); }
  function insert() { setPhase("inserted"); }
  function cancel() {
    spaceHeld.current = false;
    setPhase(current => current === "listening" ? "cancelled" : current);
  }

  return (
    <section className="specimen" aria-labelledby="demo" aria-describedby="demo-note">
      <header className="specimen-header">
        <h2 id="demo">Try it here</h2>
        <p id="demo-note">Sample text</p>
      </header>
      <div className="draft">
        <p className="sr-only" role="status">
          {listening ? "Listening." : inserted ? "Inserted: " + sample : ""}
        </p>
        <p className="transcript" aria-hidden="true">
          Hey!{" "}
          {inserted && <span className="inserted">{sample}</span>}
          {listening ? (
            <span className="voice-mark"><i /><i /><i /><i /><i /></span>
          ) : (
            <span className="caret" />
          )}
        </p>
      </div>
      <div className="specimen-controls" ref={controls}>
        <div className="recording" data-listening={listening} aria-hidden="true">
          <span className="wave"><i /><i /><i /><i /><i /></span>
          {listening ? "Listening" : inserted ? "Text inserted" : "Ready"}
        </div>
        <button
          className="shortcut"
          data-wave-phrase="shortcut"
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
            if (phase === "listening") {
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

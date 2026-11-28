// Plays a local, scripted illustration of the dictation workflow.
"use client";

import { useEffect, useRef, useState } from "react";

type Phase = "ready" | "listening" | "typing" | "done";

const sample = "I’ll bring the first draft to our call tomorrow.";
const wave = [5, 10, 17, 12, 21, 14, 8, 5];

export function DictationDemo() {
  const [phase, setPhase] = useState<Phase>("ready");
  const timers = useRef<number[]>([]);

  useEffect(() => {
    return () => timers.current.forEach(window.clearTimeout);
  }, []);

  function play() {
    timers.current.forEach(window.clearTimeout);
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
      setPhase("done");
      return;
    }
    setPhase("listening");
    timers.current = [
      window.setTimeout(() => setPhase("typing"), 850),
      window.setTimeout(() => setPhase("done"), 1300),
    ];
  }

  const running = phase === "listening" || phase === "typing";
  const status = {
    ready: "Ready to dictate",
    listening: "Listening",
    typing: "Transcribing",
    done: "Inserted at the cursor",
  }[phase];

  return (
    <div className="demo-board" id="demo" data-visual aria-label="Interactive dictation example">
      <div className="demo-heading"><span>Dictation demo</span></div>
      <div className="note-window">
        <div className="note-toolbar"><span className="window-dots" aria-hidden="true"><i/><i/><i/></span><span>Draft note</span></div>
        <div className="note-body">
          <p className="note-title">Tomorrow’s call</p>
          <p>Send a quick follow-up before the meeting.</p>
          <p className="note-line">
            {phase === "done" ? sample : ""}<span className="cursor" aria-hidden="true"/>
          </p>
        </div>
      </div>
      <div className="demo-controls">
        <div className="demo-pill" data-phase={phase}>
          <span className="wave" aria-hidden="true">{wave.map((height, index) => <i key={index} style={{ height }} />)}</span>
          <span role="status">{status}</span>
        </div>
        <button className="button demo-button" type="button" onClick={play} disabled={running}>
          <span aria-hidden="true">▶</span>{phase === "done" ? "Replay dictation" : "Play dictation"}
        </button>
      </div>
    </div>
  );
}

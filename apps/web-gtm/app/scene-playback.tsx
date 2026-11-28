// Plays the example when its native pill is visible, including at the very end of the page.
"use client";

import { useEffect, useRef, useState, type ReactNode } from "react";

type Phase = "listening" | "processing" | "inserted";
const nextPhase: Record<Phase, Phase> = {
  inserted: "listening", listening: "processing", processing: "inserted",
};
const stepLabel: Record<Phase, string> = {
  inserted: "Show recording", listening: "Show transcription", processing: "Show inserted text",
};

export function ScenePlayback({ children, name, wavePosition }: { children: ReactNode; name: string; wavePosition: number }) {
  const stage = useRef<HTMLDivElement>(null);
  const timers = useRef<number[]>([]);
  const [phase, setPhase] = useState<Phase | "ready">("inserted");
  const [reduced, setReduced] = useState<boolean | null>(null);

  function stop() {
    timers.current.forEach(timer => window.clearTimeout(timer));
    timers.current = [];
  }

  function play() {
    stop();
    setPhase("listening");
    timers.current = [
      window.setTimeout(() => setPhase("processing"), 1400),
      window.setTimeout(() => setPhase("inserted"), 2050),
    ];
  }

  useEffect(() => {
    const motion = matchMedia("(prefers-reduced-motion: reduce)");
    const pill = stage.current?.querySelector(".native-pill");
    let observer: IntersectionObserver | undefined;
    function configure() {
      stop();
      observer?.disconnect();
      setReduced(motion.matches);
      setPhase("inserted");
      if (motion.matches || !pill || !("IntersectionObserver" in window)) return;
      observer = new IntersectionObserver(([entry]) => {
        if (entry.intersectionRatio >= 0.9) play();
        else {
          stop();
          setPhase("ready");
        }
      }, { threshold: 0.9 });
      observer.observe(pill);
    }
    configure();
    motion.addEventListener("change", configure);
    return () => {
      stop();
      observer?.disconnect();
      motion.removeEventListener("change", configure);
    };
  }, []);

  const displayPhase = phase === "ready" ? "listening" : phase;
  const label = reduced ? stepLabel[displayPhase] : "Replay dictation";
  return (
    <div ref={stage} className="scene-stage" data-phase={displayPhase}
      data-wave-position={wavePosition} data-listening={phase === "listening"}>
      {children}
      {reduced !== null && (
        <button className="scene-replay" type="button" aria-label={label + " · " + name}
          onClick={() => reduced ? setPhase(nextPhase[displayPhase]) : play()}>
          <span aria-hidden="true">{reduced ? "→" : "↻"}</span> {label}
        </button>
      )}
    </div>
  );
}

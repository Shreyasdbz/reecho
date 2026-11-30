// Plays the example when its native pill is visible, including at the very end of the page.
"use client";

import { useEffect, useRef, useState, type ReactNode } from "react";

import { demoPhrases, interpolateLevel, type DemoPhrase } from "./demo-phrases";

type Phase = "listening" | "processing" | "inserted";
const nextPhase: Record<Phase, Phase> = {
  inserted: "listening", listening: "processing", processing: "inserted",
};
const stepLabel: Record<Phase, string> = {
  inserted: "Show recording", listening: "Show transcription", processing: "Show inserted text",
};

export function ScenePlayback({ children, name, phrase }: { children: ReactNode; name: string; phrase: DemoPhrase }) {
  const stage = useRef<HTMLDivElement>(null);
  const replay = useRef<() => void>(() => {});
  const [startedAt, setStartedAt] = useState(0);
  const [phase, setPhase] = useState<Phase>("inserted");
  const [reduced, setReduced] = useState<boolean | null>(null);
  const [visible, setVisible] = useState(false);

  useEffect(() => {
    const motion = matchMedia("(prefers-reduced-motion: reduce)");
    const pill = stage.current?.querySelector<HTMLElement>(".native-pill");
    const { listeningMs, levels } = demoPhrases[phrase];
    const duration = listeningMs + 550;
    let inView = false;
    let manual = false;
    let visibleRatio = 0;
    let elapsed = duration;
    let started = 0;
    let frame = 0;
    let currentPhase: Phase = "inserted";
    let observer: IntersectionObserver | undefined;

    function show(next: Phase) {
      if (currentPhase === next) return;
      currentPhase = next;
      setPhase(next);
    }

    function tick(now: number) {
      frame = 0;
      elapsed = now - started;
      const next = elapsed < listeningMs ? "listening" : elapsed < duration ? "processing" : "inserted";
      if (next === "listening" || currentPhase === "listening") {
        pill?.style.setProperty("--voice", String(interpolateLevel(levels, elapsed / listeningMs)));
      }
      show(next);
      if (elapsed < duration) frame = requestAnimationFrame(tick);
    }

    function resume() {
      cancelAnimationFrame(frame);
      started = performance.now() - elapsed;
      setStartedAt(started);
      tick(performance.now());
    }

    function play() {
      elapsed = 0;
      resume();
    }

    replay.current = () => {
      manual = true;
      if (visibleRatio >= 0.01) {
        inView = true;
        setVisible(true);
      }
      play();
    };

    function configure() {
      cancelAnimationFrame(frame);
      observer?.disconnect();
      inView = false;
      manual = false;
      visibleRatio = 0;
      setVisible(false);
      setReduced(motion.matches);
      elapsed = duration;
      pill?.style.removeProperty("--voice");
      currentPhase = "inserted";
      setPhase(currentPhase);
      if (motion.matches || !pill) return;
      if (!("IntersectionObserver" in window)) {
        inView = true;
        setVisible(true);
        return;
      }
      observer = new IntersectionObserver(([entry]) => {
        visibleRatio = entry.intersectionRatio;
        const next = visibleRatio >= (manual ? 0.01 : 0.6);
        if (next === inView) return;
        inView = next;
        setVisible(next);
        if (next) {
          if (elapsed >= duration) play();
          else if (!frame) resume();
        } else {
          if (elapsed >= duration) manual = false;
          cancelAnimationFrame(frame);
          frame = 0;
        }
      }, { threshold: [0.01, 0.6] });
      observer.observe(pill);
    }
    configure();
    motion.addEventListener("change", configure);
    return () => {
      cancelAnimationFrame(frame);
      observer?.disconnect();
      motion.removeEventListener("change", configure);
    };
  }, [phrase]);

  const label = reduced ? stepLabel[phase] : "Replay dictation";
  return (
    <div ref={stage} className="scene-stage" data-phase={phase}
      data-wave-phrase={phrase} data-wave-start={startedAt} data-in-view={visible} data-listening={phase === "listening"}>
      {children}
      {reduced !== null && (
        <button className="scene-replay" type="button" aria-label={label + " · " + name}
          onClick={() => reduced ? setPhase(nextPhase[phase]) : replay.current()}>
          <span aria-hidden="true">{reduced ? "→" : "↻"}</span> {label}
        </button>
      )}
    </div>
  );
}

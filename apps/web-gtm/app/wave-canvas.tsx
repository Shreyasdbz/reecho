// Loads the spatial artwork only when the visitor allows animation.
"use client";
import { useEffect, useRef } from "react";

export function WaveCanvas() {
  const ref = useRef<HTMLCanvasElement>(null);
  useEffect(() => {
    const motion = matchMedia("(prefers-reduced-motion: reduce)");
    let generation = 0;
    let dispose: (() => void) | undefined;
    const canvas = ref.current;
    if (!canvas) return;
    const surface = canvas;
    async function sync() {
      const current = ++generation;
      dispose?.();
      dispose = undefined;
      if (motion.matches) return;
      try {
        const { mountSculpture } = await import("./sound-sculpture");
        if (generation === current) dispose = mountSculpture(surface);
      } catch {
        /* Keep the static print if graphics initialization fails. */
      }
    }
    function lost() {
      generation++;
      dispose?.();
      dispose = undefined;
      delete surface.dataset.ready;
    }
    void sync();
    canvas.addEventListener("contextlost", lost);
    canvas.addEventListener("contextrestored", sync);
    motion.addEventListener("change", sync);
    return () => {
      generation++;
      dispose?.();
      canvas.removeEventListener("contextlost", lost);
      canvas.removeEventListener("contextrestored", sync);
      motion.removeEventListener("change", sync);
    };
  }, []);
  return (
    <div className="wave-track" aria-hidden="true">
      <canvas ref={ref} className="sculpture" />
    </div>
  );
}

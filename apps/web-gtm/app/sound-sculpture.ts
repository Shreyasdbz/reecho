// Draws a single speech envelope behind the homepage story.
import peaks from "./voice-envelope.json";

const clamp = (v: number, min: number, max: number) => Math.min(max, Math.max(min, v));
const lerp = (a: number, b: number, t: number) => a + (b - a) * t;
const tau = Math.PI * 2;

// Two seconds of speech followed by a breath. Hover and listening use the same recorded dynamics.
function speechLevel(elapsedMs: number) {
  const index = Math.floor((Math.max(0, elapsedMs) % 2700) * peaks.length / 2000);
  return index < peaks.length ? Math.max(...peaks[index]) / 100 : 0;
}

// Favor the authored position, moving the cue into exposed ink when copy or an app covers it.
function exposedPeak(preferred: number, bounds: DOMRect, covers: DOMRect[]) {
  let best = preferred;
  let bestScore = -Infinity;
  for (let i = 0; i < peaks.length; i++) {
    const u = i / (peaks.length - 1);
    const x = bounds.left + u * bounds.width;
    const y = bounds.top + bounds.height * (0.5 + 0.39 * (0.30 * Math.sin(tau * u) + 0.22 * (u - 0.5)));
    let clearance = Math.min(x, bounds.right - x, 48);
    for (const rect of covers) {
      if (y >= rect.top && y <= rect.bottom) {
        clearance = Math.min(clearance, Math.max(rect.left - x, x - rect.right));
      }
    }
    const score = clearance * 3 - Math.abs(i - preferred) * 0.12 + Math.max(...peaks[i]) * 0.08;
    if (score > bestScore) {
      bestScore = score;
      best = i;
    }
  }
  return best;
}

export function mountSculpture(canvas: HTMLCanvasElement) {
  const context = canvas.getContext("2d");
  if (!context) return;
  const ctx = context;
  const story = canvas.closest("main");
  if (!story) return;
  const cues = Array.from(story.querySelectorAll<HTMLElement>("[data-wave-position]")).map(element => ({
    element, preferred: Number(element.dataset.wavePosition) * (peaks.length - 1),
    covers: element.closest("section.app-scene, .demo-scene")?.querySelectorAll(".desktop, .specimen, .scene-copy"),
    peak: null as number | null, started: null as number | null,
  }));
  const theme = matchMedia("(prefers-color-scheme: dark)");
  let scrollRange = 1;
  let visible = false;
  let frame = 0;
  let previousFrame = 0;
  let pointer: { x: number; y: number } | null = null;
  let hoveredPeak = -1;
  let hoverStarted = 0;
  const tipLevels = new Float32Array(peaks.length);

  function clearPointer() {
    pointer = null;
    if (hoveredPeak !== -1) schedule();
  }

  function movePointer(event: PointerEvent) {
    if (event.pointerType === "touch" || event.buttons) {
      clearPointer();
      return;
    }
    const bounds = canvas.getBoundingClientRect();
    const y = event.clientY - bounds.top;
    const target = event.target;
    if (y < 0 || y > bounds.height || !(target instanceof Element) ||
        target.closest("a, button, summary, .scene-copy, .specimen, .desktop")) {
      clearPointer();
      return;
    }
    pointer = { x: event.clientX - bounds.left, y };
    schedule();
  }

  function schedule() {
    if (visible && !frame) frame = requestAnimationFrame(draw);
  }

  function draw(now: number) {
    frame = 0;
    const width = canvas.clientWidth, height = canvas.clientHeight;
    if (!width || !height) return;
    const ratio = Math.min(devicePixelRatio, 1.75);
    if (canvas.width !== Math.round(width * ratio) || canvas.height !== Math.round(height * ratio)) {
      canvas.width = Math.round(width * ratio);
      canvas.height = Math.round(height * ratio);
    }
    ctx.setTransform(ratio, 0, 0, ratio, 0, 0);
    ctx.clearRect(0, 0, width, height);

    // Position comes only from reading progress. Reversing a scroll retraces the same contour.
    const progress = clamp(scrollY / scrollRange, 0, 1);
    const depth = Math.min(108, window.innerHeight * 0.125);
    const offsetY = depth * (progress + 0.13 * Math.sin(progress * tau * 2));
    // Move the surface vertically so tall peaks retain their full drawing area.
    canvas.style.transform = `translateY(${offsetY}px)`;
    const center = height / 2;
    const amplitude = height * 0.39;
    // Let the app screens take the foreground as the headline leaves the viewport.
    const intro = clamp(scrollY / Math.max(1, window.innerHeight), 0, 1);
    const restingAlpha = 1 - 0.55 * intro * intro * (3 - 2 * intro);
    const elapsed = clamp(now - previousFrame, 0, 40) / 1000;
    previousFrame = now;
    const step = width / peaks.length;
    const dark = theme.matches;
    let nextPeak = -1;
    let nearest = Math.max(5, step);
    let settling = false;
    const hoverRadius = clamp(42 / step, 3, 12);
    const voiceRadius = clamp(64 / step, 8, 30);
    const accents = [];
    for (const cue of cues) {
      if (cue.started === null) continue;
      if (cue.peak === null) {
        const covers = Array.from(cue.covers ?? [], element => element.getBoundingClientRect());
        cue.peak = exposedPeak(cue.preferred, canvas.getBoundingClientRect(), covers);
      }
      accents.push({ peak: cue.peak, radius: voiceRadius, gain: 1.8, syllable: speechLevel(now - cue.started) });
    }
    if (hoveredPeak >= 0) accents.push({ peak: hoveredPeak, radius: hoverRadius, gain: 1, syllable: speechLevel(now - hoverStarted) });
    const attack = 1 - Math.exp(-elapsed / 0.055);
    const release = 1 - Math.exp(-elapsed / 0.11);

    for (let i = 0; i < peaks.length; i++) {
      const u = i / (peaks.length - 1);
      const x = u * width;
      const roll = tau * u;
      const y = center + amplitude * (0.30 * Math.sin(roll) + 0.22 * (u - 0.5));
      const swell = 0.95 + 0.12 * Math.cos(roll);
      const contour = 1 + 0.045 * Math.sin(roll * 1.5 + progress * tau * 2.5);
      let high = Math.max(0.9, amplitude * swell * contour * peaks[i][1] / 100);
      let low = Math.max(0.9, amplitude * swell * contour * peaks[i][0] / 100);
      const lean = 0.13 + 0.21 * Math.cos(roll);
      if (pointer && pointer.y >= y - high - 5 && pointer.y <= y + low + 5) {
        const distance = Math.abs(pointer.x - (x + (y - pointer.y) * lean + step * 0.35));
        if (distance < nearest) {
          nearest = distance;
          nextPeak = i;
        }
      }

      let target = 0;
      for (const accent of accents) {
        const proximity = Math.max(0, 1 - Math.abs(i - accent.peak) / accent.radius);
        target = Math.max(target, accent.gain * accent.syllable * proximity * proximity * (3 - 2 * proximity));
      }
      const prior = tipLevels[i];
      const level = lerp(prior, target, target > prior ? attack : release);
      tipLevels[i] = level < 0.002 ? 0 : level;
      if (tipLevels[i] > 0) {
        high += level * Math.min(4, high * 0.07);
        low += level * Math.min(4, low * 0.07);
        settling = true;
      }
      // A small local ink accent keeps speech legible even on short peaks.
      ctx.globalAlpha = Math.min(1, restingAlpha + tipLevels[i] * 0.13);
      const shine = (1 + Math.sin(roll * 1.3)) / 2;
      const hue = 313 + 35 * shine;
      ctx.fillStyle = 'hsl(' + hue + ' 66% ' + ((dark ? 57 : 32) + 16 * shine) + '%)';
      ctx.beginPath();
      ctx.moveTo(x + high * lean, y - high);
      ctx.lineTo(x + step * 0.66 + high * lean, y - high * 0.97);
      ctx.lineTo(x + step * 0.75 - low * lean, y + low);
      ctx.lineTo(x - low * lean, y + low * 0.98);
      ctx.fill();
      // The fine returning edge picks up light where a syllable folds towards the viewer.
      ctx.fillStyle = 'hsl(' + (hue + 8) + ' 84% ' + ((dark ? 71 : 55) + 8 * shine) + '%)';
      ctx.beginPath();
      ctx.moveTo(x + high * lean, y - high);
      ctx.lineTo(x + high * lean + step * 0.52, y - high + Math.min(high * 0.18, step * 2));
      ctx.lineTo(x + step * 0.25, y);
      ctx.fill();
    }
    canvas.dataset.ready = "true";
    if (hoveredPeak < 0 && nextPeak >= 0) hoverStarted = now;
    hoveredPeak = nextPeak;
    if (accents.length > 0 || nextPeak !== -1 || settling) schedule();
  }

  const resize = new ResizeObserver(() => {
    for (const cue of cues) cue.peak = null;
    scrollRange = Math.max(1, document.documentElement.scrollHeight - window.innerHeight);
    schedule();
  });
  resize.observe(document.body);
  resize.observe(canvas);
  const viewport = new IntersectionObserver(([entry]) => {
    visible = entry.isIntersecting;
    if (visible) {
      schedule();
    } else {
      cancelAnimationFrame(frame);
      frame = 0;
      pointer = null;
      hoveredPeak = -1;
      tipLevels.fill(0);
    }
  }, { rootMargin: "100px 0px" });
  viewport.observe(canvas);
  function syncCue() {
    for (const cue of cues) {
      if (cue.started === null) cue.peak = null;
      cue.started = cue.element.dataset.listening === "true" ? cue.started ?? performance.now() : null;
    }
    schedule();
  }
  const gesture = new MutationObserver(syncCue);
  for (const cue of cues) gesture.observe(cue.element, { attributes: true, attributeFilter: ["data-listening"] });
  syncCue();
  function onScroll() {
    for (const cue of cues) cue.peak = null;
    clearPointer();
    schedule();
  }
  theme.addEventListener("change", schedule);
  window.addEventListener("pointermove", movePointer, { passive: true });
  document.documentElement.addEventListener("pointerleave", clearPointer);
  window.addEventListener("blur", clearPointer);
  window.addEventListener("scroll", onScroll, { passive: true });
  return () => {
    resize.disconnect();
    viewport.disconnect();
    gesture.disconnect();
    theme.removeEventListener("change", schedule);
    window.removeEventListener("pointermove", movePointer);
    document.documentElement.removeEventListener("pointerleave", clearPointer);
    window.removeEventListener("blur", clearPointer);
    window.removeEventListener("scroll", onScroll);
    cancelAnimationFrame(frame);
    canvas.style.removeProperty("transform");
    delete canvas.dataset.ready;
  };
}

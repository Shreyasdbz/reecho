// Draws a single speech envelope behind the homepage story.
import { demoPhrases, interpolateLevel, shortcutListeningMs, type DemoPhrase } from "./demo-phrases";
import peaks from "./voice-envelope.json";

const clamp = (v: number, min: number, max: number) => Math.min(max, Math.max(min, v));
const lerp = (a: number, b: number, t: number) => a + (b - a) * t;
const tau = Math.PI * 2;
const rippleTravelMs = 290;
const rippleCycleMs = 320;
type HoverRipple = { peak: number; started: number };
const speechLevels = [...peaks.map(peak => Math.max(...peak)), 0];

// Two seconds of speech followed by a breath. Hover and listening use the same recorded dynamics.
function speechLevel(elapsedMs: number) {
  return interpolateLevel(speechLevels, (Math.max(0, elapsedMs) % 2700) / 2000);
}

// Start at the pictured pill and find the closest cluster with visible ink.
function exposedPeak(anchor: DOMRect, bounds: DOMRect, covers: DOMRect[]) {
  const anchorX = anchor.left + anchor.width / 2;
  const anchorY = anchor.top + anchor.height / 2;
  let best = 0;
  let bestScore = -Infinity;
  for (let i = 0; i < peaks.length; i++) {
    const u = i / (peaks.length - 1);
    const x = bounds.left + u * bounds.width;
    const y = bounds.top + bounds.height * (0.5 + 0.39 * (0.30 * Math.sin(tau * u) + 0.22 * (u - 0.5)));
    let clearance = Math.min(x, bounds.right - x, 24);
    for (const rect of covers) {
      if (y >= rect.top && y <= rect.bottom) {
        clearance = Math.min(clearance, Math.max(rect.left - x, x - rect.right));
      }
    }
    const distance = Math.hypot(x - anchorX, y - anchorY);
    const occlusion = clearance < 0 ? bounds.width + bounds.height : 0;
    const score = -distance - occlusion + 2 * clearance + Math.max(...peaks[i]) * 0.15;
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
  const cues = Array.from(story.querySelectorAll<HTMLElement>("[data-wave-phrase]")).map(element => {
    const scene = element.closest(".app-scene, .demo-scene");
    const phrase = element.dataset.wavePhrase as DemoPhrase | "shortcut";
    return {
      element, phrase: phrase === "shortcut" ? null : demoPhrases[phrase],
      anchor: scene?.querySelector(".native-pill, .recording") ?? element,
      covers: scene?.querySelectorAll(".desktop, .specimen, .scene-copy"),
      peak: null as number | null, started: null as number | null, elapsed: 0,
    };
  });
  const theme = matchMedia("(prefers-color-scheme: dark)");
  let scrollRange = 1;
  let visible = false;
  let frame = 0;
  let previousFrame = 0;
  let pointer: { x: number; y: number } | null = null;
  let hoveredPeak = -1;
  let hoverStarted = 0;
  let ripples: HoverRipple[] = [];
  let lastRipplePeak = -1;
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
    const hero = 1 - intro * intro * (3 - 2 * intro);
    const restingAlpha = lerp(0.45, 1, hero);
    const elapsed = clamp(now - previousFrame, 0, 40) / 1000;
    previousFrame = now;
    const step = width / peaks.length;
    const dark = theme.matches;
    let nextPeak = -1;
    let nearest = Math.max(5, step);
    let settling = false;
    const hoverRadius = clamp(42 / step, 3, 12);
    const overHero = hero > 0.05;
    const rippleRadius = clamp(92 / step, 6, 30);
    ripples = ripples.filter(ripple => now - ripple.started < rippleTravelMs + rippleCycleMs);
    // A crest crosses the hero as it leaves. Its ends meet the resting print at both scroll stops.
    const heroRipple = Math.min(20, height * 0.07) * Math.sin(Math.PI * intro) ** 2;
    const voiceRadius = clamp(64 / step, 8, 30);
    const accents = [];
    for (const cue of cues) {
      if (cue.started === null) continue;
      if (cue.peak === null) {
        const covers = Array.from(cue.covers ?? [], element => element.getBoundingClientRect());
        cue.peak = exposedPeak(cue.anchor.getBoundingClientRect(), canvas.getBoundingClientRect(), covers);
      }
      const age = Math.max(0, now - cue.started);
      const syllable = cue.phrase
        ? interpolateLevel(cue.phrase.levels, age / cue.phrase.listeningMs)
        : speechLevel(age * 2000 / shortcutListeningMs);
      accents.push({ peak: cue.peak, syllable });
    }
    const attack = 1 - Math.exp(-elapsed / 0.032);
    const release = 1 - Math.exp(-elapsed / 0.065);

    for (let i = 0; i < peaks.length; i++) {
      const u = i / (peaks.length - 1);
      const x = u * width;
      const roll = tau * u;
      const spine = center + amplitude * (0.30 * Math.sin(roll) + 0.22 * (u - 0.5))
        + heroRipple * Math.sin(roll * 2 - intro * tau * 1.25);
      const swell = 0.95 + 0.12 * Math.cos(roll);
      const contour = 1 + 0.045 * Math.sin(roll * 1.5 + progress * tau * 2.5);
      let high = Math.max(0.9, amplitude * swell * contour * peaks[i][1] / 100);
      let low = Math.max(0.9, amplitude * swell * contour * peaks[i][0] / 100);
      const lean = 0.13 + 0.21 * Math.cos(roll);
      if (pointer && pointer.y >= spine - high - 5 && pointer.y <= spine + low + 5) {
        const distance = Math.abs(pointer.x - (x + (spine - pointer.y) * lean + step * 0.35));
        if (distance < nearest) {
          nearest = distance;
          nextPeak = i;
        }
      }

      let target = 0;
      for (const accent of accents) {
        const proximity = Math.max(0, 1 - Math.abs(i - accent.peak) / voiceRadius);
        target = Math.max(target, 1.8 * accent.syllable * proximity * proximity * (3 - 2 * proximity));
      }
      if (!overHero && hoveredPeak >= 0) {
        const proximity = Math.max(0, 1 - Math.abs(i - hoveredPeak) / hoverRadius);
        target = Math.max(target, speechLevel(now - hoverStarted) * proximity * proximity * (3 - 2 * proximity));
      }
      // Each fixed bar lifts and falls once as the crest reaches its distance from the cursor.
      let displacement = 0;
      for (const ripple of ripples) {
        const distance = Math.abs(i - ripple.peak) / rippleRadius;
        const phase = (now - ripple.started - distance * rippleTravelMs) / rippleCycleMs;
        if (distance >= 1 || phase <= 0 || phase >= 1) continue;
        const envelope = (1 - distance) * (1 - phase) ** 2;
        displacement += 19 * envelope * Math.sin(tau * phase);
      }
      const y = spine - hero * clamp(displacement, -16, 16);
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
    if (nextPeak < 0) lastRipplePeak = -1;
    if (overHero && nextPeak >= 0 && ripples.length < 2 &&
        (lastRipplePeak < 0 || Math.abs(nextPeak - lastRipplePeak) >= 6)) {
      ripples.push({ peak: nextPeak, started: now });
      lastRipplePeak = nextPeak;
    }
    if (hoveredPeak < 0 && nextPeak >= 0) hoverStarted = now;
    hoveredPeak = nextPeak;
    if (accents.length || ripples.length || (!overHero && nextPeak !== -1) || settling) schedule();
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
    canvas.dataset.inView = String(visible);
    if (visible) {
      schedule();
    } else {
      cancelAnimationFrame(frame);
      frame = 0;
      previousFrame = 0;
      pointer = null;
      hoveredPeak = -1;
      lastRipplePeak = -1;
      ripples = [];
      tipLevels.fill(0);
    }
  });
  viewport.observe(canvas);
  function syncCue() {
    const now = performance.now();
    for (const cue of cues) {
      const { listening, inView, waveStart } = cue.element.dataset;
      if (listening !== "true") cue.elapsed = 0;
      else if (inView !== "true" && cue.started !== null) cue.elapsed = now - cue.started;
      const started = listening === "true" && inView === "true"
        ? (waveStart === undefined ? cue.started ?? now - cue.elapsed : Number(waveStart))
        : null;
      if (started !== cue.started) cue.peak = null;
      cue.started = started;
    }
    schedule();
  }
  const gesture = new MutationObserver(syncCue);
  for (const cue of cues) gesture.observe(cue.element, { attributes: true, attributeFilter: ["data-listening", "data-wave-start", "data-in-view"] });
  syncCue();
  function onScroll() {
    ripples = [];
    lastRipplePeak = -1;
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
    delete canvas.dataset.inView;
  };
}

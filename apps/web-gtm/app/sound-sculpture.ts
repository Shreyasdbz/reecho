// Projects one sampled voice into the page. Wheel and touch input bend individual peaks.
import peaks from "./voice-envelope.json";

const clamp = (v: number, min: number, max: number) => Math.min(max, Math.max(min, v));
const lerp = (a: number, b: number, t: number) => a + (b - a) * t;
const tau = Math.PI * 2;

export function mountSculpture(canvas: HTMLCanvasElement) {
  const context = canvas.getContext("2d");
  if (!context) return;
  const ctx = context;
  const slots = Array.from(document.querySelectorAll<HTMLElement>(".wave-seat"));
  if (slots.length < 2) return;
  const scenes = slots.map(slot => slot.closest(".hero, .demo-scene, .app-scene") ?? slot);
  const shortcut = document.querySelector(".shortcut");
  const theme = matchMedia("(prefers-color-scheme: dark)");
  let frame = 0;
  let lastY = scrollY;
  let lastScroll = -Infinity;
  let velocity = 0;
  let phase = 0;
  let previousFrame = 0;
  let pointer: { x: number; y: number } | null = null;
  let hoveredPeak = -1;
  let hoverStarted = 0;
  const hoverLevels = new Float32Array(peaks.length);
  let topEdge = 0;
  let bottomEdge = 0;

  function clearPointer() {
    pointer = null;
    if (hoveredPeak !== -1) schedule();
  }

  function movePointer(event: PointerEvent) {
    if (event.pointerType === "touch" || event.buttons) {
      clearPointer();
      return;
    }
    pointer = { x: event.clientX, y: event.clientY };
    if (hoveredPeak !== -1 || (pointer.y >= topEdge && pointer.y <= bottomEdge)) schedule();
  }

  function leaveWindow(event: PointerEvent) {
    if (!event.relatedTarget) clearPointer();
  }

  function schedule() {
    if (!frame) frame = requestAnimationFrame(draw);
  }

  function scroll() {
    const now = performance.now();
    const delta = scrollY - lastY;
    if (!delta) return;
    const speed = delta / clamp(now - lastScroll, 12, 80);
    velocity = clamp(speed * 0.65 + velocity * 0.35, -2.6, 2.6);
    lastScroll = now;
    lastY = scrollY;
    schedule();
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

    const stops = scenes.map(scene => scene.getBoundingClientRect());
    const middle = (r: DOMRect) => r.top + r.height / 2;
    let index = 0;
    while (index < stops.length - 2 && middle(stops[index + 1]) < height / 2) index++;
    const a = slots[index].getBoundingClientRect(), b = slots[index + 1].getBoundingClientRect();
    const start = middle(stops[index]), end = middle(stops[index + 1]);
    const linear = clamp((height / 2 - start) / Math.max(1, end - start), 0, 1);
    const t = linear * linear * (3 - 2 * linear);
    const left = lerp(a.left, b.left, t);
    const span = lerp(a.width, b.width, t);
    const center = lerp(middle(a), middle(b), t);
    const amplitude = lerp(a.height, b.height, t) * 0.44;
    const elapsed = clamp(now - previousFrame, 0, 40) / 1000;
    previousFrame = now;
    const held = shortcut?.getAttribute("data-listening") === "true";
    const decay = Math.exp(-Math.max(0, now - lastScroll) / 185);
    const impulse = decay < 0.006 ? 0 : velocity * decay;
    const energy = held ? 1 : Math.min(1, Math.abs(impulse));
    phase += elapsed * (held ? 8 : impulse * 9);
    const travel = scrollY / Math.max(400, height) * 2.8 + phase;
    const step = span / peaks.length;
    const dark = theme.matches;

    // Hit the unmodulated signal so a contracting peak cannot lose its own hover.
    const surface = pointer && document.elementFromPoint(pointer.x, pointer.y);
    const probe = surface && !surface.closest("a, button, summary, .desktop, .specimen, .scene-copy") ? pointer : null;
    let nextPeak = -1;
    let nearest = Math.max(5, step);
    let settling = false;
    const radius = clamp(42 / step, 3, 12);
    // Play the two-second sampled sentence, followed by a breath between readings.
    const sampleIndex = Math.floor(((now - hoverStarted) % 2700) * peaks.length / 2000);
    const syllable = hoveredPeak < 0 || sampleIndex >= peaks.length ? 0 : Math.max(...peaks[sampleIndex]) / 100;
    const attack = 1 - Math.exp(-elapsed / 0.055);
    const release = 1 - Math.exp(-elapsed / 0.11);
    topEdge = Infinity;
    bottomEdge = -Infinity;

    // Slender printed faces share one spine. Their lean and height vary locally with the pulse.
    for (let i = 0; i < peaks.length; i++) {
      const u = i / (peaks.length - 1);
      const x = left + u * span;
      if (x < -amplitude || x > width + amplitude) continue;
      const roll = tau * u - travel;
      const lift = Math.sin(roll * 1.6);
      const y = center + amplitude * (0.30 * Math.sin(roll) + 0.22 * (u - 0.5) +
        energy * (0.54 * lift + 0.12 * Math.sin(3 * roll)));
      const swell = 0.95 + 0.12 * Math.cos(roll) + energy * 0.34 * Math.sin(roll * 2.3);
      let high = Math.max(0.9, amplitude * swell * peaks[i][1] / 100);
      let low = Math.max(0.9, amplitude * swell * peaks[i][0] / 100);
      const lean = 0.13 + 0.21 * Math.cos(roll) + energy * 0.32 * Math.cos(roll * 1.6);
      topEdge = Math.min(topEdge, y - high - 5);
      bottomEdge = Math.max(bottomEdge, y + low + 5);
      if (probe && probe.y >= y - high - 5 && probe.y <= y + low + 5) {
        const distance = Math.abs(probe.x - (x + (y - probe.y) * lean + step * 0.35));
        if (distance < nearest) {
          nearest = distance;
          nextPeak = i;
        }
      }

      const proximity = hoveredPeak < 0 ? 0 : Math.max(0, 1 - Math.abs(i - hoveredPeak) / radius);
      const target = syllable * proximity * proximity * (3 - 2 * proximity);
      const prior = hoverLevels[i];
      const level = lerp(prior, target, target > prior ? attack : release);
      hoverLevels[i] = level < 0.002 ? 0 : level;
      if (hoverLevels[i] > 0) {
        high += level * Math.min(4, high * 0.07);
        low += level * Math.min(4, low * 0.07);
        settling = true;
      }
      const shine = (1 + Math.sin(roll * 1.3 + energy * 2)) / 2;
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
    if (impulse !== 0 || held || nextPeak !== -1 || settling) schedule();
  }

  const resize = new ResizeObserver(schedule);
  resize.observe(document.body);
  resize.observe(canvas);
  const gesture = new MutationObserver(schedule);
  if (shortcut) gesture.observe(shortcut, { attributes: true, attributeFilter: ["data-listening"] });
  theme.addEventListener("change", schedule);
  window.addEventListener("pointermove", movePointer, { passive: true });
  window.addEventListener("pointerout", leaveWindow);
  window.addEventListener("blur", clearPointer);
  window.addEventListener("scroll", scroll, { passive: true });
  schedule();
  return () => {
    resize.disconnect();
    gesture.disconnect();
    theme.removeEventListener("change", schedule);
    window.removeEventListener("pointermove", movePointer);
    window.removeEventListener("pointerout", leaveWindow);
    window.removeEventListener("blur", clearPointer);
    window.removeEventListener("scroll", scroll);
    cancelAnimationFrame(frame);
    delete canvas.dataset.ready;
  };
}

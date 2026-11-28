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
      const high = Math.max(0.9, amplitude * swell * peaks[i][1] / 100);
      const low = Math.max(0.9, amplitude * swell * peaks[i][0] / 100);
      const lean = 0.13 + 0.21 * Math.cos(roll) + energy * 0.32 * Math.cos(roll * 1.6);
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
    if (impulse !== 0 || held) schedule();
  }

  const resize = new ResizeObserver(schedule);
  resize.observe(document.body);
  resize.observe(canvas);
  const gesture = new MutationObserver(schedule);
  if (shortcut) gesture.observe(shortcut, { attributes: true, attributeFilter: ["data-listening"] });
  theme.addEventListener("change", schedule);
  window.addEventListener("scroll", scroll, { passive: true });
  schedule();
  return () => {
    resize.disconnect();
    gesture.disconnect();
    theme.removeEventListener("change", schedule);
    window.removeEventListener("scroll", scroll);
    cancelAnimationFrame(frame);
    delete canvas.dataset.ready;
  };
}

// Compare the rendered waveform at rest, under a stationary pointer, and after leaving.
import { expect, test } from "@playwright/test";

test("hero hover sends one crest out to both sides and fades under a still pointer", async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 820 });
  await page.emulateMedia({ reducedMotion: "no-preference" });
  await page.goto("/");
  const canvas = page.locator(".wave-track canvas[data-ready]");
  await expect(canvas).toBeVisible();
  const bounds = (await canvas.boundingBox())!;
  const cursor = { x: bounds.x + bounds.width / 2, y: bounds.y + bounds.height / 2 };
  const strips = () => canvas.evaluate((el: HTMLCanvasElement) => {
    const strip = document.createElement("canvas");
    const ratio = el.width / el.clientWidth;
    strip.width = Math.ceil(8 * ratio);
    strip.height = el.height;
    const ctx = strip.getContext("2d")!;
    return [-160, -50, 0, 50, 160].map(offset => {
      ctx.clearRect(0, 0, strip.width, strip.height);
      ctx.drawImage(el, strip.width / 2 - el.width / 2 - offset * ratio, 0);
      return strip.toDataURL();
    });
  });

  const resting = await strips();
  const changed = async () => (await strips()).map((strip, i) => strip !== resting[i]);
  await page.clock.install({ time: new Date("2026-01-01T00:00:00Z") });
  await page.clock.pauseAt(new Date("2026-01-01T00:00:01Z"));
  await page.mouse.move(cursor.x, cursor.y);
  await page.clock.runFor(80);
  expect(await changed()).toEqual([false, false, true, false, false]);
  await page.clock.runFor(160);
  expect(await changed()).toEqual([false, true, true, true, false]);
  await page.clock.runFor(700);
  expect(await changed()).toEqual([false, false, false, false, false]);
});

test("the bottom waveform keeps breathing when the last dictation is done", async ({ page }) => {
  await page.goto("/");
  await page.evaluate(() => window.scrollTo({ top: document.documentElement.scrollHeight, behavior: "instant" }));
  await expect(page.locator(".app-document .scene-stage")).toHaveAttribute("data-in-view", "true");
  await expect(page.locator(".app-document .scene-stage")).toHaveAttribute("data-phase", "inserted");
  const canvas = page.locator(".sculpture[data-ready]");
  await expect(canvas).toBeInViewport();
  const opacity = () => canvas.evaluate(el => getComputedStyle(el).opacity);
  const first = await opacity();
  await expect.poll(opacity).not.toBe(first);
});

for (const width of [390, 1440]) {
  test(`one waveform changes gently through the story at ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 820 });
    await page.emulateMedia({ reducedMotion: "no-preference" });
    await page.goto("/");
    await expect(page.locator("main canvas")).toHaveCount(1);
    const canvas = page.locator(".wave-track canvas[data-ready]");
    const measure = () => canvas.evaluate((el: HTMLCanvasElement) => {
      const { width, height } = el;
      const rgba = el.getContext("2d")!.getImageData(0, 0, width, height).data;
      // Sample peak clusters to ignore the transparent gaps between individual bars.
      const bands = [];
      for (let band = 0; band < 16; band++) {
        let top = height, bottom = 0;
        for (let x = Math.floor(band * width / 16); x < Math.floor((band + 1) * width / 16); x++) {
          for (let y = 0; y < height; y++) {
            if (rgba[(y * width + x) * 4 + 3] > 16) {
              top = Math.min(top, y);
              bottom = Math.max(bottom, y);
            }
          }
        }
        bands.push({ center: (top + bottom) / 2, span: bottom - top });
      }
      return { x: el.getBoundingClientRect().x, offsetY: new DOMMatrix(getComputedStyle(el).transform).m42, width, bands };
    });
    const start = await measure();
    await page.evaluate(() => window.scrollTo({ top: window.innerHeight * 0.45, behavior: "instant" }));
    await expect.poll(async () => {
      const middle = await measure();
      const crests = middle.bands.map((band, i) => band.center - start.bands[i].center);
      return Math.max(...crests) - Math.min(...crests);
    }).toBeGreaterThan(12);
    for (const name of ["code", "document"]) {
      const scene = page.locator(`.app-${name}`);
      await scene.evaluate(el => el.scrollIntoView({ block: "center", behavior: "instant" }));
      await expect(canvas).toBeInViewport();
      const current = await measure();
      expect(current.x).toBe(start.x);
      expect(current.width).toBe(start.width);
      const shifts = current.bands.map((b, i) => start.bands[i].center - b.center);
      expect(current.offsetY).toBeGreaterThan(name === "document" ? 64 : 18);
      expect(current.offsetY).toBeLessThan(110);
      expect(Math.max(...shifts.map(Math.abs))).toBeLessThan(8);
      expect(current.bands.some((b, i) => b.span !== start.bands[i].span)).toBe(true);
    }
    await page.evaluate(() => window.scrollTo({ top: 0, behavior: "instant" }));
    await expect.poll(measure).toEqual(start);
  });
}

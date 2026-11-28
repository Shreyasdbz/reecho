// Compare the rendered waveform at rest, under a stationary pointer, and after leaving.
import { expect, test } from "@playwright/test";

test("hover pulses nearby peaks and settles back to the original waveform", async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 820 });
  await page.emulateMedia({ reducedMotion: "no-preference" });
  await page.goto("/");
  const canvas = page.locator(".wave-track canvas[data-ready]");
  await expect(canvas).toBeVisible();
  const point = await canvas.evaluate((el: HTMLCanvasElement) => {
    const x = Math.floor(el.width / 2);
    const column = el.getContext("2d")!.getImageData(x, 0, 1, el.height).data;
    const ink = [];
    for (let y = 0; y < el.height; y++) if (column[y * 4 + 3] > 160) ink.push(y);
    if (!ink.length) throw new Error("Expected a painted peak in the middle of the hero");
    const bounds = el.getBoundingClientRect();
    return { x: bounds.left + x * el.clientWidth / el.width, y: bounds.top + ink[Math.floor(ink.length / 2)] * el.clientHeight / el.height };
  });
  const pixels = () => canvas.evaluate((el: HTMLCanvasElement) => el.toDataURL());
  const distant = () => canvas.evaluate((el: HTMLCanvasElement) => {
    const sample = document.createElement("canvas");
    sample.width = Math.floor(el.width / 4);
    sample.height = el.height;
    sample.getContext("2d")!.drawImage(el, 0, 0);
    return sample.toDataURL();
  });
  // Sample neighboring peaks outside the smaller hover radius used in the demos.
  const neighbors = () => canvas.evaluate((el: HTMLCanvasElement) => {
    const ratio = el.width / el.clientWidth;
    const ctx = el.getContext("2d")!;
    const strip = ctx.getImageData(Math.floor(el.width / 2 + 52 * ratio), 0, Math.ceil(16 * ratio), el.height);
    let ink = 0;
    for (let i = 3; i < strip.data.length; i += 4) ink += strip.data[i];
    return ink;
  });
  const restingNeighbors = await neighbors();
  const resting = await pixels();
  const outsideHover = await distant();
  await page.mouse.move(point.x, point.y);
  await expect.poll(pixels).not.toBe(resting);
  await expect.poll(neighbors).not.toBe(restingNeighbors);
  const firstBeat = await pixels();
  await expect.poll(pixels).not.toBe(firstBeat);
  expect(await distant()).toBe(outsideHover);
  await page.mouse.move(1, 1);
  await expect.poll(pixels).toBe(resting);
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

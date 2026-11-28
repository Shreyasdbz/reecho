// Compare the rendered waveform at rest, under a stationary pointer, and after leaving.
import { expect, test } from "@playwright/test";

test("hover pulses nearby peaks and settles back to the original waveform", async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 820 });
  await page.emulateMedia({ reducedMotion: "no-preference" });
  await page.goto("/");
  const canvas = page.locator(".hero canvas[data-ready]");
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
  const resting = await pixels();
  const outsideHover = await distant();
  await page.mouse.move(point.x, point.y);
  await expect.poll(pixels).not.toBe(resting);
  const firstBeat = await pixels();
  await expect.poll(pixels).not.toBe(firstBeat);
  expect(await distant()).toBe(outsideHover);
  await page.mouse.move(1, 1);
  await expect.poll(pixels).toBe(resting);
});

for (const width of [390, 1440]) {
  test(`waveform scrolls with the hero and keeps its shape at ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 820 });
    await page.emulateMedia({ reducedMotion: "no-preference" });
    await page.goto("/");
    const canvas = page.locator(".hero canvas[data-ready]");
    const read = () => canvas.evaluate((el: HTMLCanvasElement) => {
      const bounds = el.getBoundingClientRect();
      return {
        x: bounds.x, documentY: bounds.y + scrollY, width: bounds.width,
        height: bounds.height, picture: el.toDataURL(),
      };
    });
    const before = await read();
    for (const offset of [180, 60, 0]) {
      await page.evaluate(y => window.scrollTo({ top: y, behavior: "instant" }), offset);
      await expect.poll(() => page.evaluate(() => scrollY)).toBe(offset);
      const after = await read();
      expect(after.picture === before.picture).toBe(true);
      expect({ ...after, picture: null }).toEqual({ ...before, picture: null });
    }
  });
}

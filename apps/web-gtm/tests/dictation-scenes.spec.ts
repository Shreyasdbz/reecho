// The final example must reach every native state even when the page cannot scroll any further.
import { expect, test } from "@playwright/test";

for (const width of [390, 1440]) {
  test(`visible pill completes the last dictation at ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 820 });
    await page.emulateMedia({ reducedMotion: "no-preference" });
    await page.goto("/");
    const scene = page.locator(".app-document");
    const replay = scene.getByRole("button", { name: /Replay dictation/ });
    await expect(replay).toBeAttached();
    await page.evaluate(() => window.scrollTo(0, document.documentElement.scrollHeight));
    for (const phase of ["listening", "processing", "inserted"]) {
      const pill = scene.locator(`.native-pill .${phase}`);
      await expect(pill).toBeInViewport({ ratio: 0.9 });
      await expect(pill).toHaveCSS("opacity", "1");
      await expect(scene.locator(`.menu-glyph .${phase}`)).toHaveCSS("opacity", "1");
    }
    await replay.click();
    await expect(scene.locator(".native-pill .listening")).toHaveCSS("opacity", "1");
  });
}

test("reduced motion lets the reader step through hands-free dictation", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.goto("/");
  const scene = page.locator(".app-prompt");
  for (const [label, phase] of [
    ["Show recording", "listening"], ["Show transcription", "processing"], ["Show inserted text", "inserted"],
  ]) {
    await scene.getByRole("button", { name: new RegExp(label) }).click();
    await expect(scene.locator(`.native-pill .${phase}`)).toHaveCSS("opacity", "1");
    await expect(scene.locator(`.menu-glyph .${phase}`)).toHaveCSS("opacity", "1");
  }
  await expect(scene.locator(".drafted")).toBeVisible();
});

for (const width of [390, 1280]) {
  test(`each replay pulses exposed waveform ink at ${width}px`, async ({ page }) => {
    await page.setViewportSize({ width, height: 820 });
    await page.emulateMedia({ reducedMotion: "no-preference" });
    await page.goto("/");
    const canvas = page.locator(".wave-track canvas[data-ready]");
    for (const name of ["code", "review", "prompt", "document"]) {
      const scene = page.locator(`.app-${name}`);
      await scene.evaluate(el => el.scrollIntoView({ block: "center" }));
      await expect(scene.locator('[data-listening="true"]')).toBeAttached();
      await expect(scene.locator('[data-phase="inserted"]')).toBeAttached();
      // Allow any automatic playback and its final syllable to settle before replay.
      await expect(scene.getByRole("button", { name: /Replay dictation/ })).toBeAttached();
      await page.waitForTimeout(900);
      const resting = await canvas.evaluateHandle((el: HTMLCanvasElement) =>
        el.getContext("2d")!.getImageData(0, 0, el.width, el.height).data);
      const print = () => canvas.evaluate((el: HTMLCanvasElement) => el.toDataURL());
      const original = await print();
      await scene.getByRole("button", { name: /Replay dictation/ }).evaluate(el => (el as HTMLButtonElement).click());
      await expect.poll(() => canvas.evaluate((el: HTMLCanvasElement, before) => {
        const pixels = el.getContext("2d")!.getImageData(0, 0, el.width, el.height).data;
        const rect = el.getBoundingClientRect();
        for (let y = 0; y < el.height; y += 2) {
          for (let x = 0; x < el.width; x += 2) {
            const alpha = (y * el.width + x) * 4 + 3;
            if (Math.abs(pixels[alpha] - before[alpha]) < 12) continue;
            const at = document.elementFromPoint(rect.left + x * rect.width / el.width, rect.top + y * rect.height / el.height);
            if (at && !at.closest(".desktop, .scene-copy, .specimen, button")) return true;
          }
        }
        return false;
      }, resting)).toBe(true);
      await expect(scene.locator('[data-phase="inserted"]')).toBeAttached();
      await expect.poll(async () => (await print()) === original).toBe(true);
      await resting.dispose();
    }
  });
}

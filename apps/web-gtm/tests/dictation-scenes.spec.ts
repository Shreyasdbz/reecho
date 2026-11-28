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

test("each app replay wakes the waveform and returns it to rest", async ({ page }) => {
  await page.setViewportSize({ width: 1280, height: 820 });
  await page.emulateMedia({ reducedMotion: "no-preference" });
  await page.goto("/");
  for (const name of ["code", "review", "prompt", "document"]) {
    const scene = page.locator(`.app-${name}`);
    const canvas = page.locator(".wave-track canvas[data-ready]");
    const pixels = () => canvas.evaluate((el: HTMLCanvasElement) => el.toDataURL());
    await scene.evaluate(el => el.scrollIntoView({ block: "center" }));
    const replay = scene.getByRole("button", { name: /Replay dictation/ });
    await expect(scene.locator('[data-listening="true"]')).toBeAttached();
    await expect(scene.locator('[data-phase="inserted"]')).toBeAttached();
    // Allow the final syllable to decay before comparing the replay at the same scroll position.
    await page.waitForTimeout(800);
    const resting = await pixels();
    await replay.evaluate(button => (button as HTMLButtonElement).click());
    await expect.poll(async () => (await pixels()) !== resting).toBe(true);
    await expect(scene.locator('[data-phase="inserted"]')).toBeAttached();
    await expect.poll(async () => (await pixels()) === resting).toBe(true);
  }
});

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
  await expect(page.locator(".wave-track")).toBeHidden();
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

test("forced colors preserve the hands-free waveform and stop indicator", async ({ page }) => {
  await page.emulateMedia({ forcedColors: "active", reducedMotion: "reduce" });
  await page.goto("/");
  const scene = page.locator(".app-prompt");
  await scene.getByRole("button", { name: /Show recording/ }).click();
  const colors = await scene.locator(".pill-face").evaluate(pill => ({
    face: getComputedStyle(pill).backgroundColor,
    border: getComputedStyle(pill).borderTopColor,
    width: getComputedStyle(pill).borderTopWidth,
    bars: Array.from(pill.querySelectorAll(".pill-bars i"), bar => getComputedStyle(bar).backgroundColor),
    stop: getComputedStyle(pill.querySelector(".pill-stop")!).backgroundColor,
    square: getComputedStyle(pill.querySelector(".pill-stop")!, "::after").backgroundColor,
  }));
  expect(colors.width).toBe("1px");
  expect(colors.border).not.toBe(colors.face);
  expect(colors.bars).not.toContain(colors.face);
  expect(colors.stop).not.toBe(colors.face);
  expect(colors.square).not.toBe(colors.stop);
});

test("Replay dictation moves the bars without resizing them and pauses outside the viewport", async ({ page }) => {
  await page.goto("/");
  const scene = page.locator(".app-prompt");
  const stage = scene.locator(".scene-stage");
  const bar = scene.locator(".pill-bars i").nth(4);
  const pill = scene.locator(".native-pill");
  await pill.scrollIntoViewIfNeeded();
  await expect(stage).toHaveAttribute("data-in-view", "true");
  await scene.getByRole("button", { name: /Replay dictation/ }).click();
  const read = () => bar.evaluate(el => {
    const { height, transform } = getComputedStyle(el);
    return { height, transform };
  });
  await expect(pill.locator(".listening")).toHaveCSS("opacity", "1");
  const initial = await read();
  await expect.poll(async () => (await read()).transform).not.toBe(initial.transform);
  expect((await read()).height).toBe(initial.height);

  await page.evaluate(() => window.scrollTo({ top: 0, behavior: "instant" }));
  await expect(stage).toHaveAttribute("data-in-view", "false");
  const paused = await read();
  await page.clock.install();
  await page.clock.fastForward(3000);
  await expect(stage).toHaveAttribute("data-phase", "listening");
  expect(await read()).toEqual(paused);

  await pill.scrollIntoViewIfNeeded();
  await expect(stage).toHaveAttribute("data-in-view", "true");
  await expect.poll(async () => (await read()).transform).not.toBe(paused.transform);
});

test("Replay dictation starts even when the pill is partly above the viewport", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "no-preference" });
  await page.goto("/");
  const scene = page.locator(".app-prompt");
  const stage = scene.locator(".scene-stage");
  const pill = scene.locator(".native-pill");
  const replay = scene.getByRole("button", { name: /Replay dictation/ });
  await expect(replay).toBeAttached();
  await pill.scrollIntoViewIfNeeded();
  await expect(stage).toHaveAttribute("data-phase", "listening");
  await expect(stage).toHaveAttribute("data-phase", "inserted");
  await pill.evaluate(el => {
    const { bottom, height } = el.getBoundingClientRect();
    window.scrollBy({ top: bottom - height * 0.55, behavior: "instant" });
  });
  await expect(pill).toBeInViewport();
  await expect(pill).not.toBeInViewport({ ratio: 0.6 });
  await expect(replay).toBeInViewport({ ratio: 1 });
  await replay.click();
  await expect(stage).toHaveAttribute("data-phase", "listening");
  await expect(stage).toHaveAttribute("data-phase", "processing");
  await expect(stage).toHaveAttribute("data-phase", "inserted");
});

for (const width of [390, 1280]) {
  for (const name of ["code", "review", "prompt", "document"]) {
    test(`${name} pulses next to the window and settles on insertion at ${width}px`, async ({ page }) => {
      await page.setViewportSize({ width, height: 820 });
      await page.emulateMedia({ reducedMotion: "no-preference" });
      await page.goto("/");
      const canvas = page.locator(".wave-track canvas[data-ready]");
      const scene = page.locator(`.app-${name}`);
      await scene.evaluate(el => el.scrollIntoView({ block: "center" }));
      await expect(scene.locator('[data-listening="true"]')).toBeAttached();
      await expect(scene.locator('[data-phase="inserted"]')).toBeAttached();
      // Capture the resting wave as soon as automatic insertion completes.
      await expect(scene.getByRole("button", { name: /Replay dictation/ })).toBeAttached();
      const resting = await canvas.evaluateHandle((el: HTMLCanvasElement) =>
        el.getContext("2d")!.getImageData(0, 0, el.width, el.height).data);
      const print = () => canvas.evaluate((el: HTMLCanvasElement) => el.toDataURL());
      const original = await print();
      await scene.getByRole("button", { name: /Replay dictation/ }).evaluate(el => (el as HTMLButtonElement).click());
      await expect.poll(() => canvas.evaluate((el: HTMLCanvasElement, before) => {
        const pixels = el.getContext("2d")!.getImageData(0, 0, el.width, el.height).data;
        const rect = el.getBoundingClientRect();
        const desktop = document.querySelector('.app-scene [data-listening="true"] .desktop')?.getBoundingClientRect();
        if (!desktop) return false;
        for (let y = 0; y < el.height; y += 2) {
          for (let x = 0; x < el.width; x += 2) {
            const alpha = (y * el.width + x) * 4 + 3;
            if (Math.abs(pixels[alpha] - before[alpha]) < 12) continue;
            const px = rect.left + x * rect.width / el.width;
            const py = rect.top + y * rect.height / el.height;
            const gap = Math.hypot(Math.max(0, desktop.left - px, px - desktop.right),
              Math.max(0, desktop.top - py, py - desktop.bottom));
            if (gap > 110) continue;
            const at = document.elementFromPoint(px, py);
            if (at && !at.closest(".desktop, .scene-copy, .specimen, button")) return true;
          }
        }
        return false;
      }, resting)).toBe(true);
      await expect(scene.locator('[data-phase="inserted"]')).toBeAttached();
      expect((await print()) === original).toBe(true);
      await resting.dispose();
    });
  }
}

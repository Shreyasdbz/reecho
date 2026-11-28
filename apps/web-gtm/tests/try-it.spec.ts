// Cover the first scroll into the hero demo and a visitor taking over the shortcut.
import { expect, test } from "@playwright/test";

test("scrolling to the shortcut presses it and inserts the sentence once", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "no-preference" });
  await page.goto("/");
  const demo = page.locator(".specimen");
  const shortcut = demo.getByRole("button");
  await shortcut.scrollIntoViewIfNeeded();
  await expect(shortcut).toHaveText(/Release to insert/);
  await expect(demo.locator(".inserted")).toHaveText("Can we move tomorrow’s call to ten?");
  await page.evaluate(() => window.scrollTo(0, 0));
  await expect(shortcut).not.toBeInViewport();
  await shortcut.scrollIntoViewIfNeeded();
  await expect(shortcut).toHaveText(/Hold to replay/);
});

test("holding Space takes over the automatic press until release", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "no-preference" });
  await page.goto("/#demo");
  const shortcut = page.locator(".shortcut");
  await shortcut.scrollIntoViewIfNeeded();
  await expect(shortcut).toHaveText(/Release to insert/);
  await shortcut.focus();
  await page.keyboard.down("Space");
  await page.waitForTimeout(1800);
  await expect(shortcut).toHaveText(/Release to insert/);
  await page.keyboard.up("Space");
  await expect(shortcut).toHaveText(/Hold to replay/);
});

test("Reduce Motion leaves the demo ready for manual dictation", async ({ page }) => {
  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.goto("/#demo");
  const shortcut = page.locator(".shortcut");
  await shortcut.scrollIntoViewIfNeeded();
  await expect(shortcut).toHaveText(/Hold to dictate/);
  await shortcut.click();
  await expect(page.locator(".specimen .inserted")).toBeVisible();
});

test("the mobile shortcut keeps the wave in place through press and release", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  await page.goto("/");
  const shortcut = page.locator(".shortcut");
  await shortcut.scrollIntoViewIfNeeded();
  await expect(shortcut).toHaveText(/Hold to replay/);
  const seat = page.locator(".wave-track canvas[data-ready]");
  const resting = await seat.boundingBox();
  await shortcut.focus();
  await page.keyboard.down("Space");
  await expect(shortcut).toHaveText(/Release to insert/);
  expect(await seat.boundingBox()).toEqual(resting);
  await page.keyboard.up("Space");
  await expect(shortcut).toHaveText(/Hold to replay/);
  expect(await seat.boundingBox()).toEqual(resting);
});

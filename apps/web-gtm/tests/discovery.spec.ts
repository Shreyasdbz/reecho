// Check what a crawler or messaging client can read without JavaScript.
import { expect, test } from "@playwright/test";
import { origin, pages, shareImage } from "../app/site";

test.use({ javaScriptEnabled: false });

test("shared links identify their page and load the Reecho preview", async ({ page, request }) => {
  const titles = new Set<string>();
  for (const path of pages) {
    const response = await page.goto(path);
    expect(response?.status()).toBe(200);
    const url = new URL(path, origin).href;
    titles.add(await page.title());
    await expect(page.locator('link[rel=canonical]')).toHaveAttribute("href", url);
    await expect(page.locator('meta[property="og:url"]')).toHaveAttribute("content", url);
    await expect(page.locator('meta[property="og:image"]')).toHaveAttribute("content", origin + shareImage);
    await expect(page.locator('meta[name="twitter:card"]')).toHaveAttribute("content", "summary_large_image");
    await expect(page.locator('meta[name=description]')).toHaveAttribute("content", /\S/);
    await expect(page.locator("h1")).toBeVisible();
  }
  expect(titles.size).toBe(pages.length);
  const image = await request.get(shareImage);
  expect(image.headers()["content-type"]).toContain("image/png");
  const bytes = await image.body();
  expect([bytes.readUInt32BE(16), bytes.readUInt32BE(20)]).toEqual([1200, 630]);
});

test("the guide and release information are discoverable from the exported homepage", async ({ page, request }) => {
  await page.goto("/");
  const brand = page.getByRole("link", { name: "Reecho", exact: true });
  await expect(brand).toHaveAttribute("href", "/");
  await expect(brand.getByText("Voice", { exact: true })).toBeVisible();
  await expect(page).toHaveTitle(/Reecho.*voice dictation/);
  await expect(page.locator('link[rel=canonical]')).toHaveAttribute("href", "https://reechovoice.com/");
  const data = JSON.parse(await page.locator('script[type="application/ld+json"]').innerText());
  const software = data["@graph"].find((item: { "@type": string }) => item["@type"] === "SoftwareApplication");
  expect(software.name).toBe("Reecho");
  expect(software.url).toBe("https://reechovoice.com/");
  expect(software.downloadUrl).toBe(await page.locator(".download").getAttribute("href", {timeout: 500}).catch(() => undefined));
  await page.getByRole("link", { name: "Mac dictation guide" }).click();
  await expect(page).toHaveURL(/\/guide\/?$/);
  const robots = await request.get("/robots.txt");
  expect(await robots.text()).toContain("Sitemap: " + origin + "/sitemap.xml");
  const sitemap = await request.get("/sitemap.xml");
  const locations = [...(await sitemap.text()).matchAll(/<loc>([^<]+)<\/loc>/g)].map(match => match[1]);
  expect(locations.sort()).toEqual(pages.map(path => new URL(path, origin).href).sort());
});

test("read a product update from the homepage and return to the archive", async ({page}) => {
  await page.goto("/");
  await page.getByRole("link", {name: "Blog", exact: true}).click();
  await page.getByRole("link", {name: "A place to keep your voice memos"}).click();
  await expect(page.locator("article h1")).toHaveText("A place to keep your voice memos");
  await expect(page.getByRole("link", {name: "Reecho 0.3.0 on GitHub"})).toHaveAttribute("href", /releases\/tag\/v0\.3\.0$/);
  await page.getByRole("link", {name: "Reecho Blog"}).click();
  await expect(page.locator("h1")).toHaveText("Blog");
});

test("Studio, storage and speech models are discoverable without JavaScript", async ({ page, request }) => {
  await page.goto("/");
  await page.getByRole("navigation").getByRole("link", { name: "Studio", exact: true }).click();
  const studio = page.getByRole("region", { name: "Record a memo or meeting." });
  await expect(studio.getByRole("heading", { level: 2 })).toBeInViewport();
  await expect(studio.getByText(/read along while you talk/)).toBeVisible();
  await expect(studio.getByText(/recording bar stays available/)).toBeVisible();
  await expect(studio.getByText(/Reecho never downloads it automatically/)).toBeVisible();
  await expect(studio.getByRole("link", { name: /Summarize a recording/ })).toHaveAttribute("href", "/guide/#summarize-a-recording");
  await expect(studio.getByText(/Memos start on your Mac/)).toContainText("iCloud Drive");
  await expect(studio.getByText(/Balanced is the default/)).toContainText("Accurate");
  const image = studio.getByRole("link", { name: /full size/ });
  const capture = await request.get((await image.getAttribute("href"))!);
  expect(capture.status()).toBe(200);
  expect(capture.headers()["content-type"]).toContain("image/webp");
  await studio.getByRole("link", { name: /Inside Studio/ }).click();
  await expect(page.getByRole("heading", { level: 1 })).toHaveText("A new Studio for memos and meetings");
});

test("the 0.5.0 update and guide explain where the new features work", async ({page}) => {
  await page.goto("/blog/");
  await page.getByRole("link", {name: "A new Studio for memos and meetings"}).click();
  await expect(page).toHaveURL(/\/blog\/read-along-in-studio\/$/);
  await expect(page.getByRole("link", {name: "Reecho 0.5.0 on GitHub"})).toHaveAttribute("href", /releases\/tag\/v0\.5\.0$/);
  await expect(page.getByText(/short bursts in supported TextEdit documents and Stickies notes/)).toBeVisible();
  await expect(page.getByText(/choose to download the 1\.12 GB Qwen model/)).toContainText("Reecho never downloads it automatically");
  await expect(page.getByRole("img", {name: /History in Reecho with the Studio recording bar/})).toBeVisible();
  await page.goto("/guide/");
  await expect(page.getByText(/works for eligible single- or multi-line dictation in supported TextEdit documents and Stickies notes/)).toBeVisible();
  await expect(page.getByText(/a provisional transcript appears in passages/)).toBeVisible();
  await expect(page.getByText(/adjusts call audio separately before mixing/)).toBeVisible();
  await expect(page.getByText(/Command–K in the Reecho window/)).toBeVisible();
  await expect(page.getByRole("img", {name: /History open while a Studio memo is recording/})).toBeVisible();
  await expect(page.locator("#summarize-a-recording")).toHaveText("Summarize a recording");
  await expect(page.getByText(/Open the menu next to Recordings to sort by/)).toContainText("or filter by All");
  await expect(page.getByText(/decisions or next steps in a short, generated paragraph/)).toBeVisible();
  await expect(page.getByText(/Studio prefers Apple Intelligence/)).toContainText("Models → Studio Summaries");
  await page.goto("/privacy/");
  await expect(page.getByText(/optional Qwen model/)).toContainText("fetched only when you choose Download Summary Model");
  await page.goto("/");
  await expect(page.getByText(/short bursts in supported TextEdit documents and Stickies notes/)).toBeVisible();
});

test("the 0.5.1 update and guide show Studio browsing and shortcuts", async ({ page }) => {
  await page.goto("/");
  await page.getByRole("link", { name: "Skim your recordings" }).click();
  await expect(page).toHaveURL(/\/blog\/studio-summaries-and-shortcuts\/$/);
  await expect(page.getByRole("link", { name: "Reecho 0.5.1 on GitHub" })).toHaveAttribute("href", /releases\/tag\/v0\.5\.1$/);
  await expect(page.getByText(/falls back to the transcript opening/)).toBeVisible();
  await page.goto("/guide/");
  await expect(page.getByRole("img", { name: /command palette shows Record Memo with ⇧⌘N and Record Meeting with ⌥⌘N/ })).toBeVisible();
  await expect(page.getByText(/sort by Newest, Oldest, Longest or Title/)).toContainText("Has summary");
});

test("the 0.5.2 update and guide show Studio pins and row actions", async ({ page }) => {
  await page.goto("/");
  await expect(page.getByRole("img", { name: /native macOS sidebar and Studio with a pinned meeting/ })).toBeVisible();
  await page.getByRole("link", { name: "Pin a recording" }).click();
  await expect(page).toHaveURL(/\/blog\/pin-studio-recordings\/$/);
  await expect(page.getByRole("link", { name: "Reecho 0.5.2 on GitHub" })).toHaveAttribute("href", /releases\/tag\/v0\.5\.2$/);
  await page.goto("/guide/");
  await expect(page.getByRole("img", { name: /pinned meeting’s context menu/ })).toBeVisible();
  await expect(page.getByText(/Swipe right on a saved memo or meeting/)).toContainText("Reecho asks before removing");
});

test("the next release explains snippet consent, caption exports, and Read Aloud", async ({ page }) => {
  await page.goto("/");
  await page.getByRole("link", { name: "What’s new in Reecho" }).click();
  await expect(page).toHaveURL(/\/blog\/reusable-dictation-and-studio-captions\/$/);
  await expect(page.getByRole("heading", { level: 1 })).toHaveText("Say less. Keep more of what you record.");
  await expect(page.getByRole("img", { name: /Create Sync Folder and Join Existing Folder/ })).toBeVisible();
  await page.goto("/guide/#spoken-snippets");
  await expect(page.getByText(/Sync is off by default/)).toContainText("Try Again");
  await expect(page.getByText(/For a saved screen recording/)).toContainText("Generate Playback Timings");
  await expect(page.getByText(/Pause, resume or stop without playing the original recording/)).toContainText("VO–A");
  await page.goto("/privacy/");
  await expect(page.getByText(/Snippet names and insertion text stay on your Mac/)).toContainText("does not remove copies already shared");
});

test("the meetings guide links to the regular Studio release", async ({page, request}) => {
  await page.goto("/");
  await page.getByRole("link", {name: "Record a headphone call"}).click();
  await expect(page.getByRole("heading", {level: 1})).toHaveText("Use a separate microphone for a call");
  await expect(page.getByRole("link", {name: /0.4.2 on GitHub/})).toHaveAttribute("href", /releases\/tag\/v0\.4\.2$/);
  await page.goto("/");
  await page.getByRole("link", {name: "Name a speaker"}).click();
  await expect(page.getByRole("link", {name: "Reecho 0.4.3 on GitHub"})).toHaveAttribute("href", /releases\/tag\/v0\.4\.3$/);
  await page.goto("/guide/");
  await page.getByRole("link", {name: /See the speaker controls/}).click();
  const screenshot = page.getByRole("img", {name: /Maya and Jules/});
  await expect(screenshot).toHaveAttribute("src", "/blog/name-meeting-speakers.webp");
  expect((await request.get((await screenshot.getAttribute("src"))!)).headers()["content-type"]).toContain("image/webp");
  const image = await request.get("/blog/record-a-headphone-call.webp");
  expect(image.headers()["content-type"]).toContain("image/webp");
});

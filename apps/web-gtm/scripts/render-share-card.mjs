// Render the link preview from the same waveform and icon used on the homepage.
import { chromium } from "@playwright/test";
import { readFile } from "node:fs/promises";
import { fileURLToPath } from "node:url";

const assets = new URL("../public/", import.meta.url);
async function dataURL(name, type) {
  const bytes = await readFile(new URL(name, assets));
  return "data:image/" + type + ";base64," + bytes.toString("base64");
}
const browser = await chromium.launch();
try {
  const page = await browser.newPage({ viewport: { width: 1200, height: 630 } });
  const icon = await dataURL("reecho-icon.png", "png");
  const wave = await dataURL("wave-print.webp", "webp");
  await page.setContent(`
    <style>
      * { box-sizing: border-box; }
      body { margin: 0; overflow: hidden; background: #f8f7f5; color: #25211f; }
      header { position: absolute; left: 76px; right: 76px; top: 48px; display: flex; align-items: center;
        justify-content: space-between; padding-bottom: 18px; border-bottom: 1px solid #d8d2ce;
        font: 26px system-ui, sans-serif; }
      strong { display: flex; align-items: center; gap: 12px; letter-spacing: -.04em; }
      h1 { position: absolute; top: 130px; left: 72px; margin: 0; font: 122px/.91 Georgia, serif;
        letter-spacing: -.063em; z-index: 1; }
      .wave { position: absolute; width: 1340px; height: 276px; bottom: -10px; left: -70px; }
    </style>
    <header><strong><img src="${icon}" width="48" height="48" alt="">Reecho</strong>Offline dictation for Mac</header>
    <h1>Talk instead<br>of typing.</h1><img class="wave" src="${wave}" alt="">
  `);
  await page.locator("img").evaluateAll(images => Promise.all(images.map(image => image.decode())));
  await page.screenshot({ path: fileURLToPath(new URL("reecho-dictation-card.png", assets)) });
} finally { await browser.close(); }

# Reecho marketing site

Next.js statically exports the homepage, guide, blog and privacy policy. The sample uses a
fixed sentence and runs in the browser. Press and release the demo button with
a pointer or with Space while the button has focus. Enter also works in two
presses. The demo requests no microphone permission.

```sh
cd apps/web-gtm
npm ci
npm run dev
```

Use Node 22 or 24. To test the same build Railway serves, run `npm run build`
and `npm start`. The server listens on `PORT`, defaulting to 3000 locally.

## App examples and browser checks

Each example in [examples.tsx](app/examples.tsx) pairs a destination window
with Reecho’s pill and menu glyph. The default HTML shows the completed example.
With JavaScript, playback starts when the pill is in view. Reduce Motion keeps
the result visible and offers manual steps. The levels in
[demo-phrases.ts](app/demo-phrases.ts) come from local readings of the
dictated text using the macOS Samantha voice. Each curve samples loudness in
64 intervals across its phrase and ends at zero. The pill timeline fits the
curve to the example’s listening time. Use invented text for all captures.

To check playback against the static export, install the test browser once and
run the browser tests. They check that one wave keeps its horizontal position and gently changes shape on desktop and mobile, that
hover and replay move nearby peaks, and that Reduce Motion offers manual steps.

```sh
npx playwright install chromium
npm run test:browser
```

## Railway

The canonical site is [reechovoice.com](https://reechovoice.com/). The domain
is registered with Cloudflare, which manages DNS; Railway serves the site.
Keep the Railway hostname attached for older versions of the updater.

Deploy only this directory as the service root. From the repository root:

```sh
railway up ./apps/web-gtm --path-as-root --project <project-id> --environment production --service <service>
```

Railway reads `railway.toml` from the service root. Check the deployment status,
the public [homepage](https://reechovoice.com/), and the
[privacy policy](https://reechovoice.com/privacy/) after deploying.

## Download link

Set `REECHO_DOWNLOAD_URL` at build time to the public HTTPS URL of the signed,
notarized package after the clean-Mac install check. Rebuild the static export
to show the download button. The
[macOS distribution guide](../../docs/product/macos-distribution.md) covers
signing and packaging.

The production Railway service mounts its release volume at
`/app/out/downloads`. Versioned ZIPs and their `.sha256` files survive site
deployments. For a release, stage a clean copy of the site source and place
the ZIP and checksum in its `release-seed/` directory. Deploy that directory
as the service root. Startup copies the files to the mounted volume before
serving pages and refuses to replace a version with different bytes. Later
site deployments can omit the seed directory.

For each release, set `REECHO_DOWNLOAD_URL` to the HTTPS enclosure URL in the
signed appcast. For the custom-domain migration, point the variable to the
same ZIP under `https://reechovoice.com/downloads/` without editing the signed
appcast. For other website-only updates, keep the existing variable, appcast
and release volume. After deployment, check the homepage link and compare the
downloaded ZIP’s SHA-256 with the checksum on both the website and GitHub.

## Link previews and search

The home page, [dictation guide](app/guide/page.tsx) and privacy policy are
readable in the static export. Their canonical URLs, Open Graph metadata,
sitemap and robots file share the production origin in `app/site.ts`.
The share image is a static 1200 × 630 PNG. To regenerate it after an art
change, run `node scripts/render-share-card.mjs` with Playwright Chromium
installed. Run `npx playwright test tests/discovery.spec.ts` after building.

## Publish a blog update

Add a post at the top of `app/blog/posts.ts`. Choose a permanent slug, a publication date (YYYY-MM-DD), a title, one sentence for the index and link preview, and a few short paragraphs. Include `release` for a published GitHub version. The export builds the index, article, social metadata and sitemap from that entry. Open the permalink in the preview, then deploy the site. For a release post, publish alongside the verified download.

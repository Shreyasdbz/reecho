# Reecho marketing site

Next.js statically exports the homepage and privacy policy. The sample uses a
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

## Railway

Deploy only this directory as the service root. From the repository root:

```sh
railway up ./apps/web-gtm --path-as-root --project <project-id> --environment production --service <service>
```

Railway reads `railway.toml` from the service root. Check the deployment status
and the public home and privacy pages after deploying.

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

For version 0.1.0, set `REECHO_DOWNLOAD_URL` to the production site's
`/downloads/Reecho-0.1.0-macOS.zip` HTTPS URL. Verify the deployed homepage
and re-download the ZIP to compare it with its published checksum.

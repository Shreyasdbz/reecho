# Reecho marketing site

Next.js statically exports the homepage and privacy policy. The sample uses a
fixed sentence and runs in the browser.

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

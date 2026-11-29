# ADR 0008: Publish the desktop release website with Tier 0

Status: accepted, 2026-11-28.

Reecho will publish a marketing homepage and privacy policy from
[`apps/web-gtm`](../../../apps/web-gtm) ahead of its first direct macOS release.
The user selected Railway for hosting. This changes the marketing site's
timing in [ADR 0003](0003-local-first-scope.md).

The production site is [reechovoice.com](https://reechovoice.com/). Cloudflare
is the registrar and DNS provider; Railway hosts the static export and release
downloads. See the [website deployment guide](../../../apps/web-gtm/README.md#railway).

Use a static Next.js export. The public website handles no dictation and
requires no account or service in the Reecho app. The browser demo uses a
fixed sentence. Link to the signed and notarized package when the direct
release is ready.

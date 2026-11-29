# ADR 0003: Local-only scope for the first release

Status: accepted, 2026-11-27. The website timing below was changed by
[ADR 0008](0008-direct-release-website.md). Extended by
[ADR 0009](0009-signed-app-updates.md) for optional update checks.

## Context

Accounts, a hosted sync service and a marketing site were considered for the
first release.

## Decision

The first release is self-contained: no account, no backend, no network calls
except model downloads. Sync starts with iCloud. Hosted sync, authentication and
the marketing site come later.

## Consequences

- No server deployment or auth provider is needed until Tier 3.
- Storage is written behind a protocol so sync can be added without a rewrite.

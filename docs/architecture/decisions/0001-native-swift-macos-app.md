# ADR 0001: Native Swift macOS app

Status: accepted, 2026-11-27

## Context

Reecho targets macOS first, must be lightweight, live in the menu bar, use
on-device speech models, and later sync through iCloud. Windows is not a
priority. The alternative considered was Tauri (Rust core with a web UI).

## Decision

Build the desktop app natively in Swift (SwiftUI with AppKit where needed) in
`apps/mac`, with logic in a Swift package.

## Consequences

- Direct access to Core ML speech runtimes, Accessibility, Core Audio and CloudKit without bridges.
- Lowest idle footprint.
- A future Windows app shares no UI code and little core code. Accepted.
- Builds and tests need macOS machines. The JavaScript monorepo scaffold (`turbo.json`, root `package.json`) is removed until a web app exists.

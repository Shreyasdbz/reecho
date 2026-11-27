# Reecho

Local, lightweight voice dictation for macOS. Hold a key, speak, and the text
appears at your cursor. Nothing leaves your Mac.

> Status: planning. No usable build yet.

## Goals

- Dictation that is fast, accurate and never loses your words.
- Runs entirely on-device; no account, no subscription for the core.
- Learns your vocabulary and corrections locally.
- A model pipeline you can see and change.
- AI note taking with a model you choose.

## Documentation

Start with [`docs/README.md`](docs/README.md). Work is tracked on the
[project board](https://github.com/users/Shreyasdbz/projects/10).

## Repository layout

| Path | Contents |
| --- | --- |
| `apps/mac` | macOS app (Swift) |
| `packages` | Swift packages: core logic and evals |
| `docs` | Research, product scope, architecture, decisions |
| `testing` | Shared fixtures, insertion matrix, persona evals |
| `infra` | Release and signing configuration |

## Contributing

See [`CONTRIBUTING.md`](CONTRIBUTING.md).

## Licence

[Apache-2.0](LICENSE)

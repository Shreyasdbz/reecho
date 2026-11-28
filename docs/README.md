# Reecho documentation

`docs/` holds project-level planning: research, product scope, architecture and
design decisions. Epic and task tracking lives on the
[Reecho GitHub board](https://github.com/users/Shreyasdbz/projects/10), not here.

| Path | Contents |
| --- | --- |
| `research/competitive-landscape.md` | Wispr Flow and its alternatives: how they work, where they fail, SWOT |
| `research/technical-findings.md` | Engineering lessons from existing dictation apps, with sources |
| `product/feature-set.md` | Target feature set and the core-out build order |
| `product/roadmap.md` | Current priorities, evidence for moving between tiers, and where decisions live |
| `product/macos-distribution.md` | Developer ID signing and release packaging for the website and GitHub |
| `architecture/overview.md` | System design, quality targets, testing strategy |
| `architecture/decisions/` | Decision records (ADRs) |
| `design/design-system.md` | Colour, type, spacing, elevation, motion, sound, haptics, icon; the tokens every view uses |
| `design/pill-motion-sound.md` | The recording pill: states, motion and sounds, and what was taken from Wispr Flow |
| `PRIVACY.md` | What Reecho stores, what it does not, and what leaves the Mac |

Rules for this directory:

- A document states its sources. Claims about other products link to where they were observed.
- Decisions are recorded as ADRs in `architecture/decisions/`, one decision per file, never edited after acceptance (superseded instead).
- Task-level detail belongs in GitHub issues.

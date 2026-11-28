# Eval corpus

`manifest.json` is the corpus. It is versioned (`version`, semantic); a report
names the version it was produced from. The audio is not in the repository:

```sh
scripts/fetch-corpus.py          # download what is missing, verify every SHA-256
scripts/fetch-corpus.py --check  # validate the manifest only, no network
```

Files land in `testing/corpus/audio`, which git ignores. A file whose size or
SHA-256 does not match the manifest is refused and not written.

## Format

- `sources`: where audio comes from, with `licence`, `licenceURL` and the
  `attribution` the licence asks for.
- `files`: one entry per downloaded file: `source`, `format`, `bytes`,
  `sha256`, and its location, which is a `url` (optionally a `byteRange`
  inside it) or a member of a `tar.gz` `archive` that is read as a stream.
- `recordings`: what is scored. Each has `audio` (how its samples are made
  from the files), `language`, `reference` (what was said; empty when there is
  no speech), `tags`, and optional `notes`.

`audio.kind` is one of `file` (optionally a clip by `start` and `duration`),
`mix` (speech plus a noise file at `snrDB`), `gain` (a file attenuated by
`gainDB`), `concatenate` (files joined with `gap` seconds of silence),
`silence` and `whiteNoise` (generated). Derived recordings are computed by
`CorpusAudio` in `packages/ReechoEvals`, so they are identical everywhere.

## Tags

| Tag | Recordings |
| --- | --- |
| `clean-read` | LibriSpeech test-clean, 12 speakers, one utterance of 8 to 12 s and one of 3 to 6 s each. |
| `accented` | VCTK: Northern Irish, Scottish, a French first-language speaker, Southern English and Canadian speakers. |
| `noisy` | Clean utterances mixed with kitchen, crowd and rain recordings at 10 and 0 dB signal-to-noise ratio. |
| `telephone-band` | Open Speech Repository Harvard sentence lists sampled at 8 kHz. |
| `long-form` | Consecutive LibriSpeech utterances of one chapter joined to more than a minute. |
| `technical-proper` | FLEURS English sentences dense in proper nouns and terms. |
| `numbers-dates` | FLEURS English sentences with numbers, years and quantities. |
| `non-english`, `lang-fr`, `lang-de`, `lang-es` | FLEURS French, German and Spanish, languages Parakeet TDT v3 supports. |
| `quiet` | Clean utterances attenuated by 25 and 40 dB, and FLEURS recordings made at a very low level. |
| `no-speech` | Digital silence, low white noise, keyboard typing, an empty room, a fan, solo guitar, a kitchen, rain. |

Not covered, and why: whispered speech (no recording was found under a licence
on the list below; `quiet` covers low level, not whispered phonation) and
far-field recordings (`telephone-band` covers the band-limited case only).

## Licences

A source is accepted only under CC BY, CC BY-SA, CC0, public domain, or terms
that allow use for testing with attribution (Open Speech Repository).
Non-commercial and no-derivatives licences are refused, because recordings
are clipped and mixed; `fetch-corpus.py --check` enforces the list. The
attribution for every source is in the manifest and is repeated in each
report. Nothing derived from share-alike audio is committed or distributed:
the repository holds transcripts and checksums, and the audio stays on the
machine that fetched it.

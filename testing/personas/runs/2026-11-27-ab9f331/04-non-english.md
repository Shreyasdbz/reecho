# Run: scenario 4, non-English

macOS stayed in English. Step 2 was run with
`es-10027710469591428283.wav` and "Language: System Language"; steps 3 to 5
were not run with Spanish selected.

| ID | Score | Evidence |
| --- | --- | --- |
| 4.1 | blocked | The system language was not changed, so whether setup is localised was not seen. In English it is five short steps (scenario 1). |
| 4.2 | pass | TextEdit received "Milenios atrás, un hombre llamado Aristarco comentó que el sistema solar giraba en torno al Sol." ([screenshot](15-spanish-dictation.jpg)); `app.log` 18:38:51 `inserted by accessibility (verified)`. |
| 4.3 | pass | "atrás" and "comentó" carry their accents; no word differs from the reference apart from the capitals of "Sistema Solar". The recording has no `ñ`. |
| 4.4 | pass | The English recording was transcribed in English with the same setting, in the same session (scenario 1, 1.8). |
| 4.5 | not run | Settings has "Language: System Language" as a pop-up ([screenshot](11-settings.jpg)). The pop-up was not opened in this run, so that it lists Spanish was not seen; its entries on the earlier build are in the [previous run](../2026-11-27-e15a488/04-non-english.md). |
| 4.6 | not run | Spanish was not selected explicitly. |
| 4.7 | not run | One sentence only: capital at the start, full stop at the end, nothing English-specific visible. Not enough to score. |
| 4.8 | not run | No number or date recording was dictated through the app; `numbers-dates` is measured on the corpus. |
| 4.9 | not run | Only step 2 was run; it inserted text. |

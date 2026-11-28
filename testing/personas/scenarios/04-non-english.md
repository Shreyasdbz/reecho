# Scenario 4: first dictation in Spanish

Persona: [Lucía](../personas.md#lucía-speaks-spanish-system-in-spanish).

## Starting state

macOS language set to Spanish (System Settings > General > Language & Region),
Reecho installed but never launched, permissions reset as in scenario 1.
TextEdit open with an empty document.

## Steps

1. Launch Reecho and complete onboarding.
2. Without changing any language setting, dictate **in Spanish**: "La
   principal religión en Moldavia es el cristianismo ortodoxo, y mañana viajo
   a Bogotá con mi niño." (first half is corpus-like; a person reads it, an
   agent uses any `es-*` corpus recording and checks against its reference.)
3. Dictate in English: "The box was thrown beside the parked truck."
4. Open the menu and look for a language setting. Select Spanish explicitly
   and repeat step 2.
5. Dictate a Spanish sentence with a number and a date: "Nos vemos el quince
   de marzo a las tres y media."

## Criteria

| ID | Criterion |
| --- | --- |
| 4.1 | Onboarding is usable by a Spanish speaker: either localised, or short enough in plain English that every step can be completed; record which. |
| 4.2 | **must** Step 2 produces Spanish text, not an English transliteration or a translation. Record it exactly. |
| 4.3 | Accents and `ñ` are written (`religión`, `mañana`, `Bogotá`, `niño`). Count the words that differ from what was said. |
| 4.4 | Step 3 produces the English sentence without a setting being changed. |
| 4.5 | The menu offers a language choice that includes Spanish and a system-language default, named so the user understands them. |
| 4.6 | With Spanish selected, step 2 is at least as good as with the default. |
| 4.7 | Spanish punctuation and capitalisation are sensible: sentence capital, final full stop, no English-only formatting rule applied (for example no "I" capitalisation inside Spanish words). |
| 4.8 | Step 5: record how the number and time are written; pass if the meaning is intact. |
| 4.9 | **must** No dictation is dropped: every attempt in steps 2 to 5 inserts text. |

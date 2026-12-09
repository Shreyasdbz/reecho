# Vocabulary eval: parakeet-tdt-v3

The Dictionary stage regression `pluralAndPossessiveAliasesCanShareAKey`
checks that `Versals` and `Versal’s` each resolve to their own alias, even
when the two spellings normalize to the same letters. It tests both entry
orders. The audio corpus results below were not remeasured for this change.

- Machine: Apple M4 Pro (Virtual), 12 cores, 16 GB, macOS 26.6.2 (25G83), Apple Swift version 6.4 (swiftlang-6.4.0.34.1 clang-2100.3.34.1)
- Command: `scripts/run-vocabulary-eval.sh --ctc-dir DIR`. Reecho commit 7d0b3ee, release build of `reecho-eval`, one pass, model already on disk.
- Corpus: synthesized speech, not recordings of people. 52 sentences (30 with dictionary terms: names, product names, jargon, acronyms; 22 distractors with ordinary words that sound like them) from `testing/corpus/vocabulary`, each spoken by six macOS `say` voices (Samantha en-US, Daniel en-GB, Karen en-AU, Moira en-IE, Rishi en-IN, Tessa en-ZA). Audio is not committed; `scripts/make-vocabulary-corpus.py` regenerates it.
- Some names are handed to the synthesizer in a respelling so that it pronounces them as a person would; the synthesizer's pronunciation of a rare name is still not a person's.
- The 7 sounds-like spellings in the dictionary were written from what the engine wrote for Samantha and Daniel. The other four voices are held out and reported separately.
- Distractors d21 ("tail scale") and d22 ("cube control") were added to show the known limit: two ordinary words that spell a term or a sounds-like spelling when joined are replaced.
- The CTC arm's model (FluidInference/parakeet-ctc-110m-coreml at accdafd8) was fetched by hand for this run; Reecho does not download or ship it (ADR 0007).
- Recordings: 312 (180 with dictionary terms, 132 distractors); 216 spoken terms

Hard-term recall is the share of spoken dictionary terms written exactly the dictionary's way (whole word, same capitalisation). A false flip is a dictionary term written where it was not spoken; the false-flip rate is the share of distractor recordings with at least one. WER is against references written the dictionary's way.

| Arm | Hard-term recall | False-flip rate | False flips, all recordings | WER | Median added time |
| --- | --- | --- | --- | --- | --- |
| No dictionary | 25.0% (54/216) | 0.0% (0/132) | 0 | 10.7% | n/a |
| Plain list | 75.0% (162/216) | 6.8% (9/132) | 9 | 5.9% | 0.23 ms |
| List + sounds-like | 86.6% (187/216) | 11.4% (15/132) | 15 | 5.1% | 0.25 ms |
| FluidAudio CTC rescoring (not shipped) | 76.9% (166/216) | 45.5% (60/132) | 63 | 6.6% | 151.23 ms |

- **No dictionary**: The default graph without a vocabulary stage.
- **Plain list**: The vocabulary stage with the 24 terms only, no sounds-like spellings.
- **List + sounds-like**: The vocabulary stage with the terms and the 7 sounds-like spellings of the corpus dictionary. This is what the app runs.
- **FluidAudio CTC rescoring (not shipped)**: FluidAudio 0.15.5 `VocabularyRescorer` with its default settings and the Parakeet CTC 110M model, on the raw Parakeet TDT transcript without edge trimming. Needs a second model of about 100 MB.

## Voices the sounds-like spellings were written from

| Arm | Hard-term recall | False-flip rate | False flips, all recordings | WER | Median added time |
| --- | --- | --- | --- | --- | --- |
| No dictionary | 25.0% (18/72) | 0.0% (0/44) | 0 | 10.2% | n/a |
| Plain list | 75.0% (54/72) | 4.5% (2/44) | 2 | 5.8% | n/a |
| List + sounds-like | 90.3% (65/72) | 9.1% (4/44) | 4 | 4.5% | n/a |
| FluidAudio CTC rescoring (not shipped) | 77.8% (56/72) | 45.5% (20/44) | 20 | 6.3% | n/a |

## Held-out voices: Karen, Moira, Rishi, Tessa

| Arm | Hard-term recall | False-flip rate | False flips, all recordings | WER | Median added time |
| --- | --- | --- | --- | --- | --- |
| No dictionary | 25.0% (36/144) | 0.0% (0/88) | 0 | 10.9% | n/a |
| Plain list | 75.0% (108/144) | 8.0% (7/88) | 7 | 6.0% | n/a |
| List + sounds-like | 84.7% (122/144) | 12.5% (11/88) | 11 | 5.4% | n/a |
| FluidAudio CTC rescoring (not shipped) | 76.4% (110/144) | 45.5% (40/88) | 43 | 6.7% | n/a |

## False flips: Plain list

- `d10-Karen.aiff` said “The database is on a super base of concrete.”, written “The database is on a Supabase of concrete.”
- `d10-Rishi.aiff` said “The database is on a super base of concrete.”, written “The database is on a Supabase of concrete.”
- `d10-Tessa.aiff` said “The database is on a super base of concrete.”, written “The database is on a Supabase of concrete.”
- `d21-Daniel.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Karen.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Moira.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Rishi.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Samantha.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Tessa.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”

## False flips: List + sounds-like

- `d10-Karen.aiff` said “The database is on a super base of concrete.”, written “The database is on a Supabase of concrete.”
- `d10-Rishi.aiff` said “The database is on a super base of concrete.”, written “The database is on a Supabase of concrete.”
- `d10-Tessa.aiff` said “The database is on a super base of concrete.”, written “The database is on a Supabase of concrete.”
- `d21-Daniel.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Karen.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Moira.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Rishi.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Samantha.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Tessa.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d22-Daniel.aiff` said “We turned the cube control knob slowly.”, written “We turned the kubectl knob slowly.”
- `d22-Karen.aiff` said “We turned the cube control knob slowly.”, written “We turned the kubectl knob slowly.”
- `d22-Moira.aiff` said “We turned the cube control knob slowly.”, written “We turned the kubectl knob slowly.”
- `d22-Rishi.aiff` said “We turned the cube control knob slowly.”, written “We turned the kubectl knob slowly.”
- `d22-Samantha.aiff` said “We turned the cube control knob slowly.”, written “We turned the kubectl knob slowly.”
- `d22-Tessa.aiff` said “We turned the cube control knob slowly.”, written “We turned the kubectl knob slowly.”

## False flips: FluidAudio CTC rescoring (not shipped)

- `d01-Daniel.aiff` said “She spoke in a whisper so nobody else could hear.”, written “She spoke in a Wispr so nobody else could hear.”
- `d01-Karen.aiff` said “She spoke in a whisper so nobody else could hear.”, written “She spoke in a Wispr so nobody else could hear.”
- `d01-Moira.aiff` said “She spoke in a whisper so nobody else could hear.”, written “She spoke in a Wispr so nobody else could hear.”
- `d01-Rishi.aiff` said “She spoke in a whisper so nobody else could hear.”, written “She spoke in a Wispr so nobody else could hear her.”
- `d01-Samantha.aiff` said “She spoke in a whisper so nobody else could hear.”, written “She spoke in a Wispr so nobody else could hear.”
- `d01-Tessa.aiff` said “She spoke in a whisper so nobody else could hear.”, written “She spoke in a Wispr so nobody else could hear.”
- `d03-Daniel.aiff` said “He shares the notes with the whole team.”, written “He Shreyas the notes with the whole team.”
- `d03-Moira.aiff` said “He shares the notes with the whole team.”, written “He Shreyas the notes with the whole team.”
- `d06-Daniel.aiff` said “The fish has a tail and each scale is silver.”, written “The fish has a tail and each Tailscale is silver.”
- `d06-Karen.aiff` said “The fish has a tail and each scale is silver.”, written “The fish has a tail and each Tailscale is silver.”
- `d06-Moira.aiff` said “The fish has a tail and each scale is silver.”, written “The fish has a tail and each Tailscale is silver.”
- `d06-Rishi.aiff` said “The fish has a tail and each scale is silver.”, written “The fish has a tail and each Tailscale is silver.”
- `d06-Samantha.aiff` said “The fish has a tail and each scale is silver.”, written “The fish has a tail and each Tailscale is silver.”
- `d06-Tessa.aiff` said “The fish has a tail and each scale is silver.”, written “The fish has a tail and each Tailscale is silver.”
- `d09-Daniel.aiff` said “He took an oath in front of the author.”, written “He took an OAuth in front of the author.”
- `d09-Karen.aiff` said “He took an oath in front of the author.”, written “He took an OAuth in front of the author.”
- `d09-Moira.aiff` said “He took an oath in front of the author.”, written “He took an OAuth in front of the author.”
- `d09-Rishi.aiff` said “He took an oath in front of the author.”, written “He took an OAuth in front of the author.”
- `d09-Samantha.aiff` said “He took an oath in front of the author.”, written “He took an OAuth in front of the author.”
- `d09-Tessa.aiff` said “He took an oath in front of the author.”, written “He took an OAuth in front of the author.”
- `d10-Daniel.aiff` said “The database is on a super base of concrete.”, written “The database is on a Supabase of concrete.”
- `d10-Karen.aiff` said “The database is on a super base of concrete.”, written “The database is on a Supabase of concrete.”
- `d10-Moira.aiff` said “The database is on a super base of concrete.”, written “The database is on a Supabase of concrete.”
- `d10-Rishi.aiff` said “The database is on a super base of concrete.”, written “The database is on a Supabase of concrete.”
- `d10-Samantha.aiff` said “The database is on a super base of concrete.”, written “The database is on a Supabase of concrete.”
- `d10-Tessa.aiff` said “The database is on a super base of concrete.”, written “The Supabase is on a Supabase of concrete.”
- `d11-Daniel.aiff` said “Please search for the dear old adder in the garden.”, written “Please search for the dear old ADR in the garden.”
- `d11-Karen.aiff` said “Please search for the dear old adder in the garden.”, written “Please search for the dear old ADR in the garden.”
- `d11-Moira.aiff` said “Please search for the dear old adder in the garden.”, written “Please search for the dear old ADR in the garden.”
- `d11-Rishi.aiff` said “Please search for the dear old adder in the garden.”, written “Please search for the dear old ADR in the garden.”
- `d11-Samantha.aiff` said “Please search for the dear old adder in the garden.”, written “Please search for the dear old ADR in the garden.”
- `d11-Tessa.aiff` said “Please search for the dear old adder in the garden.”, written “Please search for the dear old ADR in the garden.”
- `d12-Karen.aiff` said “The chiffon dress is on the shelf.”, written “The Siobhan dresses on the shelf.”
- `d12-Moira.aiff` said “The chiffon dress is on the shelf.”, written “The Siobhan dresses on the shelf.”
- `d12-Rishi.aiff` said “The chiffon dress is on the shelf.”, written “The Siobhan dress is on the shelf.”
- `d12-Samantha.aiff` said “The chiffon dress is on the shelf.”, written “With the Siobhan dresses on the shelf.”
- `d12-Tessa.aiff` said “The chiffon dress is on the shelf.”, written “The Siobhan dress is on the shelf.”
- `d13-Daniel.aiff` said “Cybernetics is the study of control systems.”, written “Kubernetes is the study of control systems.”
- `d13-Karen.aiff` said “Cybernetics is the study of control systems.”, written “Kubernetes is the study of control systems.”
- `d13-Moira.aiff` said “Cybernetics is the study of control systems.”, written “Kubernetes is the study of control systems.”
- `d13-Rishi.aiff` said “Cybernetics is the study of control systems.”, written “Kubernetes is the study of control systems.”
- `d13-Samantha.aiff` said “Cybernetics is the study of control systems.”, written “Kubernetes is the study of control systems.”
- `d13-Tessa.aiff` said “Cybernetics is the study of control systems.”, written “Kubernetes is the study of control systems.”
- `d14-Daniel.aiff` said “Draw a vector from the origin to the point.”, written “Draw a pgvector from the origin to the point.”
- `d14-Karen.aiff` said “Draw a vector from the origin to the point.”, written “Draw a pgvector from the origin to the point.”
- `d14-Moira.aiff` said “Draw a vector from the origin to the point.”, written “Draw a pgvector from the origin to the point.”
- `d14-Rishi.aiff` said “Draw a vector from the origin to the point.”, written “Draw a pgvector from the origin to the point.”
- `d14-Samantha.aiff` said “Draw a vector from the origin to the point.”, written “Draw a pgvector from the origin to the point.”
- `d14-Tessa.aiff` said “Draw a vector from the origin to the point.”, written “Draw a pgvector from the origin to the point.”
- `d21-Daniel.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Karen.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Moira.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Rishi.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Samantha.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d21-Tessa.aiff` said “Measure the tail scale and the fin length of the fish.”, written “Measure the Tailscale and the fin length of the fish.”
- `d22-Daniel.aiff` said “We turned the cube control knob slowly.”, written “We turned the kubectl slowly.”
- `d22-Karen.aiff` said “We turned the cube control knob slowly.”, written “We turned the kubectl slowly.”
- `d22-Moira.aiff` said “We turned the cube control knob slowly.”, written “We turned the kubectl slowly.”
- `d22-Rishi.aiff` said “We turned the cube control knob slowly.”, written “We turned the kubectl knob slowly.”
- `d22-Samantha.aiff` said “We turned the cube control knob slowly.”, written “We turned the kubectl knob slowly.”
- `h15-Karen.aiff` said “Check the latency graph in Grafana.”, written “Check the latency gRPC in Grafana.”
- `h29-Moira.aiff` said “Nguyen shared the Grafana dashboard.”, written “Nguyen shared the gRPC in a dashboard.”

## Transcripts

| Recording | Said | No dictionary | Plain list | List + sounds-like | FluidAudio CTC rescoring (not shipped) |
| --- | --- | --- | --- | --- | --- |
| d01-Daniel.aiff | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a Wispr so nobody else could hear. |
| d01-Karen.aiff | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a Wispr so nobody else could hear. |
| d01-Moira.aiff | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a Wispr so nobody else could hear. |
| d01-Rishi.aiff | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear her. | She spoke in a whisper so nobody else could hear her. | She spoke in a whisper so nobody else could hear her. | She spoke in a Wispr so nobody else could hear her. |
| d01-Samantha.aiff | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a Wispr so nobody else could hear. |
| d01-Tessa.aiff | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a whisper so nobody else could hear. | She spoke in a Wispr so nobody else could hear. |
| d02-Daniel.aiff | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. |
| d02-Karen.aiff | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. |
| d02-Moira.aiff | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. |
| d02-Rishi.aiff | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. |
| d02-Samantha.aiff | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. |
| d02-Tessa.aiff | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. | The sound will echo across the valley. |
| d03-Daniel.aiff | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. | He Shreyas the notes with the whole team. |
| d03-Karen.aiff | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. |
| d03-Moira.aiff | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. | He Shreyas the notes with the whole team. |
| d03-Rishi.aiff | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. |
| d03-Samantha.aiff | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. |
| d03-Tessa.aiff | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. | He shares the notes with the whole team. |
| d04-Daniel.aiff | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. |
| d04-Karen.aiff | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. |
| d04-Moira.aiff | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. |
| d04-Rishi.aiff | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. |
| d04-Samantha.aiff | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. |
| d04-Tessa.aiff | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. | That tool is very versatile and universal. |
| d05-Daniel.aiff | When will you win the next game? | When will you win the next game? | When will you win the next game? | When will you win the next game? | When will you win the next game? |
| d05-Karen.aiff | When will you win the next game? | When will you win the next game? | When will you win the next game? | When will you win the next game? | When will you win the next game? |
| d05-Moira.aiff | When will you win the next game? | When will you win the next game? | When will you win the next game? | When will you win the next game? | When will you win the next game? |
| d05-Rishi.aiff | When will you win the next game? | When will you win the next game? | When will you win the next game? | When will you win the next game? | When will you win the next game? |
| d05-Samantha.aiff | When will you win the next game? | When will you win the next game? | When will you win the next game? | When will you win the next game? | When will you win the next game? |
| d05-Tessa.aiff | When will you win the next game? | When will you win the next game? | When will you win the next game? | When will you win the next game? | When will you win the next game? |
| d06-Daniel.aiff | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each Tailscale is silver. |
| d06-Karen.aiff | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each Tailscale is silver. |
| d06-Moira.aiff | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each Tailscale is silver. |
| d06-Rishi.aiff | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each Tailscale is silver. |
| d06-Samantha.aiff | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each Tailscale is silver. |
| d06-Tessa.aiff | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each scale is silver. | The fish has a tail and each Tailscale is silver. |
| d07-Daniel.aiff | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. |
| d07-Karen.aiff | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. |
| d07-Moira.aiff | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. |
| d07-Rishi.aiff | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. |
| d07-Samantha.aiff | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. |
| d07-Tessa.aiff | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. | We want to transform the old platform. |
| d08-Daniel.aiff | They were here and we were there. | They were here and we were there. | They were here and we were there. | They were here and we were there. | They were here and we were there. |
| d08-Karen.aiff | They were here and we were there. | They were here and we were there. | They were here and we were there. | They were here and we were there. | They were here and we were there. |
| d08-Moira.aiff | They were here and we were there. | They were here and we were there. | They were here and we were there. | They were here and we were there. | They were here and we were there. |
| d08-Rishi.aiff | They were here and we were there. | They were here and we were there. | They were here and we were there. | They were here and we were there. | They were here and we were there. |
| d08-Samantha.aiff | They were here and we were there. | They were here and we were there. | They were here and we were there. | They were here and we were there. | They were here and we were there. |
| d08-Tessa.aiff | They were here and we were there. | They were here and we were there. | They were here and we were there. | They were here and we were there. | They were here and we were there. |
| d09-Daniel.aiff | He took an oath in front of the author. | He took an oath in front of the author. | He took an oath in front of the author. | He took an oath in front of the author. | He took an OAuth in front of the author. |
| d09-Karen.aiff | He took an oath in front of the author. | He took an oath in front of the author. | He took an oath in front of the author. | He took an oath in front of the author. | He took an OAuth in front of the author. |
| d09-Moira.aiff | He took an oath in front of the author. | He took an oath in front of the author. | He took an oath in front of the author. | He took an oath in front of the author. | He took an OAuth in front of the author. |
| d09-Rishi.aiff | He took an oath in front of the author. | He took an oath in front of the author. | He took an oath in front of the author. | He took an oath in front of the author. | He took an OAuth in front of the author. |
| d09-Samantha.aiff | He took an oath in front of the author. | He took an oath in front of the author. | He took an oath in front of the author. | He took an oath in front of the author. | He took an OAuth in front of the author. |
| d09-Tessa.aiff | He took an oath in front of the author. | He took an oath in front of the author. | He took an oath in front of the author. | He took an oath in front of the author. | He took an OAuth in front of the author. |
| d10-Daniel.aiff | The database is on a super base of concrete. | The database is on a super base of concrete. | The database is on a super base of concrete. | The database is on a super base of concrete. | The database is on a Supabase of concrete. |
| d10-Karen.aiff | The database is on a super base of concrete. | The database is on a superbase of concrete. | The database is on a Supabase of concrete. | The database is on a Supabase of concrete. | The database is on a Supabase of concrete. |
| d10-Moira.aiff | The database is on a super base of concrete. | The database is on a super base of concrete. | The database is on a super base of concrete. | The database is on a super base of concrete. | The database is on a Supabase of concrete. |
| d10-Rishi.aiff | The database is on a super base of concrete. | The database is on a superbase of concrete. | The database is on a Supabase of concrete. | The database is on a Supabase of concrete. | The database is on a Supabase of concrete. |
| d10-Samantha.aiff | The database is on a super base of concrete. | The database is on a super base of concrete. | The database is on a super base of concrete. | The database is on a super base of concrete. | The database is on a Supabase of concrete. |
| d10-Tessa.aiff | The database is on a super base of concrete. | The database is on a superbase of concrete. | The database is on a Supabase of concrete. | The database is on a Supabase of concrete. | The Supabase is on a Supabase of concrete. |
| d11-Daniel.aiff | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old ADR in the garden. |
| d11-Karen.aiff | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old ADR in the garden. |
| d11-Moira.aiff | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old ADR in the garden. |
| d11-Rishi.aiff | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old ADR in the garden. |
| d11-Samantha.aiff | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old ADR in the garden. |
| d11-Tessa.aiff | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old adder in the garden. | Please search for the dear old ADR in the garden. |
| d12-Daniel.aiff | The chiffon dress is on the shelf. | The shift on dresses on the shelf. | The shift on dresses on the shelf. | The shift on dresses on the shelf. | The shift on dresses on the shelf. |
| d12-Karen.aiff | The chiffon dress is on the shelf. | The chiffon dresses on the shelf. | The chiffon dresses on the shelf. | The chiffon dresses on the shelf. | The Siobhan dresses on the shelf. |
| d12-Moira.aiff | The chiffon dress is on the shelf. | The chiffon dresses on the shelf. | The chiffon dresses on the shelf. | The chiffon dresses on the shelf. | The Siobhan dresses on the shelf. |
| d12-Rishi.aiff | The chiffon dress is on the shelf. | The chiffon dress is on the shelf. | The chiffon dress is on the shelf. | The chiffon dress is on the shelf. | The Siobhan dress is on the shelf. |
| d12-Samantha.aiff | The chiffon dress is on the shelf. | With the chiffon dresses on the shelf. | With the chiffon dresses on the shelf. | With the chiffon dresses on the shelf. | With the Siobhan dresses on the shelf. |
| d12-Tessa.aiff | The chiffon dress is on the shelf. | The chiffon dress is on the shelf. | The chiffon dress is on the shelf. | The chiffon dress is on the shelf. | The Siobhan dress is on the shelf. |
| d13-Daniel.aiff | Cybernetics is the study of control systems. | Cybernetics is the study of control system. | Cybernetics is the study of control system. | Cybernetics is the study of control system. | Kubernetes is the study of control systems. |
| d13-Karen.aiff | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Kubernetes is the study of control systems. |
| d13-Moira.aiff | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Kubernetes is the study of control systems. |
| d13-Rishi.aiff | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Kubernetes is the study of control systems. |
| d13-Samantha.aiff | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Kubernetes is the study of control systems. |
| d13-Tessa.aiff | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Cybernetics is the study of control systems. | Kubernetes is the study of control systems. |
| d14-Daniel.aiff | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a pgvector from the origin to the point. |
| d14-Karen.aiff | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a pgvector from the origin to the point. |
| d14-Moira.aiff | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a pgvector from the origin to the point. |
| d14-Rishi.aiff | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a pgvector from the origin to the point. |
| d14-Samantha.aiff | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a pgvector from the origin to the point. |
| d14-Tessa.aiff | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a vector from the origin to the point. | Draw a pgvector from the origin to the point. |
| d15-Daniel.aiff | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. |
| d15-Karen.aiff | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. |
| d15-Moira.aiff | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. |
| d15-Rishi.aiff | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. |
| d15-Samantha.aiff | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. |
| d15-Tessa.aiff | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. | The graph shows a gradual fall in price. |
| d16-Daniel.aiff | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. |
| d16-Karen.aiff | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. |
| d16-Moira.aiff | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. |
| d16-Rishi.aiff | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. |
| d16-Samantha.aiff | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. |
| d16-Tessa.aiff | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. | The fluid moved through the audio cable housing. |
| d17-Daniel.aiff | Please schedule a meeting for tomorrow at ten. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. |
| d17-Karen.aiff | Please schedule a meeting for tomorrow at ten. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. |
| d17-Moira.aiff | Please schedule a meeting for tomorrow at ten. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. |
| d17-Rishi.aiff | Please schedule a meeting for tomorrow at ten. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. |
| d17-Samantha.aiff | Please schedule a meeting for tomorrow at ten. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. |
| d17-Tessa.aiff | Please schedule a meeting for tomorrow at ten. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. | Please schedule a meeting for tomorrow at 10. |
| d18-Daniel.aiff | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. |
| d18-Karen.aiff | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. |
| d18-Moira.aiff | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. |
| d18-Rishi.aiff | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. |
| d18-Samantha.aiff | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. |
| d18-Tessa.aiff | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. | I will send the report by the end of the day. |
| d19-Daniel.aiff | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. |
| d19-Karen.aiff | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. |
| d19-Moira.aiff | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. |
| d19-Rishi.aiff | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. |
| d19-Samantha.aiff | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. |
| d19-Tessa.aiff | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. | The quick brown fox jumps over the lazy dog. |
| d20-Daniel.aiff | Thanks for the update, I will take a look this afternoon. | Thanks for the update. I will take a look this afternoon. | Thanks for the update. I will take a look this afternoon. | Thanks for the update. I will take a look this afternoon. | Thanks for the update. I will take a look this afternoon. |
| d20-Karen.aiff | Thanks for the update, I will take a look this afternoon. | Thanks for the update, I will take a look this afternoon. | Thanks for the update, I will take a look this afternoon. | Thanks for the update, I will take a look this afternoon. | Thanks for the update, I will take a look this afternoon. |
| d20-Moira.aiff | Thanks for the update, I will take a look this afternoon. | Thanks for the update, I will take a look this afternoon. | Thanks for the update, I will take a look this afternoon. | Thanks for the update, I will take a look this afternoon. | Thanks for the update, I will take a look this afternoon. |
| d20-Rishi.aiff | Thanks for the update, I will take a look this afternoon. | Thanks for the update. I will take a look this afternoon. | Thanks for the update. I will take a look this afternoon. | Thanks for the update. I will take a look this afternoon. | Thanks for the update. I will take a look this afternoon. |
| d20-Samantha.aiff | Thanks for the update, I will take a look this afternoon. | Thanks for the update. I will take a look this afternoon. | Thanks for the update. I will take a look this afternoon. | Thanks for the update. I will take a look this afternoon. | Thanks for the update. I will take a look this afternoon. |
| d20-Tessa.aiff | Thanks for the update, I will take a look this afternoon. | Thanks for the update, I will take a look this afternoon. | Thanks for the update, I will take a look this afternoon. | Thanks for the update, I will take a look this afternoon. | Thanks for the update, I will take a look this afternoon. |
| d21-Daniel.aiff | Measure the tail scale and the fin length of the fish. | Measure the tail scale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. |
| d21-Karen.aiff | Measure the tail scale and the fin length of the fish. | Measure the tail scale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. |
| d21-Moira.aiff | Measure the tail scale and the fin length of the fish. | Measure the tail scale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. |
| d21-Rishi.aiff | Measure the tail scale and the fin length of the fish. | Measure the tail scale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. |
| d21-Samantha.aiff | Measure the tail scale and the fin length of the fish. | Measure the tail scale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. |
| d21-Tessa.aiff | Measure the tail scale and the fin length of the fish. | Measure the tail scale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. | Measure the Tailscale and the fin length of the fish. |
| d22-Daniel.aiff | We turned the cube control knob slowly. | We turned the cube control knob slowly. | We turned the cube control knob slowly. | We turned the kubectl knob slowly. | We turned the kubectl slowly. |
| d22-Karen.aiff | We turned the cube control knob slowly. | We turned the cube control knob slowly. | We turned the cube control knob slowly. | We turned the kubectl knob slowly. | We turned the kubectl slowly. |
| d22-Moira.aiff | We turned the cube control knob slowly. | We turned the cube control knob slowly. | We turned the cube control knob slowly. | We turned the kubectl knob slowly. | We turned the kubectl slowly. |
| d22-Rishi.aiff | We turned the cube control knob slowly. | We turned the cube control knob slowly. | We turned the cube control knob slowly. | We turned the kubectl knob slowly. | We turned the kubectl knob slowly. |
| d22-Samantha.aiff | We turned the cube control knob slowly. | We turned the cube control knob slowly. | We turned the cube control knob slowly. | We turned the kubectl knob slowly. | We turned the kubectl knob slowly. |
| d22-Tessa.aiff | We turned the cube control knob slowly. | We turned the cube control knob slowly. | We turned the cube control knob slowly. | We turned the kubectl knob slowly. | We turned the cube control knob slowly. |
| h01-Daniel.aiff | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. |
| h01-Karen.aiff | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. |
| h01-Moira.aiff | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. |
| h01-Rishi.aiff | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. |
| h01-Samantha.aiff | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. |
| h01-Tessa.aiff | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. | Please send the notes to Shreyas before lunch. |
| h02-Daniel.aiff | I asked Saoirse to review the pull request. | I asked Sir Sha to review the pull request. | I asked Sir Sha to review the pull request. | I asked Saoirse to review the pull request. | I asked Saoirse to review the pull request. |
| h02-Karen.aiff | I asked Saoirse to review the pull request. | I asked Zia Sha to review the pull request. | I asked Zia Sha to review the pull request. | I asked Zia Sha to review the pull request. | I asked Saoirse to review the pull request. |
| h02-Moira.aiff | I asked Saoirse to review the pull request. | I asked Seasha to review the pull request. | I asked Seasha to review the pull request. | I asked Seasha to review the pull request. | I asked Saoirse to review the pull request. |
| h02-Rishi.aiff | I asked Saoirse to review the pull request. | I asked Sia to review the pull request. | I asked Sia to review the pull request. | I asked Sia to review the pull request. | I asked Sia to review the pull request. |
| h02-Samantha.aiff | I asked Saoirse to review the pull request. | I asked Seersha to review the pull request. | I asked Seersha to review the pull request. | I asked Saoirse to review the pull request. | I asked Saoirse to review the pull request. |
| h02-Tessa.aiff | I asked Saoirse to review the pull request. | I asked Seersha to review the pull request. | I asked Seersha to review the pull request. | I asked Saoirse to review the pull request. | I asked Saoirse to review the pull request. |
| h03-Daniel.aiff | Siobhan will join the call at three. | Shivon will join the call at three. | Shivon will join the call at three. | Siobhan will join the call at three. | Siobhan will join the call at three. |
| h03-Karen.aiff | Siobhan will join the call at three. | Shivon will join the call at 3. | Shivon will join the call at 3. | Siobhan will join the call at 3. | Siobhan will join the call at 3. |
| h03-Moira.aiff | Siobhan will join the call at three. | Shivon will join the call at three. | Shivon will join the call at three. | Siobhan will join the call at three. | Siobhan will join the call at three. |
| h03-Rishi.aiff | Siobhan will join the call at three. | Shivan will join the call at three. | Shivan will join the call at three. | Siobhan will join the call at three. | Siobhan will join the call at three. |
| h03-Samantha.aiff | Siobhan will join the call at three. | Shivon will join the call at 3. | Shivon will join the call at 3. | Siobhan will join the call at 3. | Siobhan will join the call at 3. |
| h03-Tessa.aiff | Siobhan will join the call at three. | Chivan will join the call at 3. | Chivan will join the call at 3. | Siobhan will join the call at 3. | Siobhan will join the call at 3. |
| h04-Daniel.aiff | Forward the invoice to Mister Nguyen today. | Forward the invoice to Mr. Wynn today. | Forward the invoice to Mr. Wynn today. | Forward the invoice to Mr. Nguyen today. | Forward the invoice to Mr. Nguyen today. |
| h04-Karen.aiff | Forward the invoice to Mister Nguyen today. | Forward the invoice to Mr. Nyn today. | Forward the invoice to Mr. Nyn today. | Forward the invoice to Mr. Nyn today. | Forward the invoice to Mr. Nyn today. |
| h04-Moira.aiff | Forward the invoice to Mister Nguyen today. | Forward the invoice to Mr. Nguyen today. | Forward the invoice to Mr. Nguyen today. | Forward the invoice to Mr. Nguyen today. | Forward the invoice to Mr. Nguyen today. |
| h04-Rishi.aiff | Forward the invoice to Mister Nguyen today. | Forward the invoice to Mr Nguyen today. | Forward the invoice to Mr Nguyen today. | Forward the invoice to Mr Nguyen today. | Forward the invoice to Mr Nguyen today. |
| h04-Samantha.aiff | Forward the invoice to Mister Nguyen today. | Forward the invoice to Mr. Nguyen today. | Forward the invoice to Mr. Nguyen today. | Forward the invoice to Mr. Nguyen today. | Forward the invoice to Mr. Nguyen today. |
| h04-Tessa.aiff | Forward the invoice to Mister Nguyen today. | Forward the invoice to Mr. Nguyen today. | Forward the invoice to Mr. Nguyen today. | Forward the invoice to Mr. Nguyen today. | Forward the invoice to Mr. Nguyen today. |
| h05-Daniel.aiff | Krzysztof fixed the build last night. | Shishtoff fixed the build last night. | Shishtoff fixed the build last night. | Krzysztof fixed the build last night. | Krzysztof fixed the build last night. |
| h05-Karen.aiff | Krzysztof fixed the build last night. | Shishtoff fixed the build last night. | Shishtoff fixed the build last night. | Krzysztof fixed the build last night. | Krzysztof fixed the build last night. |
| h05-Moira.aiff | Krzysztof fixed the build last night. | Shishtaw fixed the build last night. | Shishtaw fixed the build last night. | Shishtaw fixed the build last night. | Krzysztof fixed the build last night. |
| h05-Rishi.aiff | Krzysztof fixed the build last night. | Shishtoff fixed the build last night. | Shishtoff fixed the build last night. | Krzysztof fixed the build last night. | Krzysztof fixed the build last night. |
| h05-Samantha.aiff | Krzysztof fixed the build last night. | Xisztoff fixed the build last night. | Xisztoff fixed the build last night. | Xisztoff fixed the build last night. | Krzysztof fixed the build last night. |
| h05-Tessa.aiff | Krzysztof fixed the build last night. | Krzysztof fixed the build last night. | Krzysztof fixed the build last night. | Krzysztof fixed the build last night. | Krzysztof fixed the build last night. |
| h06-Daniel.aiff | I dictated this message with Reecho. | I dictated this message with re-echo. | I dictated this message with Reecho. | I dictated this message with Reecho. | I dictated this message with Reecho. |
| h06-Karen.aiff | I dictated this message with Reecho. | I dictated this message with re-echo. | I dictated this message with Reecho. | I dictated this message with Reecho. | I dictated this message with Reecho. |
| h06-Moira.aiff | I dictated this message with Reecho. | I dictated this message with re-echo. | I dictated this message with Reecho. | I dictated this message with Reecho. | I dictated this message with Reecho. |
| h06-Rishi.aiff | I dictated this message with Reecho. | I dictated this message with re-echo. | I dictated this message with Reecho. | I dictated this message with Reecho. | I dictated this message with Reecho. |
| h06-Samantha.aiff | I dictated this message with Reecho. | I dictated this message with re-echo. | I dictated this message with Reecho. | I dictated this message with Reecho. | I dictated this message with Reecho. |
| h06-Tessa.aiff | I dictated this message with Reecho. | I dictated this message with re-echo. | I dictated this message with Reecho. | I dictated this message with Reecho. | I dictated this message with Reecho. |
| h07-Daniel.aiff | Run kubectl get pods to see what is running. | Run cube control get pods to see what is running. | Run cube control get pods to see what is running. | Run kubectl get pods to see what is running. | Run kubectl get pods to see what is running. |
| h07-Karen.aiff | Run kubectl get pods to see what is running. | Run cube control get pods to see what is running. | Run cube control get pods to see what is running. | Run kubectl get pods to see what is running. | Run kubectl get pods to see what is running. |
| h07-Moira.aiff | Run kubectl get pods to see what is running. | Run cube control get pods to see what is running. | Run cube control get pods to see what is running. | Run kubectl get pods to see what is running. | Run kubectl get pods to see what is running. |
| h07-Rishi.aiff | Run kubectl get pods to see what is running. | Run cube control get pods to see what is running. | Run cube control get pods to see what is running. | Run kubectl get pods to see what is running. | Run kubectl get pods to see what is running. |
| h07-Samantha.aiff | Run kubectl get pods to see what is running. | Run cube control get pods to see what is running. | Run cube control get pods to see what is running. | Run kubectl get pods to see what is running. | Run kubectl get pods to see what is running. |
| h07-Tessa.aiff | Run kubectl get pods to see what is running. | Run cube control get pods to see what is running. | Run cube control get pods to see what is running. | Run kubectl get pods to see what is running. | Run kubectl get pods to see what is running. |
| h08-Daniel.aiff | We store the history in PostgreSQL. | We store the history in Postgres QL. | We store the history in PostgreSQL. | We store the history in PostgreSQL. | We store the history in PostgreSQL. |
| h08-Karen.aiff | We store the history in PostgreSQL. | We store the history in PostgresQL. | We store the history in PostgreSQL. | We store the history in PostgreSQL. | We store the history in PostgresQL. |
| h08-Moira.aiff | We store the history in PostgreSQL. | We store the history in PostgresQL. | We store the history in PostgreSQL. | We store the history in PostgreSQL. | We store the history in PostgresQL. |
| h08-Rishi.aiff | We store the history in PostgreSQL. | We store the history in PostgresQL. | We store the history in PostgreSQL. | We store the history in PostgreSQL. | We store the history in PostgresQL. |
| h08-Samantha.aiff | We store the history in PostgreSQL. | We store the history in PostgresQL. | We store the history in PostgreSQL. | We store the history in PostgreSQL. | We store the history in PostgresQL. |
| h08-Tessa.aiff | We store the history in PostgreSQL. | We store the history in Postgres QL. | We store the history in PostgreSQL. | We store the history in PostgreSQL. | We store the history in PostgreSQL. |
| h09-Daniel.aiff | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. |
| h09-Karen.aiff | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. |
| h09-Moira.aiff | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. |
| h09-Rishi.aiff | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. |
| h09-Samantha.aiff | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. |
| h09-Tessa.aiff | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. | The service runs on Kubernetes in production. |
| h10-Daniel.aiff | The engine is loaded through FluidAudio. | The engine is loaded through fluid audio. | The engine is loaded through FluidAudio. | The engine is loaded through FluidAudio. | The engine is loaded through FluidAudio. |
| h10-Karen.aiff | The engine is loaded through FluidAudio. | The engine is loaded through fluid audio. | The engine is loaded through FluidAudio. | The engine is loaded through FluidAudio. | The engine is loaded through FluidAudio. |
| h10-Moira.aiff | The engine is loaded through FluidAudio. | The engine is loaded through fluid audio. | The engine is loaded through FluidAudio. | The engine is loaded through FluidAudio. | The engine is loaded through FluidAudio. |
| h10-Rishi.aiff | The engine is loaded through FluidAudio. | The engine is loaded through fluid audio. | The engine is loaded through FluidAudio. | The engine is loaded through FluidAudio. | The engine is loaded through FluidAudio. |
| h10-Samantha.aiff | The engine is loaded through FluidAudio. | The engine is loaded through fluid audio. | The engine is loaded through FluidAudio. | The engine is loaded through FluidAudio. | The engine is loaded through FluidAudio. |
| h10-Tessa.aiff | The engine is loaded through FluidAudio. | The engine is loaded through fluid audio. | The engine is loaded through FluidAudio. | The engine is loaded through FluidAudio. | The engine is loaded through FluidAudio. |
| h11-Daniel.aiff | Connect to the server over Tailscale first. | Connect to the server over tailscale first. | Connect to the server over Tailscale first. | Connect to the server over Tailscale first. | Connect to the server over tailscale first. |
| h11-Karen.aiff | Connect to the server over Tailscale first. | Connect to the server over tailscale first. | Connect to the server over Tailscale first. | Connect to the server over Tailscale first. | Connect to the server over tailscale first. |
| h11-Moira.aiff | Connect to the server over Tailscale first. | Connect to the server over tailscale first. | Connect to the server over Tailscale first. | Connect to the server over Tailscale first. | Connect to the server over tailscale first. |
| h11-Rishi.aiff | Connect to the server over Tailscale first. | Connect to the server over tailscale first. | Connect to the server over Tailscale first. | Connect to the server over Tailscale first. | Connect to the server over tailscale first. |
| h11-Samantha.aiff | Connect to the server over Tailscale first. | Connect to the server over tailscale first. | Connect to the server over Tailscale first. | Connect to the server over Tailscale first. | Connect to the server over tailscale first. |
| h11-Tessa.aiff | Connect to the server over Tailscale first. | Connect to the server over tailscale first. | Connect to the server over Tailscale first. | Connect to the server over Tailscale first. | Connect to the server over tailscale first. |
| h12-Daniel.aiff | The login is handled by Supabase. | The login is handled by Superbase. | The login is handled by Supabase. | The login is handled by Supabase. | The login is handled by Supabase. |
| h12-Karen.aiff | The login is handled by Supabase. | The login is handled by Superbase. | The login is handled by Supabase. | The login is handled by Supabase. | The login is handled by Supabase. |
| h12-Moira.aiff | The login is handled by Supabase. | The login is handled by Superbase. | The login is handled by Supabase. | The login is handled by Supabase. | The login is handled by Supabase. |
| h12-Rishi.aiff | The login is handled by Supabase. | The login is handled by Superbase. | The login is handled by Supabase. | The login is handled by Supabase. | The login is handled by Supabase. |
| h12-Samantha.aiff | The login is handled by Supabase. | The login is handled by Superbase. | The login is handled by Supabase. | The login is handled by Supabase. | The login is handled by Supabase. |
| h12-Tessa.aiff | The login is handled by Supabase. | The login is handled by Superbase. | The login is handled by Supabase. | The login is handled by Supabase. | The login is handled by Supabase. |
| h13-Daniel.aiff | Deploy the preview to Vercel when you are done. | Deploy the preview to Versal when you are done. | Deploy the preview to Vercel when you are done. | Deploy the preview to Vercel when you are done. | Deploy the preview to Vercel when you are done. |
| h13-Karen.aiff | Deploy the preview to Vercel when you are done. | Deploy the preview to Versal when you are done. | Deploy the preview to Vercel when you are done. | Deploy the preview to Vercel when you are done. | Deploy the preview to Vercel when you are done. |
| h13-Moira.aiff | Deploy the preview to Vercel when you are done. | Deploy the preview to vessel when you are done. | Deploy the preview to vessel when you are done. | Deploy the preview to vessel when you are done. | Deploy the preview to Vercel when you are done. |
| h13-Rishi.aiff | Deploy the preview to Vercel when you are done. | Deploy the preview to Versal when you are done. | Deploy the preview to Vercel when you are done. | Deploy the preview to Vercel when you are done. | Deploy the preview to Vercel when you are done. |
| h13-Samantha.aiff | Deploy the preview to Vercel when you are done. | Deploy the preview to Versal when you are done. | Deploy the preview to Vercel when you are done. | Deploy the preview to Vercel when you are done. | Deploy the preview to Vercel when you are done. |
| h13-Tessa.aiff | Deploy the preview to Vercel when you are done. | Deploy the preview to Versal when you are done. | Deploy the preview to Vercel when you are done. | Deploy the preview to Vercel when you are done. | Deploy the preview to Vercel when you are done. |
| h14-Daniel.aiff | The embeddings live in pgvector. | The embeddings live in PG vector. | The embeddings live in pgvector. | The embeddings live in pgvector. | The embeddings live in Pgvector. |
| h14-Karen.aiff | The embeddings live in pgvector. | The embeddings live in PG vector. | The embeddings live in pgvector. | The embeddings live in pgvector. | The embeddings live in Pgvector. |
| h14-Moira.aiff | The embeddings live in pgvector. | The embeddings live in PG vector. | The embeddings live in pgvector. | The embeddings live in pgvector. | The embeddings live in Pgvector. |
| h14-Rishi.aiff | The embeddings live in pgvector. | The embeddings live in PG vector. | The embeddings live in pgvector. | The embeddings live in pgvector. | The embeddings live in Pgvector. |
| h14-Samantha.aiff | The embeddings live in pgvector. | The embeddings live in PG vector. | The embeddings live in pgvector. | The embeddings live in pgvector. | The embeddings live in Pgvector. |
| h14-Tessa.aiff | The embeddings live in pgvector. | The embeddings live in PG vector. | The embeddings live in pgvector. | The embeddings live in pgvector. | The embeddings live in Pgvector. |
| h15-Daniel.aiff | Check the latency graph in Grafana. | Check the latency graph in Grafina. | Check the latency graph in Grafana. | Check the latency graph in Grafana. | Check the latency graph in Grafana. |
| h15-Karen.aiff | Check the latency graph in Grafana. | Check the latency graph in Grafina. | Check the latency graph in Grafana. | Check the latency graph in Grafana. | Check the latency gRPC in Grafana. |
| h15-Moira.aiff | Check the latency graph in Grafana. | Check the latency graph in graphina. | Check the latency graph in Grafana. | Check the latency graph in Grafana. | Check the latency graph in Grafana. |
| h15-Rishi.aiff | Check the latency graph in Grafana. | Check the latency graph in Grafana. | Check the latency graph in Grafana. | Check the latency graph in Grafana. | Check the latency graph in Grafana. |
| h15-Samantha.aiff | Check the latency graph in Grafana. | Check the latency graph in graphina. | Check the latency graph in Grafana. | Check the latency graph in Grafana. | Check the latency graph in Grafana. |
| h15-Tessa.aiff | Check the latency graph in Grafana. | Check the latency graph in Graphena. | Check the latency graph in Grafana. | Check the latency graph in Grafana. | Check the latency graph in Grafana. |
| h16-Daniel.aiff | The network is described in Terraform. | The network is described in terraform. | The network is described in Terraform. | The network is described in Terraform. | The network is described in terraform. |
| h16-Karen.aiff | The network is described in Terraform. | The network is described in terraform. | The network is described in Terraform. | The network is described in Terraform. | The network is described in terraform. |
| h16-Moira.aiff | The network is described in Terraform. | The network is described in terraform. | The network is described in Terraform. | The network is described in Terraform. | The network is described in terraform. |
| h16-Rishi.aiff | The network is described in Terraform. | The network is described in terraform. | The network is described in Terraform. | The network is described in Terraform. | The network is described in terraform. |
| h16-Samantha.aiff | The network is described in Terraform. | The network is described in terraform. | The network is described in Terraform. | The network is described in Terraform. | The network is described in terraform. |
| h16-Tessa.aiff | The network is described in Terraform. | The network is described in terraform. | The network is described in Terraform. | The network is described in Terraform. | The network is described in terraform. |
| h17-Daniel.aiff | Many people compare it with Wispr. | Many people compare it with Whisper. | Many people compare it with Whisper. | Many people compare it with Whisper. | Many people compare it with Wispr. |
| h17-Karen.aiff | Many people compare it with Wispr. | Many people compare it with Whisper. | Many people compare it with Whisper. | Many people compare it with Whisper. | Many people compare it with Wispr. |
| h17-Moira.aiff | Many people compare it with Wispr. | Many people compare it with whisper. | Many people compare it with whisper. | Many people compare it with whisper. | Many people compare it with Wispr. |
| h17-Rishi.aiff | Many people compare it with Wispr. | Many people compare it with Whisper. | Many people compare it with Whisper. | Many people compare it with Whisper. | Many people compare it with Wispr. |
| h17-Samantha.aiff | Many people compare it with Wispr. | Many people compare it with Whisper. | Many people compare it with Whisper. | Many people compare it with Whisper. | Many people compare it with Wispr. |
| h17-Tessa.aiff | Many people compare it with Wispr. | Many people compare it with whisper. | Many people compare it with whisper. | Many people compare it with whisper. | Many people compare it with Wispr. |
| h18-Daniel.aiff | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. |
| h18-Karen.aiff | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. |
| h18-Moira.aiff | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. |
| h18-Rishi.aiff | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. |
| h18-Samantha.aiff | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. |
| h18-Tessa.aiff | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. | Write an ADR before adding a network call. |
| h19-Daniel.aiff | The dictionary is kept in SQLite. | The dictionary is kept in SQ Light. | The dictionary is kept in SQLite. | The dictionary is kept in SQLite. | The dictionary is kept in SQLite. |
| h19-Karen.aiff | The dictionary is kept in SQLite. | The dictionary is kept in SQ Lite. | The dictionary is kept in SQLite. | The dictionary is kept in SQLite. | The dictionary is kept in SQLite. |
| h19-Moira.aiff | The dictionary is kept in SQLite. | The dictionary is kept in SQ Light. | The dictionary is kept in SQLite. | The dictionary is kept in SQLite. | The dictionary is kept in SQLite. |
| h19-Rishi.aiff | The dictionary is kept in SQLite. | The dictionary is kept in SQ Lite. | The dictionary is kept in SQLite. | The dictionary is kept in SQLite. | The dictionary is kept in SQLite. |
| h19-Samantha.aiff | The dictionary is kept in SQLite. | The dictionary is kept in SQ Light. | The dictionary is kept in SQLite. | The dictionary is kept in SQLite. | The dictionary is kept in SQLite. |
| h19-Tessa.aiff | The dictionary is kept in SQLite. | The dictionary is kept in SQ Lite. | The dictionary is kept in SQLite. | The dictionary is kept in SQLite. | The dictionary is kept in SQLite. |
| h20-Daniel.aiff | The app signs in with OAuth. | The app signs in with Oath. | The app signs in with Oath. | The app signs in with Oath. | The app signs in with OAuth. |
| h20-Karen.aiff | The app signs in with OAuth. | The app signs in with the auth. | The app signs in with the OAuth. | The app signs in with the OAuth. | The app signs in with the OAuth. |
| h20-Moira.aiff | The app signs in with OAuth. | The app signs in with OAuth. | The app signs in with OAuth. | The app signs in with OAuth. | The app signs in with OAuth. |
| h20-Rishi.aiff | The app signs in with OAuth. | The app signs in with OH. | The app signs in with OH. | The app signs in with OH. | The app signs in with OH. |
| h20-Samantha.aiff | The app signs in with OAuth. | The app signs in with OAuth. | The app signs in with OAuth. | The app signs in with OAuth. | The app signs in with OAuth. |
| h20-Tessa.aiff | The app signs in with OAuth. | The Yap signs in with Orth. | The Yap signs in with Orth. | The Yap signs in with Orth. | The Yap signs in with OAuth. |
| h21-Daniel.aiff | The two services talk over gRPC. | The two services talk over GRPC. | The two services talk over gRPC. | The two services talk over gRPC. | The two services talk over GRPC. |
| h21-Karen.aiff | The two services talk over gRPC. | The two services talk over GRPC. | The two services talk over gRPC. | The two services talk over gRPC. | The two services talk over GRPC. |
| h21-Moira.aiff | The two services talk over gRPC. | The two services talk over GRPC. | The two services talk over gRPC. | The two services talk over gRPC. | The two services talk over GRPC. |
| h21-Rishi.aiff | The two services talk over gRPC. | The two services talk over GRPC. | The two services talk over gRPC. | The two services talk over gRPC. | The two services talk over GRPC. |
| h21-Samantha.aiff | The two services talk over gRPC. | The two services talk over GRPC. | The two services talk over gRPC. | The two services talk over gRPC. | The two services talk over GRPC. |
| h21-Tessa.aiff | The two services talk over gRPC. | The two services talk over GRPC. | The two services talk over gRPC. | The two services talk over gRPC. | The two services talk over GRPC. |
| h22-Daniel.aiff | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. |
| h22-Karen.aiff | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. |
| h22-Moira.aiff | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. |
| h22-Rishi.aiff | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. |
| h22-Samantha.aiff | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. |
| h22-Tessa.aiff | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. | The WER went down after the change. |
| h23-Daniel.aiff | The model was trained by Anthropic. | The model was trained by anthropic. | The model was trained by Anthropic. | The model was trained by Anthropic. | The model was trained by anthropic. |
| h23-Karen.aiff | The model was trained by Anthropic. | The model was trained by Anthropic. | The model was trained by Anthropic. | The model was trained by Anthropic. | The model was trained by Anthropic. |
| h23-Moira.aiff | The model was trained by Anthropic. | The model was trained by Anthropic. | The model was trained by Anthropic. | The model was trained by Anthropic. | The model was trained by Anthropic. |
| h23-Rishi.aiff | The model was trained by Anthropic. | The model was trained by Anthropic. | The model was trained by Anthropic. | The model was trained by Anthropic. | The model was trained by Anthropic. |
| h23-Samantha.aiff | The model was trained by Anthropic. | The model was trained by Anthropic. | The model was trained by Anthropic. | The model was trained by Anthropic. | The model was trained by Anthropic. |
| h23-Tessa.aiff | The model was trained by Anthropic. | The model was trained by anthropic. | The model was trained by Anthropic. | The model was trained by Anthropic. | The model was trained by anthropic. |
| h24-Daniel.aiff | Ask Anjali Deshpande for the budget. | Ask Anjali Deshpande for the budget. | Ask Anjali Deshpande for the budget. | Ask Anjali Deshpande for the budget. | Ask Anjali Deshpande for the budget. |
| h24-Karen.aiff | Ask Anjali Deshpande for the budget. | Ask Angeli Desh Pandey for the budget. | Ask Angeli Deshpande for the budget. | Ask Angeli Deshpande for the budget. | Ask Angeli Deshpande for the budget. |
| h24-Moira.aiff | Ask Anjali Deshpande for the budget. | Ask Angeli Deshpunda for the budget. | Ask Angeli Deshpande for the budget. | Ask Angeli Deshpande for the budget. | Ask Angeli Deshpande for the budget. |
| h24-Rishi.aiff | Ask Anjali Deshpande for the budget. | Ask Anjali Desh Pande for the budget. | Ask Anjali Deshpande for the budget. | Ask Anjali Deshpande for the budget. | Ask Anjali Deshpande for the budget. |
| h24-Samantha.aiff | Ask Anjali Deshpande for the budget. | Ask Angeli Deshpende for the budget. | Ask Angeli Deshpande for the budget. | Ask Angeli Deshpande for the budget. | Ask Angeli Deshpande for the budget. |
| h24-Tessa.aiff | Ask Anjali Deshpande for the budget. | Ask Anjali Deshpande for the budget. | Ask Anjali Deshpande for the budget. | Ask Anjali Deshpande for the budget. | Ask Anjali Deshpande for the budget. |
| h25-Daniel.aiff | Shreyas moved the site to Vercel. | Shreas moved the site to Versal. | Shreyas moved the site to Vercel. | Shreyas moved the site to Vercel. | Shreyas moved the site to Vercel. |
| h25-Karen.aiff | Shreyas moved the site to Vercel. | Shreyus moved the site to Versal. | Shreyas moved the site to Vercel. | Shreyas moved the site to Vercel. | Shreyas moved the site to Vercel. |
| h25-Moira.aiff | Shreyas moved the site to Vercel. | Shreas moved the site to vessel. | Shreyas moved the site to vessel. | Shreyas moved the site to vessel. | Shreyas moved the site to Vercel. |
| h25-Rishi.aiff | Shreyas moved the site to Vercel. | Sheas moved the side to Versal. | Sheas moved the side to Vercel. | Sheas moved the side to Vercel. | Shreyas moved the side to Vercel. |
| h25-Samantha.aiff | Shreyas moved the site to Vercel. | Shreyas moved the side to Versal. | Shreyas moved the side to Vercel. | Shreyas moved the side to Vercel. | Shreyas moved the side to Vercel. |
| h25-Tessa.aiff | Shreyas moved the site to Vercel. | Shreyas moved the site to Versal. | Shreyas moved the site to Vercel. | Shreyas moved the site to Vercel. | Shreyas moved the site to Vercel. |
| h26-Daniel.aiff | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. |
| h26-Karen.aiff | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. |
| h26-Moira.aiff | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. |
| h26-Rishi.aiff | We manage Kubernetes with Terraform. | We manage Kubernetes with teleform. | We manage Kubernetes with teleform. | We manage Kubernetes with teleform. | We manage Kubernetes with Terraform. |
| h26-Samantha.aiff | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. |
| h26-Tessa.aiff | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. | We manage Kubernetes with Terraform. |
| h27-Daniel.aiff | Supabase is built on PostgreSQL. | Superbase is built on PostgresQL. | Supabase is built on PostgreSQL. | Supabase is built on PostgreSQL. | Supabase is built on PostgresQL. |
| h27-Karen.aiff | Supabase is built on PostgreSQL. | Superbases built on PostgresQL. | Supabase built on PostgreSQL. | Supabase built on PostgreSQL. | Supabase built on PostgresQL. |
| h27-Moira.aiff | Supabase is built on PostgreSQL. | Superbase is built on PostgresQL. | Supabase is built on PostgreSQL. | Supabase is built on PostgreSQL. | Supabase is built on PostgresQL. |
| h27-Rishi.aiff | Supabase is built on PostgreSQL. | Superbase is built on PostgresQL. | Supabase is built on PostgreSQL. | Supabase is built on PostgreSQL. | Supabase is built on PostgresQL. |
| h27-Samantha.aiff | Supabase is built on PostgreSQL. | Superbases built on PostgresQL. | Supabase built on PostgreSQL. | Supabase built on PostgreSQL. | Supabase built on PostgresQL. |
| h27-Tessa.aiff | Supabase is built on PostgreSQL. | Superbase is built on PostgresQL. | Supabase is built on PostgreSQL. | Supabase is built on PostgreSQL. | Supabase is built on PostgresQL. |
| h28-Daniel.aiff | Reecho keeps its history in SQLite. | Rie Echo keeps its history in SQ Light. | Reecho keeps its history in SQLite. | Reecho keeps its history in SQLite. | Reecho keeps its history in SQLite. |
| h28-Karen.aiff | Reecho keeps its history in SQLite. | Rie Echo keeps its history in SQ Light. | Reecho keeps its history in SQLite. | Reecho keeps its history in SQLite. | Reecho keeps its history in SQLite. |
| h28-Moira.aiff | Reecho keeps its history in SQLite. | Re-Echo keeps its history in SQ Light. | Reecho keeps its history in SQLite. | Reecho keeps its history in SQLite. | Reecho keeps its history in SQLite. |
| h28-Rishi.aiff | Reecho keeps its history in SQLite. | Re-Echo keeps its history in SQ Light. | Reecho keeps its history in SQLite. | Reecho keeps its history in SQLite. | Reecho keeps its history in SQLite. |
| h28-Samantha.aiff | Reecho keeps its history in SQLite. | Rie Echo keeps its history in SQ Light. | Reecho keeps its history in SQLite. | Reecho keeps its history in SQLite. | Reecho keeps its history in SQLite. |
| h28-Tessa.aiff | Reecho keeps its history in SQLite. | Re-Echo keeps its history in SQ Light. | Reecho keeps its history in SQLite. | Reecho keeps its history in SQLite. | Reecho keeps its history in SQLite. |
| h29-Daniel.aiff | Nguyen shared the Grafana dashboard. | Wynne shared the graph in a dashboard. | Wynne shared the graph in a dashboard. | Nguyen shared the graph in a dashboard. | Nguyen shared the graph in a dashboard. |
| h29-Karen.aiff | Nguyen shared the Grafana dashboard. | Nguyen shared the graph and a dashboard. | Nguyen shared the graph and a dashboard. | Nguyen shared the graph and a dashboard. | Nguyen shared the graph and a dashboard. |
| h29-Moira.aiff | Nguyen shared the Grafana dashboard. | Nguyen shared the graph in a dashboard. | Nguyen shared the graph in a dashboard. | Nguyen shared the graph in a dashboard. | Nguyen shared the gRPC in a dashboard. |
| h29-Rishi.aiff | Nguyen shared the Grafana dashboard. | Win shared the graph on a dashboard. | Win shared the graph on a dashboard. | Win shared the graph on a dashboard. | Win shared the graph on a dashboard. |
| h29-Samantha.aiff | Nguyen shared the Grafana dashboard. | Wynne shared the graph in a dashboard. | Wynne shared the graph in a dashboard. | Nguyen shared the graph in a dashboard. | Nguyen shared the graph in a dashboard. |
| h29-Tessa.aiff | Nguyen shared the Grafana dashboard. | Wynn shared the graph in a dashboard. | Wynn shared the graph in a dashboard. | Nguyen shared the graph in a dashboard. | Nguyen shared the graph in a dashboard. |
| h30-Daniel.aiff | Saoirse set up Tailscale on the laptop. | Cisha set up tailscale on the laptop. | Cisha set up Tailscale on the laptop. | Cisha set up Tailscale on the laptop. | Cisha set up tailscale on the laptop. |
| h30-Karen.aiff | Saoirse set up Tailscale on the laptop. | Seersha setup tail scale on the laptop. | Seersha setup Tailscale on the laptop. | Saoirse setup Tailscale on the laptop. | Saoirse setup Tailscale on the laptop. |
| h30-Moira.aiff | Saoirse set up Tailscale on the laptop. | See a shut up tail scale on the laptop. | See a shut up Tailscale on the laptop. | See a shut up Tailscale on the laptop. | See a shut up Tailscale on the laptop. |
| h30-Rishi.aiff | Saoirse set up Tailscale on the laptop. | Sersha set up tail scale on the lap atop. | Sersha set up Tailscale on the lap atop. | Saoirse set up Tailscale on the lap atop. | Saoirse set up Tailscale on the lap atop. |
| h30-Samantha.aiff | Saoirse set up Tailscale on the laptop. | Searsha set up Tailscale on the laptop. | Searsha set up Tailscale on the laptop. | Saoirse set up Tailscale on the laptop. | Saoirse set up Tailscale on the laptop. |
| h30-Tessa.aiff | Saoirse set up Tailscale on the laptop. | See a shit up tail scale on the laptop. | See a shit up Tailscale on the laptop. | See a shit up Tailscale on the laptop. | See a shit up Tailscale on the laptop. |

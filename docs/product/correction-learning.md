# Review dictation corrections

After fixing a misspelling, copy the corrected dictation. In **History**, open
that dictation’s actions and choose **Review Correction…**. Paste the corrected
text, review the two spellings, and choose **Add to Dictionary** if the change
should apply to future dictations. Edit or remove it from Dictionary at any time.

If the spelling already belongs to a rule, the sheet names that rule and shows
what the reviewed spelling writes before and after **Replace**. Other spellings
keep their results. If replacing it would change another rule’s results, edit
the spelling directly in Dictionary instead.

Reecho does not watch you type or read the destination app for this feature.
It compares only the original dictation and the text you provide. The edit is
not copied into History. A saved word follows your Dictionary storage choice,
including library sync if you enabled it.

The suggestion covers one similar-sounding spelling change using the English
lexicon. It skips ordinary source words, changes to more than one word, and
additions and deletions. Use **Add Word to Dictionary…** for cases this review
doesn’t recognize.

## Design

[Wispr Flow](https://docs.wisprflow.ai/articles/4052411709-teach-flow-your-words-with-the-dictionary)
supports reviewing recurring misspellings; [Superwhisper](https://superwhisper.com/docs/get-started/interface-vocabulary)
keeps replacements explicit. [Raycast](https://manual.raycast.com/ai/dictation)
puts reuse actions in Dictation History. Reecho puts review where the original
text is already available and requires explicit confirmation before learning.

Verify with “We’re moving the site to Versal tomorrow.” Paste the same sentence
with “Vercel,” review the suggestion, and confirm it. The History text should
remain unchanged. A rewrite or punctuation-only edit should offer no suggestion.

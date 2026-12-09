# Draft Notes fixture evaluation

The prototype uses the existing verified Qwen model and runtime to select
numbered transcript sentences. The guard drops anything other than a known
sentence reference, then copies the canonical sentence. It cannot attach a
model-written owner or deadline. It can still select the wrong sentence or
label a discussion or decision as an action item.

On the arm64 macOS VM, run:

```sh
swift run --package-path packages/ReechoParakeet reecho-eval draft-notes
```

The fixtures contain invented meeting text and cover explicit assignments,
unassigned action items, unrelated names and dates, and a declined assignment.
The eval checks for the annotated useful note, the exact expected action-item
list, and whether the action items include annotated unrelated names or dates
or text not present in the transcript. Latency includes loading the model,
inference and guarding, but not model file verification or speech recognition.
This is a four-fixture Qwen run, not an Apple Foundation Models or long-meeting
evaluation.

| Metric | Result |
| --- | ---: |
| Useful note present | 2/4 |
| Expected action-item list | 3/4 |
| Unsupported action items | 1 |
| Annotated unsupported owners / deadlines | 0 / 0 |
| Action items containing non-transcript text | 0 |
| Latency p50 / p95 / max | 12,313.145 / 17,043.617 / 17,753.686 ms |

One result kept “Good morning.” instead of the launch decision. Another
classified a decision as an action item and put the actual assignment in
the notes. This does not justify a Studio control. Keep this as an eval;
no generation UI, save behavior, or changes to Assistant Access are included.

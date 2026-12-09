# Tier 0 release evaluation

Use this protocol for [the Tier 0 exit assessment](https://github.com/Shreyasdbz/reecho/issues/34).
The targets and two-machine requirement are set in the
[architecture overview](../docs/architecture/overview.md#quality-targets-for-tier-0)
and [feature set](../docs/product/feature-set.md#tier-0-dictation-core).

The [single-VM follow-up](tier0-vm-follow-up.md) is diagnostic evidence, not
release sign-off.

## Run on each Apple Silicon Mac

Record the release candidate commit, Mac model, chip, macOS build, corpus
version, comparison engine and model, and target app versions. Keep the
candidate and corpus fixed across both machines. Use a quiet machine and
dedicated test documents. Use only synthetic or licensed test speech and
text in any retained evidence.

1. Run the [full corpus eval and comparison](README.md). Retain the report
   with corpus accuracy, warm and cold pipeline latency, silence, and idle
   CPU and memory. A run with `--skip-app` leaves app idle results unmeasured.
2. Use physical key input with the release candidate for the
   [developer persona](personas/scenarios/02-developer.md) shortcut change and
   the [permission recovery persona](personas/scenarios/03-permission-denied.md).
   Record whether the new key works without restarting and whether dictation
   resumes after Accessibility is restored.
3. Run the [insertion matrix](insertion-matrix/README.md). Record each eligible
   default-chain attempt once, including failures. Mark an attempt delivered
   only when the expected text appears once in the intended field. Record
   whether undelivered text remains recoverable. Use separate rows for
   forced-strategy diagnostics and expected refusals in secure or non-text
   controls. An unobserved or skipped cell stays unmeasured.
4. Measure warm 10-second dictations through the live app. Use synchronized
   audio and video evidence to timestamp the end of speech and the first
   frame with the complete text in the target. Record the release time and
   measurement resolution alongside each trial. Summarize the observed
   successful durations with p50, p95, and sample count. List unsuccessful
   trials alongside the sample and account for them in delivery.

## Record the verdict

For each machine, report the run metadata and evidence paths. For delivery,
show attempted, delivered, undelivered but recoverable, and lost counts.
Report expected refusals separately. For each quality target, cite the
measured value or the missing evidence and mark the verdict met, missed,
or unmeasured. Record individual insertion rows with target, sample, result,
recoverability on failure, and evidence. Link the run from the issue.

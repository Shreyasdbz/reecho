# Dictation Pipeline settings verification

The scripted graph test `dictationReportsSkippedStagesWithoutChangingTheDefaultGraph`
uses the production dictation graph and a deterministic speech engine. It
checks that required stages stay enabled, the optional stages report as
skipped when disabled, and a default graph still formats the same input.
It does not measure word error rate, live microphone latency, or insertion.

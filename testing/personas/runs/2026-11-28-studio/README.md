# Studio and library persona run

Apple M5 Pro, macOS 27.2.1. The native Debug app used an isolated Application
Support folder and invented, synthesized audio supplied through its debug
audio input. Recognition and playback used the installed local models and
native audio player.

| Scenario | Observed result |
| --- | --- |
| Open Studio, choose Record Memo, stop and save | The recording appeared in the library. Parakeet transcribed “Bring the blue notebook to the library on Tuesday.” Playback exposed the Stop Playback control. |
| Interrupt a recording | The Studio harness recovered a private draft after a forced quit. Finishing it published the original audio and transcribed “Pack the blue notebook for Tuesday.” |
| Cancel transcription, retry, then delete | The harness retained the audio after cancellation. Retry produced the transcript. Canceling the delete confirmation retained the memo. Confirming removed it. |
| Open a shared library with two independent preferences | Two native library and dictionary controllers exchanged an invented word and an edit through the live file presenter. Disabling dictionary sync restored the original device dictionary. A newly published memo triggered refresh in the other instance. |
| Change the active recognizer in Models | Switched Balanced → Fast and verified Fast was active after quitting and reopening the app. Switched to Accurate, recorded the same fixture in Studio, and read the exact same sentence from the newly saved transcript. Switched back to Balanced and observed the ready status. |

The [Studio screenshot](../../../../docs/images/voice-memo-studio.webp) is from this run.

The opt-in iCloud Drive test waited for Apple to acknowledge upload, evicted
the synthetic test file, confirmed its cloud-only state, and restored identical
bytes through the app’s download path. Dictionary additions and deletions also
propagated between independent local clients on this Mac.

The speech fixture exercises the path downstream of microphone input.
A physical microphone and delivery between two physical Macs remain separate
[release checks](https://github.com/Shreyasdbz/reecho/issues/85).

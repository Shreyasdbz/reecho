# ADR 0017. Local Studio screen recordings

Proposed for the first video memo slice in [#83](https://github.com/Shreyasdbz/reecho/issues/83).

## Decision

On macOS 15 or later, the system sharing picker chooses one display or window for a Studio screen recording. Reecho captures that video and the microphone, not system audio. Recording uses the existing Studio indicator and stops if sharing ends. Camera and burned-in captions are out of scope.

Screen recordings are available in **On This Mac** only. The normal Studio document contains a `recording.mov` with video and microphone audio, and an optional `screenRecording` marker in `memo.json`. Older manifests without that marker remain audio-only. The private draft directory and published package retain the existing owner-only policy. Deleting the recording deletes the package, including its video.

The movie is written locally with movie fragments so completed fragments can still be opened after an unexpected interruption. On normal stop or quit, finish writing before releasing the writer. A local low-space threshold stops capture before the volume fills. If publication fails, keep the draft for playback or retry; if transcription fails, keep the movie independently of its transcript.

Extract microphone audio locally into the normal Studio audio input and reuse bounded transcription, existing passages, and SRT/WebVTT export. Playback renders timed captions separately from the movie. Assistant Access continues to expose only the transcript of an explicitly shared recording, never a movie, microphone track, path, or camera source. Do not add application network requests.

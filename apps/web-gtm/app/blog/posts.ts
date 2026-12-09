// Published posts in reverse chronological order. Slugs are permanent once linked.
export interface Post {
  slug: string;
  title: string;
  date: string;
  summary: string;
  paragraphs: string[];
  release?: string;
  image?: { src: string; alt: string; width: number; height: number };
}

export const posts: Post[] = [
  {
    slug: "reusable-dictation-and-studio-captions",
    title: "Say less. Keep more of what you record.",
    date: "2026-12-09", // Provisional; set to the publication day before deploying.
    summary: "Reecho 0.6.0 adds spoken snippets, formatting by app, and timed caption export for Studio.",
    paragraphs: [
      "Save a signature, reply, or recurring block of text in Dictionary → Spoken Snippets. In a separate dictation, say “Insert snippet” and its name. To use the same snippets on another Mac, turn on Sync spoken snippets in Settings → Storage. Create the sync folder on the first Mac and join that folder on the others. Sync is off by default; turning it off keeps your snippets on the Mac.",
      "Use App Formatting to decide how dictation should look in a particular app or field. Dictation Pipeline shows what runs, and Review Correction in History lets you check a proposed spelling change before adding it to Dictionary. When Reecho can locate the focused field reliably, it can show processing there instead of in the floating pill.",
      "Studio can record a display or window and microphone audio on macOS 15 or later (beta). Correct a speaker on one passage, export timed captions as SRT or WebVTT, or make a separate screen recording video with captions burned in. None of those exports changes the original.",
      "To listen instead of reading, choose Read Aloud on a Studio transcript or summary. It uses a voice already installed on your Mac and yields to VoiceOver. Studio also makes it easier to import audio, pin saved recordings, and copy text from a recording row.",
    ],
    release: "0.6.0",
    image: { src: "/interface/snippet-sync-setup-0.6.0.webp", alt: "Reecho Storage settings showing Create Sync Folder and Join Existing Folder for spoken snippets.", width: 778, height: 558 },
  },
  {
    slug: "pin-studio-recordings",
    title: "Keep important recordings at the top",
    date: "2026-11-30",
    summary: "Reecho 0.5.2 brings pinned recordings, swipe actions, and a native macOS sidebar to Studio.",
    paragraphs: [
      "Pin a saved memo or meeting to keep it in a Pinned section at the top of Studio. Pins live with the recording, so they follow the library when it syncs. Search and filters apply to both sections, and each section uses your chosen sort order.",
      "Swipe right to pin or unpin a recording, or left to reveal Delete. Reecho asks before deleting. You can also right-click to pin, rename, share the transcript, or delete. Find Pin Recording or Unpin Recording in the Studio menu or ⌘K when a recording is selected in the list.",
      "The sidebar now uses the Mac’s standard row selection and spacing. While you record, a small indicator at the right edge lets you return to the note or hover for Pause and Stop. Turn it off in Settings → General → Studio, or choose Meeting overlay if you want a floating bar with more detail.",
    ],
    release: "0.5.2",
    image: { src: "/interface/studio-library-0.5.2.webp", alt: "Reecho’s native sidebar and Studio with a pinned meeting above the rest of the recordings.", width: 780, height: 560 },
  },
  {
    slug: "studio-summaries-and-shortcuts",
    title: "Skim your recordings in Studio",
    date: "2026-11-30",
    summary: "Reecho 0.5.1 adds summaries in their own words, new ways to browse saved recordings, and keyboard shortcuts for Memo and Meeting.",
    paragraphs: [
      "Sometimes you want the gist of a recording before you decide whether to play it back. Studio now writes a short, generated paragraph about what came up and any explicit decisions or next steps. The original transcript and notes stay as they were. Check the transcript for important details, and use Generate Summary to replace an older excerpt-based summary.",
      "The Recordings list uses saved summaries as subtitles and falls back to the transcript opening. Use the menu next to Recordings to sort by newest, oldest, longest or title, or narrow the list to memos, meetings or recordings with a summary. Studio remembers your choices.",
      "With the Reecho window active, press ⇧⌘N for Start Memo or ⌥⌘N for Start Meeting. Find these commands in the Studio menu and ⌘K. Your global hotkeys take precedence if they overlap.",
      "Summaries run on your Mac. Studio prefers Apple Intelligence on macOS 26 or later when ready. On Apple silicon, you can choose to download the Qwen model in Models → Studio Summaries when Apple’s model isn’t ready. Reecho never downloads it automatically.",
    ],
    release: "0.5.1",
    image: { src: "/interface/studio-library-0.5.1.webp", alt: "Studio showing summary subtitles in the library and a short generated recap above the unchanged transcript.", width: 780, height: 560 },
  },
  {
    slug: "read-along-in-studio",
    title: "A new Studio for memos and meetings",
    date: "2026-11-30",
    summary: "Reecho 0.5.0 makes recording easier to start, keeps the controls close, and adds on-device summaries for memos and meetings.",
    paragraphs: [
      "Open Studio and choose Memo or Meeting from the empty library or the toolbar above saved recordings. Keep browsing the library, History or Dictionary while you record: the bar at the bottom stays with you, with the timer, live input level, Pause and Stop & Save. It switches to icons if the window is narrow.",
      "With your speech model ready, choose Live Transcript to read along. The preview is provisional. Stop & Save keeps the audio and transcribes the full recording on your Mac. Studio adjusts levels for new recordings; for calls, it adjusts the microphone and call app separately before mixing them.",
      "Studio can summarize a new transcript when a summary model is ready. For a saved recording, choose Generate Summary. The summary quotes transcript passages in one short paragraph and stays separate from the transcript and notes.",
      "Summaries run on your Mac. Studio prefers Apple Intelligence on macOS 26 or later when ready. If Apple’s model isn’t ready on an Apple silicon Mac, you can choose to download the 1.12 GB Qwen model in Models → Studio Summaries. Reecho never downloads it automatically. Turn off Automatic summaries in General to generate only on demand.",
      "Search or filter History to find a dictation, then copy it, re-insert it, or add a word to Dictionary. Dictionary also searches sounds-like spellings and replacements. Command–K jumps to a page or starts a recording; use Find a Setting in General to search for an individual control.",
      "An optional tour after setup gives you a quick look at dictation, History and Studio. The idle menu bar offers Start Memo, Start Meeting, Open Reecho and Quit Reecho. The smaller dictation pill shows distinct listening, processing and completion states. For meetings, you can opt in to a floating overlay in General to keep recording controls visible over other apps.",
      "Turn on Stream dictation text in General to insert eligible single- or multi-line dictation in short bursts in supported TextEdit documents and Stickies notes. One Undo removes the whole insertion. Other apps keep their usual insertion behavior.",
    ],
    release: "0.5.0",
    image: { src: "/interface/recording-from-history-0.5.0.webp", alt: "History in Reecho with the Studio recording bar showing elapsed time, input level, Live Transcript, Pause and Stop & Save.", width: 1050, height: 690 },
  },
  {
    slug: "name-meeting-speakers",
    title: "Give a meeting speaker a name",
    date: "2026-11-29",
    summary: "Replace “Speaker 2” with a name in Studio. Shared transcripts use the same name in Claude and ChatGPT.",
    paragraphs: [
      "In Notes & Speakers, open Speaker estimates. Click a turn to hear the voice, then choose Rename Speaker and enter a name. The name belongs to that recording. Clear it to go back to the number.",
      "Studio now compares voices across the whole recording. If an older meeting gave one person several numbers, choose Recheck Speakers before naming anyone. Quick replies and people speaking at once can still be hard to separate.",
      "When you share a meeting, your assistant can read the names and use them on passages Studio could attribute. If you use the private ChatGPT plugin, replace its helper with the copy from this update and reinstall the plugin.",
    ],
    release: "0.4.3",
    image: { src: "/blog/name-meeting-speakers.webp", alt: "Studio’s Speaker estimates for Trail map review. Maya and Jules appear beside their turns, below the Rename Speaker menu.", width: 1560, height: 1120 },
  },
  {
    slug: "separate-mic-and-headphones",
    title: "Use a separate microphone for a call",
    date: "2026-11-28",
    summary: "Reecho 0.4.2 fixes recordings that could leave out your voice when the call played on another device.",
    paragraphs: [
      "A Safari call could play through one output while your microphone used another. Studio recorded the other side, but your own voice could be missing from playback. In 0.4.2 Studio opens the selected microphone directly.",
      "Choose your input in macOS Sound settings before recording. In Studio, turn on Include audio from a call app and choose the app where you’re taking the call. If you change microphones mid-call, Studio saves the recording. Start another to use the new input.",
    ],
    release: "0.4.2",
    image: { src: "/blog/record-a-headphone-call.webp", alt: "Studio’s Record a meeting sheet with Include audio from a call app selected.", width: 1533, height: 1094 },
  },
  {
    slug: "record-a-headphone-call",
    title: "Record both sides of a headphone call",
    date: "2026-11-28",
    summary: "Studio can now record your microphone and the app playing the call. Headphones can stay plugged in.",
    paragraphs: [
      "Update to Reecho 0.4.2 or later before recording. Version 0.4.1 could omit your microphone when the call played through another device.",
      "Let everyone on the call know you’re recording. In Studio, choose Record Meeting and turn on Include audio from a call app. Select the call app in the macOS picker. If your call is in a browser, pause any other tabs playing audio.",
      "Choose Stop & Save when you’re done. Play back either side of the conversation from the same recording. You can use this on macOS 15 or later. On macOS 14, import a saved call recording or record people in the room.",
      "To read a transcript from Claude Desktop or a private ChatGPT Desktop plugin, open Library Options and choose Assistant Access. Each client has its own key. Revoke it there when you’re done.",
    ],
    release: "0.4.1",
    image: { src: "/blog/record-a-headphone-call.webp", alt: "Studio’s Record a meeting sheet with Include audio from a call app selected and the Choose App & Record button.", width: 1533, height: 1094 },
  },
  {
    slug: "meetings-in-studio-beta",
    title: "When a voice memo becomes a meeting",
    date: "2026-11-28",
    summary: "The Studio beta keeps conversations beside your voice memos. Play a passage back to hear who said it.",
    paragraphs: [
      "Choose Record Meeting in Studio to record people in the room, or import a call recording. If it’s on your Mac calendar, pick the event to use its title.",
      "You can also start with Record Memo. Turn on Detect Speakers in New Memos in Library Options and Studio will mark a memo as a meeting when it hears two distinct voices. If it guesses wrong, choose Mark as Voice Memo. The audio stays where it was.",
      "Play a recording to follow the highlighted passage. Speaker numbers are estimates for that recording. Click a turn in Notes & Speakers to listen for yourself.",
      "Meetings is labeled beta in Studio. Download Reecho 0.4.0 or choose Check for Updates in the app.",
    ],
    release: "0.4.0",
    image: { src: "/blog/studio-meetings-beta.webp", alt: "A meeting in Studio with two speaker labels and the current passage highlighted above the playback controls.", width: 1400, height: 1005 },
  },
  {
    slug: "voice-memos-on-mac",
    title: "A place to keep your voice memos",
    date: "2026-11-28",
    summary: "Reecho 0.3.0 adds Studio. Record a thought, then come back to the audio and transcript together.",
    paragraphs: [
      "Dictation puts words wherever your cursor is. Sometimes you just want to get a thought down before you’ve decided where it belongs. Open Studio from the Reecho window and choose Record Memo.",
      "Stop & Save keeps the recording while Reecho transcribes it on your Mac. Select the memo to listen again, scrub back to a phrase, or copy the text. If you stop transcription halfway, you can still play the original audio.",
      "Memos start out on your Mac. Open Storage to choose an iCloud Drive library or a folder of your own. Switching libraries leaves earlier recordings where you made them.",
    ],
    release: "0.3.0",
    image: { src: "/blog/studio-0.3.0.webp", alt: "Three voice memos in Studio. The selected recording has a play button, a scrubber and its transcript.", width: 1400, height: 1005 },
  },
  {
    slug: "clear-and-tinted-icon",
    title: "A clearer waveform in the Dock",
    date: "2026-11-28",
    summary: "A small icon change in Reecho 0.2.1 makes the waveform easier to see in Clear and Tinted appearances.",
    paragraphs: [
      "In Clear and Tinted appearances, the waveform could get lost against the icon background. We adjusted it so you can still pick out Reecho in the Dock. The icon follows your Mac’s appearance setting.",
    ],
    release: "0.2.1",
  },
];

export function postPath(post: Post) {
  return `/blog/${post.slug}/`;
}

export function displayDate(date: string) {
  return new Intl.DateTimeFormat("en-US", { dateStyle: "long", timeZone: "UTC" }).format(new Date(date));
}

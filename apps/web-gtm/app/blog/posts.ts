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
    slug: "meetings-in-studio-beta",
    title: "When a voice memo becomes a meeting",
    date: "2026-11-28",
    summary: "The Studio beta keeps conversations beside your voice memos. Play a passage back to hear who said it.",
    paragraphs: [
      "Choose Record Meeting in Studio to record people in the room, or import a call recording. If it’s on your Mac calendar, pick the event to use its title.",
      "You can also start with Record Memo. Turn on Detect Speakers in New Memos in Library Options and Studio will mark a memo as a meeting when it hears two distinct voices. If it guesses wrong, choose Mark as Voice Memo. The audio stays where it was.",
      "Play a recording to follow the highlighted passage. Speaker numbers are estimates for that recording. Click a turn in Notes & Speakers to listen for yourself.",
      "The beta is a separate download on GitHub. The regular Mac download and in-app updater still offer 0.3.0.",
    ],
    release: "0.4.0-beta.1",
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

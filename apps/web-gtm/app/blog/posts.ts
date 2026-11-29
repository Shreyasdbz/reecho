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

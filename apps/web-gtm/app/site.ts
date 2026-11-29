// Public addresses and page-specific metadata shared by crawlers and link previews.
import { posts, postPath } from "./blog/posts";
import type { Metadata } from "next";

export const origin = "https://reecho-production.up.railway.app";
export const repository = "https://github.com/Shreyasdbz/reecho";
export const product = "Reecho — Offline voice dictation for Mac";
export const description = "Dictate into your Mac apps with a keyboard shortcut. Reecho transcribes speech on-device, works offline after setup, and types at your cursor.";
export const shareImage = "/reecho-dictation-card.png";
export const pages = ["/", "/guide/", "/privacy/", "/blog/", ...posts.map(postPath)] as const;

export function pageMetadata(path: typeof pages[number], title: string, description: string): Metadata {
  const url = new URL(path, origin).href;
  const image = {
    url: new URL(shareImage, origin).href, width: 1200, height: 630,
    alt: "Reecho. Offline dictation for Mac, with its pink speech waveform.",
  };
  return {
    title, description, alternates: { canonical: url },
    openGraph: { title, description, url, siteName: "Reecho", type: "website", images: [image] },
    twitter: { card: "summary_large_image", title, description, images: [image] },
  };
}

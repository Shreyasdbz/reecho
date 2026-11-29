// Public addresses and page-specific metadata shared by crawlers and link previews.
import { posts, postPath } from "./blog/posts";
import type { Metadata } from "next";

export const origin = "https://reecho-production.up.railway.app";
export const repository = "https://github.com/Shreyasdbz/reecho";
export const product = "Reecho — Offline dictation and voice memos for Mac";
export const description = "Dictate into Mac apps or save voice memos with transcripts in Studio. Choose an on-device speech model and keep your memo library on your Mac or in iCloud Drive.";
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

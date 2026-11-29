// List the canonical HTML routes included in the static export.
import type { MetadataRoute } from "next";
import { origin, pages } from "./site";

export const dynamic = "force-static";
export default function sitemap(): MetadataRoute.Sitemap {
  return pages.map(path => ({ url: new URL(path, origin).href }));
}

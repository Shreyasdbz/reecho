// Point crawlers to the public pages and keep release archives out of the crawl.
import type { MetadataRoute } from "next";
import { origin } from "./site";

export const dynamic = "force-static";
export default function robots(): MetadataRoute.Robots {
  return {
    rules: { userAgent: "*", allow: "/", disallow: ["/downloads/"] },
    sitemap: new URL("/sitemap.xml", origin).href,
  };
}

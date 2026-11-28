// Defines site metadata and loads the local typefaces and styles.
import type { Metadata } from "next";
import type { ReactNode } from "react";
import "@fontsource-variable/manrope";
import "@fontsource/instrument-serif/400.css";
import "@fontsource/instrument-serif/400-italic.css";
import "./styles.css";

const description = "Reecho is on-device dictation for macOS. Hold a key, speak, and put words at the cursor in the app you’re using.";

export const metadata: Metadata = {
  title: { default: "Reecho — On-device dictation for Mac", template: "%s · Reecho" },
  description,
  icons: { icon: "/reecho-icon.png" },
  openGraph: { title: "Reecho — On-device dictation for Mac", description, siteName: "Reecho", type: "website" },
  twitter: { card: "summary", title: "Reecho — On-device dictation for Mac", description },
  other: { "page-type": "software", "site-kind": "software" },
};

export default function Layout({ children }: { children: ReactNode }) {
  return <html lang="en" data-type="software"><body>{children}</body></html>;
}

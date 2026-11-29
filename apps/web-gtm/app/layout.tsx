// Loads the static site's typography, icon and URL base.
import type { Metadata } from "next";
import type { ReactNode } from "react";
import { origin } from "./site";
import "./styles.css";

export const metadata: Metadata = {
  metadataBase: new URL(origin),
  icons: { icon: "/reecho-icon.png", apple: "/reecho-icon.png" },
};

export default function Layout({ children }: { children: ReactNode }) {
  return <html lang="en" data-type="software"><body>{children}</body></html>;
}

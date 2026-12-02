import type { Metadata, Viewport } from "next";
import { Funnel_Display, Funnel_Sans } from "next/font/google";
import { MotionProvider } from "@/components/MotionProvider";
import { GLAZE } from "@/lib/glaze";
import { APP_NAME, PROMISE, PROMISE_LINE, SITE_URL } from "@/lib/site";
import "./globals.css";

// Glaze's two families, as in the iPhone app. Downloaded at build time and
// served from the site itself, so visitors' browsers never contact Google.
// Each is one variable file per subset, covering every weight the site uses
// (Display 500 and 700, Sans 400 to 600). latin-ext covers Hausa's letters;
// Yorùbá's dotted ones fall back to the system font, as in the app.
const display = Funnel_Display({
  subsets: ["latin", "latin-ext"],
  display: "swap",
  variable: "--font-display",
});

const sans = Funnel_Sans({
  subsets: ["latin", "latin-ext"],
  display: "swap",
  variable: "--font-sans",
});

// Drawn by app/og.png/route.tsx.
const OG_IMAGE = {
  url: "/og.png",
  width: 1200,
  height: 630,
  alt: `${APP_NAME}: ${PROMISE} Rosa’s voice note, said in Spanish, arrives in English, in her voice.`,
};

export const metadata: Metadata = {
  // Link previews fetch the picture by its full address, which starts here.
  metadataBase: new URL(SITE_URL),
  title: `${APP_NAME}: ${PROMISE}`,
  description: PROMISE_LINE,
  openGraph: {
    title: APP_NAME,
    description: `${PROMISE} ${PROMISE_LINE}`,
    type: "website",
    images: [OG_IMAGE],
  },
  twitter: {
    card: "summary_large_image",
    images: [OG_IMAGE],
  },
};

export const viewport: Viewport = {
  themeColor: GLAZE.glaze,
  colorScheme: "light",
};

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return (
    <html lang="en" className={`${display.variable} ${sans.variable}`}>
      <body>
        <MotionProvider>{children}</MotionProvider>
      </body>
    </html>
  );
}

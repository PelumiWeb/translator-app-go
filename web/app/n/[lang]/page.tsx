import type { Metadata } from "next";
import { Listen } from "@/components/Listen";
import { LISTEN, listenMetadata } from "@/lib/listen";

// /n/<language>/<token>: a listening link (ADR 0042), one page per language,
// built once. Vercel serves this page for every token (web/vercel.json).
export const dynamicParams = false;

export function generateStaticParams() {
  return Object.keys(LISTEN).map((lang) => ({ lang }));
}

type Props = { params: Promise<{ lang: string }> };

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  return listenMetadata((await params).lang);
}

export default async function ListenPage({ params }: Props) {
  return <Listen lang={(await params).lang} />;
}

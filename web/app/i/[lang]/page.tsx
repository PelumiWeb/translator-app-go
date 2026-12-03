import type { Metadata } from "next";
import { Invite } from "@/components/Invite";
import { INVITE, inviteMetadata } from "@/lib/invite";

// /i/<language>/<ID>: an invitation from the app, one page per language,
// built once. Vercel serves this page for every ID (web/vercel.json).
export const dynamicParams = false;

export function generateStaticParams() {
  return Object.keys(INVITE).map((lang) => ({ lang }));
}

type Props = { params: Promise<{ lang: string }> };

export async function generateMetadata({ params }: Props): Promise<Metadata> {
  return inviteMetadata((await params).lang);
}

export default async function InvitationPage({ params }: Props) {
  return <Invite lang={(await params).lang} />;
}

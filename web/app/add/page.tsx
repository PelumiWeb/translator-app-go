import { Invite } from "@/components/Invite";
import { inviteMetadata } from "@/lib/invite";

// /add/<ID>: a QR code from the app. It names no language, so the page moves
// on to the invitation in the browser's; until then, the English one.
export const metadata = inviteMetadata("en");

export default function AddPage() {
  return <Invite lang="en" followBrowser />;
}

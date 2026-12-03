import { ImageResponse } from "next/og";
import { GLAZE as C } from "@/lib/glaze";

// The picture an invitation's link shows in WhatsApp, iMessage and the like
// (app/i/[lang]/page.tsx names it). It has no words, so the one picture
// suits all 21 languages: the title and the description under it carry the
// invitation in the listener's language. The mark, large, over a voice
// note's bricks, half played, on glaze. Drawn once, at build time; a route
// named og.png for the reason app/og.png/route.tsx gives.

export const dynamic = "force-static";
const size = { width: 1200, height: 630 };

const SHAPE = [2, 3, 4, 2, 5, 3, 2, 4, 5, 3, 2, 4, 3, 5, 2, 3, 4, 2, 3, 5, 2, 4];
const PLAYED = 11;

export async function GET() {
  return new ImageResponse(
    (
      <div
        style={{
          width: "100%",
          height: "100%",
          display: "flex",
          flexDirection: "column",
          alignItems: "center",
          justifyContent: "center",
          gap: 64,
          background: C.glaze,
        }}
      >
        <svg viewBox="0 0 40 26" width={360} height={234}>
          <circle cx="13" cy="13" r="12" fill={C.gold} />
          <circle cx="27" cy="13" r="12" fill={C.ground} />
          <path d="M20 3.25A12 12 0 0 1 20 22.75A12 12 0 0 1 20 3.25z" fill={C.lens} />
        </svg>
        <div style={{ display: "flex", alignItems: "flex-end", gap: 10, height: 112 }}>
          {SHAPE.map((count, column) => (
            <div key={column} style={{ display: "flex", flexDirection: "column-reverse", gap: 8 }}>
              {Array.from({ length: count }, (_, brick) => (
                <div
                  key={brick}
                  style={{
                    width: 28,
                    height: 16,
                    borderRadius: 5,
                    background: column < PLAYED ? C.gold : C.surfaceStrong,
                    opacity: column < PLAYED ? 1 : 0.45,
                  }}
                />
              ))}
            </div>
          ))}
        </div>
      </div>
    ),
    size,
  );
}

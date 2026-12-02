import { ImageResponse } from "next/og";
import { GLAZE as C } from "@/lib/glaze";
import { CROSSING, ENGLISH, PROMISE, ROSA, SPANISH, WORDMARK } from "@/lib/site";

// The picture a link to the site shows in WhatsApp, iMessage, X or LinkedIn
// (app/layout.tsx names it), in Glaze: the promise on glaze, and Rosa's note,
// her gold card in Spanish over his white one in English, in her voice. Drawn
// once, at build time, from the same words as the page, so the name still
// lives only in lib/site.ts. A route named og.png rather than Next's
// opengraph-image file, which a static export writes without an extension,
// so a host would not know to serve it as a PNG.

export const dynamic = "force-static";
const size = { width: 1200, height: 630 };

// The picture needs the fonts' files themselves, which next/font does not
// hand over, so they are fetched from Google Fonts while building, as
// next/font does for the page, cut down to the letters drawn. Offline, the
// picture falls back to the default font rather than stopping the build.
async function font(family: "Funnel Display" | "Funnel Sans", weight: number, text: string): Promise<ArrayBuffer | null> {
  try {
    const query = `family=${family.replace(" ", "+")}:wght@${weight}&text=${encodeURIComponent(text)}`;
    const css = await (await fetch(`https://fonts.googleapis.com/css2?${query}`)).text();
    const url = css.match(/src: url\((.+?)\) format\('(opentype|truetype)'\)/)?.[1];
    if (!url) return null;
    const file = await fetch(url);
    return file.ok ? await file.arrayBuffer() : null;
  } catch {
    return null;
  }
}

const SHAPE = [2, 3, 4, 2, 5, 3, 2, 4, 5, 3, 2, 4, 3, 5, 2, 3, 4, 2];
const PLAYED = 10;

function Avatar() {
  return (
    <div
      style={{
        display: "flex",
        alignItems: "center",
        justifyContent: "center",
        width: 52,
        height: 52,
        borderRadius: 14,
        background: C.glaze,
        color: C.ground,
        fontFamily: "Display",
        fontWeight: 700,
        fontSize: 24,
      }}
    >
      {ROSA.name.charAt(0)}
    </div>
  );
}

function Chip({ label, background, color }: { label: string; background: string; color: string }) {
  return (
    <div
      style={{
        display: "flex",
        alignItems: "center",
        height: 36,
        padding: "0 13px",
        borderRadius: 9,
        background,
        color,
        fontSize: 19,
        fontWeight: 600,
        marginLeft: "auto",
        flexShrink: 0,
      }}
    >
      {label}
    </div>
  );
}

export async function GET() {
  const words = [WORDMARK, PROMISE, ROSA.spanishShort, ROSA.englishShort, ROSA.name, ROSA.duration, "R"].join(" ");
  const small = [CROSSING.her, CROSSING.him, CROSSING.playing, SPANISH.name, ENGLISH.name, ROSA.name, ROSA.duration].join(" ");
  const [bold, medium, sans] = await Promise.all([
    font("Funnel Display", 700, words),
    font("Funnel Display", 500, words),
    font("Funnel Sans", 600, small),
  ]);
  const fonts = [
    ...(bold ? [{ name: "Display", data: bold, weight: 700 as const }] : []),
    ...(medium ? [{ name: "Display", data: medium, weight: 500 as const }] : []),
    ...(sans ? [{ name: "Sans", data: sans, weight: 600 as const }] : []),
  ];
  if (fonts.length < 3) console.warn("og.png: a Funnel font could not be fetched; the default font is used");

  return new ImageResponse(
    (
      <div
        style={{
          width: "100%",
          height: "100%",
          display: "flex",
          padding: "64px 72px",
          background: C.glaze,
          color: C.ground,
          fontFamily: "Sans",
        }}
      >
        <div style={{ display: "flex", flexDirection: "column", justifyContent: "space-between", width: 560 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
            <svg viewBox="0 0 40 26" width={62} height={40}>
              <circle cx="13" cy="13" r="12" fill={C.gold} />
              <circle cx="27" cy="13" r="12" fill={C.ground} />
              <path d="M20 3.25A12 12 0 0 1 20 22.75A12 12 0 0 1 20 3.25z" fill={C.lens} />
            </svg>
            <span style={{ fontFamily: "Display", fontSize: 40, fontWeight: 700, letterSpacing: "-0.6px" }}>{WORDMARK}</span>
          </div>
          <span
            style={{
              fontFamily: "Display",
              fontSize: 74,
              fontWeight: 700,
              lineHeight: 0.98,
              letterSpacing: "-0.035em",
            }}
          >
            {PROMISE}
          </span>
        </div>

        <div style={{ display: "flex", position: "relative", flex: 1, marginLeft: 24 }}>
          {/* Hers: gold, in Spanish. */}
          <div
            style={{
              position: "absolute",
              left: 0,
              top: 0,
              width: 400,
              display: "flex",
              flexDirection: "column",
              gap: 18,
              padding: "26px 28px 30px",
              borderRadius: 30,
              background: C.gold,
              color: C.ink,
              boxShadow: `0 30px 60px -30px ${C.shade}`,
            }}
          >
            <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
              <Avatar />
              <span style={{ fontSize: 21, fontWeight: 600 }}>{CROSSING.her}</span>
              <Chip label={SPANISH.name} background={C.ground} color={C.ink} />
            </div>
            <span style={{ fontFamily: "Display", fontSize: 32, fontWeight: 500, lineHeight: 1.25 }}>{ROSA.spanishShort}</span>
          </div>

          {/* His: white, in English, in her voice. */}
          <div
            style={{
              position: "absolute",
              left: 24,
              top: 232,
              width: 460,
              display: "flex",
              flexDirection: "column",
              gap: 16,
              padding: "24px 26px 22px",
              borderRadius: 30,
              background: C.ground,
              color: C.ink,
              boxShadow: `0 40px 80px -36px ${C.shade}`,
            }}
          >
            <div style={{ display: "flex", alignItems: "center", gap: 12 }}>
              <Avatar />
              <div style={{ display: "flex", flexDirection: "column" }}>
                <span style={{ fontSize: 21, fontWeight: 600 }}>{ROSA.name}</span>
                <span style={{ fontSize: 15, color: C.ink2 }}>{CROSSING.him}</span>
              </div>
              <Chip label={ENGLISH.name} background={C.surface} color={C.glaze} />
            </div>
            <div style={{ display: "flex", alignItems: "center", gap: 14 }}>
              <div
                style={{
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "center",
                  width: 52,
                  height: 52,
                  borderRadius: 13,
                  background: C.ink,
                }}
              >
                <svg width="22" height="22" viewBox="0 0 24 24">
                  <path d="M8 5.6v12.8a1 1 0 0 0 1.52.86l10.3-6.4a1 1 0 0 0 0-1.72L9.52 4.74A1 1 0 0 0 8 5.6z" fill={C.gold} />
                </svg>
              </div>
              <div style={{ display: "flex", flex: 1, alignItems: "flex-end", gap: 3, height: 40 }}>
                {SHAPE.map((count, column) => (
                  <div key={column} style={{ display: "flex", flexDirection: "column-reverse", gap: 3 }}>
                    {Array.from({ length: count }, (_, brick) => (
                      <div
                        key={brick}
                        style={{ width: 9, height: 6, borderRadius: 2, background: column < PLAYED ? C.gold : C.brickIdle }}
                      />
                    ))}
                  </div>
                ))}
              </div>
              <span style={{ fontSize: 17, color: C.ink2 }}>{ROSA.duration}</span>
            </div>
            <span style={{ fontFamily: "Display", fontSize: 32, fontWeight: 500, lineHeight: 1.25 }}>{ROSA.englishShort}</span>
            <span style={{ fontSize: 17, color: C.ink2 }}>{CROSSING.playing}</span>
          </div>
        </div>
      </div>
    ),
    { ...size, fonts },
  );
}

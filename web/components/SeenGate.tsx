"use client";

import { type ReactNode, useEffect, useRef, useState } from "react";

// Holds the animations inside it until half of it is in view, so a loop that
// ends (the voice tile's wave, the sign-up's rings) is not over before anyone
// scrolls to it. The rule is in globals.css. Without JavaScript, or under
// Reduce Motion, nothing plays and everything is shown.
export function SeenGate({ className, children }: { className?: string; children: ReactNode }) {
  const ref = useRef<HTMLDivElement>(null);
  const [seen, setSeen] = useState(false);

  useEffect(() => {
    const el = ref.current;
    if (!el) return;
    const observer = new IntersectionObserver(
      ([entry]) => {
        if (entry?.isIntersecting) {
          setSeen(true);
          observer.disconnect();
        }
      },
      { threshold: 0.5 },
    );
    observer.observe(el);
    return () => observer.disconnect();
  }, []);

  return (
    <div ref={ref} className={className} data-gate="" data-seen={seen ? "" : undefined}>
      {children}
    </div>
  );
}

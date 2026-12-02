"use client";

import { type RefObject, useCallback, useEffect, useRef, useState } from "react";

// The clock of a motion moment (the hero's crossing, the walkthrough): calls
// `onTick` once for every `tickMs` that passes while `running` is on, its
// element is on screen and the tab is in view. It counts frame time, so a
// paused moment picks up where it stopped. The returned function starts the
// current tick over, for a jump.
export function useClock(target: RefObject<Element | null>, running: boolean, tickMs: number, onTick: () => void) {
  const [onScreen, setOnScreen] = useState(false);
  const [tabShown, setTabShown] = useState(true);
  const elapsed = useRef(0);
  const tick = useRef(onTick);

  useEffect(() => {
    tick.current = onTick;
  });

  useEffect(() => {
    const el = target.current;
    if (!el) return;
    const observer = new IntersectionObserver(([entry]) => setOnScreen(entry?.isIntersecting ?? false));
    observer.observe(el);
    return () => observer.disconnect();
  }, [target]);

  useEffect(() => {
    const update = () => setTabShown(document.visibilityState === "visible");
    update();
    document.addEventListener("visibilitychange", update);
    return () => document.removeEventListener("visibilitychange", update);
  }, []);

  const active = running && onScreen && tabShown;

  useEffect(() => {
    if (!active) return;
    let frame = 0;
    let last = performance.now();
    const loop = (now: number) => {
      // A long frame (the page busy elsewhere) counts as a short one, so the
      // moment never skips ahead by several ticks at once.
      elapsed.current += Math.min(now - last, 250);
      last = now;
      while (elapsed.current >= tickMs) {
        elapsed.current -= tickMs;
        tick.current();
      }
      frame = requestAnimationFrame(loop);
    };
    frame = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(frame);
  }, [active, tickMs]);

  return useCallback(() => {
    elapsed.current = 0;
  }, []);
}

// Whether the visitor asked for less motion. Read once the page is up, so the
// first render matches the built page.
export function prefersReducedMotion(): boolean {
  return window.matchMedia("(prefers-reduced-motion: reduce)").matches;
}

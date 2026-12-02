"use client";

import { animate } from "framer-motion/dom/mini";
import { type MouseEvent, useRef } from "react";
import { DURATION, EASE } from "@/lib/motion";
import { FAQ } from "@/lib/site";
import { WithContact } from "./Contact";
import s from "./Faq.module.css";

type Slide = ReturnType<typeof animate>;

// The questions, the first one open. Each is the browser's own disclosure,
// which keyboards and screen readers already know, and which opens with no
// script at all. With the script, one answer is open at a time: opening one
// closes the other, and each slides rather than appearing at once. The click
// is taken over, the height is animated, and the disclosure is opened before
// the slide or closed after it; a second click mid-slide turns it round from
// where it is. `data-closing` shows the plus while an answer is still
// closing. Reduce Motion: no slide, but still one at a time.
export function Faq() {
  const items = useRef<(HTMLDetailsElement | null)[]>([]);
  const slides = useRef(new Map<HTMLDetailsElement, Slide>());

  function slide(el: HTMLDetailsElement, closing: boolean) {
    const panel = el.querySelector<HTMLElement>("[data-panel]");
    if (!panel) return;
    const from = el.open ? panel.getBoundingClientRect().height : 0;
    slides.current.get(el)?.stop();
    if (closing) {
      el.dataset.closing = "";
    } else {
      delete el.dataset.closing;
      el.open = true; // before measuring: a closed disclosure's answer has no height
    }

    // Clipped only while it slides, so a focused link's outline shows after.
    panel.style.overflow = "hidden";
    const to = closing ? 0 : panel.scrollHeight;
    const run = animate(panel, { height: [`${from}px`, `${to}px`] }, { duration: DURATION, ease: EASE });
    slides.current.set(el, run);
    run.then(() => {
      if (slides.current.get(el) !== run) return; // turned round mid-slide
      slides.current.delete(el);
      if (closing) {
        el.open = false;
        delete el.dataset.closing;
      }
      panel.style.height = "";
      panel.style.overflow = "";
    });
  }

  function toggle(event: MouseEvent, index: number) {
    const el = items.current[index];
    if (!el || window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    event.preventDefault();
    const closing = el.open && !("closing" in el.dataset);
    slide(el, closing);
    if (!closing) {
      for (const other of items.current) {
        if (other && other !== el && other.open && !("closing" in other.dataset)) slide(other, true);
      }
    }
  }

  // Reduce Motion: the browser opens it, and the others close at once.
  function opened(index: number) {
    const el = items.current[index];
    if (!el?.open || !window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
    for (const other of items.current) {
      if (other && other !== el) other.open = false;
    }
  }

  return (
    <ul className={s.list}>
      {FAQ.map(({ question, answer }, i) => (
        <li key={question} className={s.item}>
          <details
            ref={(el) => {
              items.current[i] = el;
            }}
            className={s.details}
            open={i === 0}
            onToggle={() => opened(i)}
          >
            <summary className={s.question} onClick={(event) => toggle(event, i)}>
              {question}
              <span className={s.sign} aria-hidden="true" />
            </summary>
            <div className={s.panel} data-panel="">
              <p className={s.answer}>
                <WithContact text={answer} />
              </p>
            </div>
          </details>
        </li>
      ))}
    </ul>
  );
}

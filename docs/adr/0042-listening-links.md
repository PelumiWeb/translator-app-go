# ADR 0042: Listening links

Status: accepted, 2026-12-29

## Context

Someone without Shinar cannot hear what it does until they install it, sign up
and are written to. The interpreter already makes speech in the person's own
voice, which they can share as an audio file (18.17), but a file says nothing
of who sent it or how to answer. The owner asked for links before the launch,
and chose that they show the sender's **name and ID** and work for **7 days**.

## Decision

**A link plays one thing the person said** in Face to face: the translated
words and the speech in their voice, on `/n/<language>/<token>`, in the
listener's language. Below it are the sender's name and a button to their
invitation page (ADR 0038). It never plays by itself.

**Only speech in the sender's kept voice can become a link.** Speech made from
an uploaded voice could be anyone's. The server notes on the job who may share
it (`jobs.shareable_by`), for the hour the speech is kept, and copies the
speech from there: a phone cannot upload audio or words for a link.

**The token is the only key.** 192 random bits, kept as a hash. A link that
never was, has ended, was stopped, or whose sender is suspended, all answer
the same `404`. The pages ask search engines not to list them.

**The sender can stop a link** in the You tab. Its words and audio go at once.
Deleting their voice or their account stops them all.

**Whoever opens it can report it** with no account. The report keeps a copy,
as others do (ADR 0035), and names no reporter. One open report a link.

**20 links a person in any 24 hours,** since each keeps a copy for a week.
Making one costs no new speech, so it uses none of the month. It needs the
trial or a subscription, as sending does.

**We do not count who opens a link.**

## Alternatives considered

**Links to voice notes in a room.** The words there were meant for one person,
and the reply would be the other person's voice. Only one's own words, chosen
one at a time, can leave.

**Recording a note for a link,** with no Face to face. A better way in, but a
new flow to design; the page and the server would stay as they are.

## Consequences

- Anyone the link is passed on to hears it. The app says so before making it.
- With R2, the page's audio is a redirect through Vercel to Cloudflare. It was
  checked on this Mac only, since the hosted server was down.
- Android makes no links until milestone 22, but opens them in its browser.

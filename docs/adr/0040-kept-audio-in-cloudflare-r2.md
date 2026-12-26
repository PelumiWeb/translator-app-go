# ADR 0040: Kept audio in Cloudflare R2

Status: accepted, 2026-12-27

## Context

Voices, messages and the copies in reports were on the machine's disk, which
nothing backs up (ADR 0023). Losing the machine would lose people's voices.
The owner chose Cloudflare R2 on 2026-11-21: 10 GB free, then $0.015 per GB a
month, and downloads cost nothing.

## Decision

**R2 when its four settings are there, otherwise the disk.** `storage.R2` and
`storage.Local` have the same methods, so nothing else knows which is in
use, and development and tests need no account. One bucket, a folder each for
`voices/`, `messages/` and `reports/`. The audio of jobs stays on the disk: it
is gone within the hour.

**Phones download straight from R2.** The two endpoints that serve kept audio
check who is asking, as before, then answer with a redirect to a link that
works for 5 minutes. Neither phone needed a change: both follow redirects,
and leave the session token out when the host changes (checked with
`URLSession` on 2026-12-27; it is OkHttp's documented behaviour).

**Signed with the standard library.** AWS Signature Version 4 is about a
hundred lines (`storage/sigv4.go`), tested against the examples in Amazon's
documentation. The SDK would bring about twenty modules.

**Moving** is one command, `-audio-to-r2`, run with the server stopped. It
skips what is already there, and leaves the originals for the owner to
delete.

## Not done: compressed audio

The plan also had the audio kept as AAC, about 8 times smaller. The Android
app plays only WAV, so an Android phone could not play a note from an iPhone
that sent AAC, and the server has to keep working for Android until
milestone 22. Audio stays WAV until then. It costs little: a minute of voice
note, with its translation spoken, is about 4 MB, so the free 10 GB hold
about 2,600 minutes, and each 1,000 minutes after that adds about 6 cents a
month.

## Consequences

- Losing the machine no longer loses recordings. R2 keeps no older versions:
  what the server deletes is gone, as the privacy page says.
- The server reads a whole recording into memory to pass it on, about a
  megabyte.
- Cloudflare is one more service that holds people's voices; the three
  privacy pages name it.
- After the move, the files left on the disk must be deleted soon: deleting a
  voice no longer reaches them.

# ADR 0039: Monthly budgets for the paid engines

Status: accepted, 2026-12-27

## Context

Paying people cannot share a free allowance that runs out for everyone, so
before the App Store the engines move to their paid plans. On a free plan
the engine stops by itself; on a paid one nothing stops the bill. ADR 0029
asked for a monthly budget per engine before that happens. The per-person
limits do not replace it: they bound one person, not the number of people,
and the subscribers' interpreter is not counted by them.

## Decision

**A budget per engine, in dollars a calendar month** (UTC):
`BUDGET_FISH_USD`, `BUDGET_TRANSLATE_USD` and `BUDGET_GROQ_USD`. Unset, they
are $20, $20 and $5, so a paid key without a budget cannot run up a bill. A
value that is not an amount stops the server from starting.

**Counted before each call, in what the engine charges by**: bytes of text
for Fish Audio, characters for the translators, seconds of audio for Groq (at
least 10 a recording). `internal/budget` wraps each engine behind its own
interface, so neither the queue nor the rooms know about money. The count is
one row per engine and month (`engine_use`, migration 0016), changed by an
update that only succeeds while the call still fits, so workers cannot
together pass the limit. A call that then fails stays counted: after a
timeout there is no telling whether it was charged. The count can be a
little above the bill, never below it.

**Past the budget:**

- Speech fails for good, and the phone's own voice reads the words, as when
  the voice engine fails.
- Translations wait. The job goes back in the queue for 15 minutes without
  using up an attempt (`provider.Postpone`), for as long as it takes: until
  the budget is raised or the month ends.
- Transcription on the server fails at once, since someone is waiting for it.

**The owner is told** by a notification to the account in
`REPORTS_NOTIFY_HANDLE`: once at 80%, and once when something is first
refused, again if a raised budget is reached. `make spending` prints the last
three months.

**Prices are in the code** (`cmd/server/budget.go`), as checked on
2026-12-27: Fish Audio $15 per million bytes, Azure $10 and Google $20 per
million characters, Groq $0.111 an hour. Fish Audio's `-free` models are not
counted.

## Alternatives considered

**The engines' own spending limits.** Worth setting as well where they
exist, but an engine that stops answers with an error, and a translation
would fail for good where here it waits.

**Counting in money.** The past would change its meaning with each price.
Units are facts; money is worked out from them.

## Consequences

- A price that changes has to be changed in the code, or the budget drifts.
- The budget has to grow with the subscribers. The notice at 80% is the
  signal.
- A translation that waited into the next month arrives then, late.
- On Azure's free plan the default budget is the same 2 million characters
  as the plan allows.

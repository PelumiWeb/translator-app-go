# ADR 0041: A month's allowance, with a daily limit inside it

Status: accepted, 2026-12-29

## Context

A subscriber at $4.99 a month brings $4.24 after Apple's 15%. Under the daily
limits of ADR 0029, 10 minutes of voice notes and 100 messages, they could use
300 minutes a month, about $6, and Face to face in their voice was not counted
at all. ADR 0034 left this to the monthly budget (ADR 0039), which protects
the owner by stopping everyone.

On 2026-12-29 the owner chose, in place of the 120 minutes first proposed:

- **60 minutes in the person's voice and 500 text messages a month** for
  Solo, the $4.99 plan. Bigger plans can include more.
- **A daily limit within it**, 5 minutes and 50 messages in any 24 hours.
- The free trial's cap stays: 10 minutes and 50 messages.

| | Solo |
| --- | --- |
| Brought in, after Apple | $4.24 |
| 60 minutes, at about 2 cents | $1.20 |
| 500 messages of 100 characters, translated, and all played | $1.25 |
| Left if everything is used | $1.79 |

## Decision

**The month is Apple's.** It counts from the start of the period the last
payment covers (`Access.Since`), so it starts fresh when the subscription
renews, not on the first of the month.

**Voice notes and Face to face count together,** as in the trial, from the
`voice_use` view. Past the month a message is refused with `429` and
`monthly_limit_reached`; past the day with `voice_limit_reached` or
`text_limit_reached`, the codes the phones know. Someone past both is told of
the month: "more tomorrow" would not be true. Face to face goes on in the
phone's voice, and says why.

**The day is a rolling 24 hours, but not before the period began.** Otherwise
a trial used up on its last day would hold back the first day paid for.

**One package counts** (`internal/allowance`), for the rooms store and the
speech queue, which had each their own copy for the trial. It locks one row,
the payer's, so everything that draws on an allowance takes turns.

**A payment that never went through does not bring a month.** When the first
charge after the free week fails, Apple gives a grace period. The person keeps
sending, on the trial's cap, until a payment succeeds. In a later grace period
the month before it goes on counting.

**With `BILLING` off, ADR 0029's daily limits hold,** as before.

**Whose speech it was is now recorded for subscribers too,** not only in the
trial: its length and when, never its words. The privacy pages say so.

The amounts are settings: `SOLO_VOICE_MINUTES`, `SOLO_TEXT_MESSAGES`,
`PLAN_DAILY_VOICE_MINUTES`, `PLAN_DAILY_TEXT_MESSAGES`. The paywall, the
website and the listing state them, and change with them.

## Alternatives considered

**The month alone,** with no daily limit. One rule to explain, but the whole
month could go in an afternoon, and then nothing for weeks. The owner asked
for a daily limit.

**Counting characters.** What the engines charge for, and it would close the
gap below. But nobody can tell how many they have left.

## Consequences

- 500 messages is a number, not a cost: at the 1,000 characters a message may
  have, they would cost far more than Solo brings. The daily 50 slows it, and
  the monthly budget stops it.
- `BUDGET_FISH_USD` (20 by default) pays for about 1,650 minutes of speech:
  about 27 Solo subscribers using all of theirs, before any text message is
  played. It has to grow with them.
- TestFlight builds from before this show no usage to a subscriber, since they
  do not know the period `month`, and a refused note only as failed.
- Unused minutes do not carry over.

# ADR 0043: The Duo plan: one pays, two send

Status: accepted, 2026-12-29. The free week is no longer part of a plan, so
it is not shared: ADR 0044.

## Context

Shinar is for two people, and under ADR 0034 each needs a subscription to
send: $9.98 a month for a pair. The owner chose a second plan, **$8.99 a month
for two**, sharing **120 minutes in their voices and 1,000 messages**, with the
daily limit of ADR 0041 for each person. If everything is used, about $2.74 of
the $7.64 it brings is left.

### What Apple allows

Read on 2026-12-29:

- The [review guidelines](https://developer.apple.com/app-store/review/guidelines/)
  have no rule against one subscription letting a second account send. 3.1.3(c)
  has sales to consumers and families go through In-App Purchase, as ours do.
  3.1.2 asks that what is bought is described clearly, and that nobody ends up
  with two variations by accident.
- Apple is bringing its own subscriptions for several people
  ([multiseat purchases](https://developer.apple.com/documentation/storekit/supporting-multiseat-purchases-in-your-app)),
  which shows it accepts one purchase covering invited people. Most of it needs
  iOS 27.3, and Shinar supports iOS 18.
- We found no ruling from Apple on an app's own sharing. The review notes
  explain it, so that the question comes up in review and not after.

## Decision

**A second product,** `com.pelumi.shinar.duo.monthly`, in the same group, one
level above Solo. Apple then handles moving between them: up at once, with the
unused part refunded; down at the next renewal. One free trial for the group.

**The second seat is ours** (`duo_seats`). The payer invites by ID and the
other accepts. Apple's Family Sharing stays off: it covers families only, up to
five others, and gives the server no say in who.

**One month between them.** Both people's use counts against the payer's
period, under a lock on the payer's row, so two notes sent at once cannot both
take the last minute. The free trial is shared in the same way.

**A seat brings no new minutes.** What someone used while they held it still
counts after they leave. The seat may change hands once in each period, so that
one plan is not passed around.

**Which plan someone sends on:** their own Duo, then a seat, then their own
Solo. Buying a Duo gives up a seat held in someone else's.

**It ends** when either leaves, when one blocks the other, when either account
is deleted, and when the plan expires or is refunded. Whoever loses the seat
keeps everything but sending. After an expiry the seat waits: if the payer
renews, both can send again.

**Someone who already pays is told,** before accepting and after, to cancel
their own. Only Apple can cancel it.

**Invitations are not pushed.** They wait in the You tab, with a badge.

## Alternatives considered

**Apple's multiseat purchases.** Nothing to keep ourselves, but not on iOS 18
to 27.2. To look at again when most phones have it.

**Half of the month for each.** No arguments over who used it, but it wastes
what the quieter person leaves.

## Consequences

- App Store Connect has multiseat purchases **on by default** for new
  subscriptions. They must be off for both products: our server would take a
  purchase of three seats for one person's plan.
- When a member deletes their account, what they used goes with it, so the
  payer gets those minutes back for that month. The seat change still counts.
- `BUDGET_FISH_USD` has to grow faster: a full Duo is about $2.40 of speech.
- Android can use a seat's month, since the server decides, but cannot accept
  an invitation until milestone 22.

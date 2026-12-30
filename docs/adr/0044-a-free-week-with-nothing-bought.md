# ADR 0044: A free week with nothing bought

Status: accepted, 2026-12-30. Replaces the trial of ADR 0034, and what ADR
0043 says about sharing one.

## Context

Under ADR 0034 the free week was Apple's introductory offer. Someone new met
the paywall before they had sent anything, and had to agree to a subscription
to begin. On 2026-12-30, with payments just turned on and the first Sandbox
purchase made, the owner asked for the opposite order, to bring more people
in: the app first, and the paywall once the free week, its minutes or its
messages are used up.

ADR 0034 turned down a trial run by our server because a new account would
bring a new trial.

## Decision

**The free week begins with the account** and needs no purchase
(`users.free_week_started_at`, migration 0019). It lasts 7 days, with the cap
it had: 10 minutes in the person's voice and 50 messages
(`TRIAL_VOICE_MINUTES`, `TRIAL_TEXT_MESSAGES`). Accounts that exist when the
migration runs begin theirs then.

**Whatever runs out first brings the paywall:** the week, or for each kind its
own amount. Someone out of minutes can still write.

**A subscription comes first.** Someone who subscribes during the week gets
their month at once, and so does someone who takes a seat in a Duo plan. The
free week counts only when neither lets them send.

**One free week a person.** Signing in with Apple gives our server the same ID
each time, so one Apple account is one Shinar account. When an account is
deleted, a SHA-256 of that ID stays (`free_weeks_used`), and an account made
with it later begins with no free week. Test accounts are left out: App Review
deletes one and signs in again.

**To the phone it is still `trial`,** with no `plan`, which is how it differs
from a free trial of Apple's. Apps already installed go on working.

**Apple's introductory offer goes,** from both products. Kept, it would be a
second free week, and the paywall would again say "free" to someone who has
just had one. The server still understands such a trial.

**The iPhone** shows no paywall to someone new. It appears when a send is
refused, when recording or Face to face has no minutes left, and once by
itself when the app opens with the week over. Someone who wants a plan sooner
finds Subscribe in the You tab.

## Alternatives considered

**Keeping Apple's offer and showing the paywall later.** No server work, but
sending would still need the agreement on the first day.

**Starting the week at the first message sent.** Kinder to someone who signs up
and comes back later, but it needs a third state, "not begun", on every screen
that gives a date.

**Letting a new account carry on the old one's week.** Deleting an account
deletes the count of what it used, so each new account would have the whole cap
again until the week ended.

## Consequences

- Nobody is charged by surprise: nothing renews until someone buys.
- Apple no longer turns trials into payments by itself. People have to decide
  to pay, so the share who go on from the free week may be lower, of a larger
  number who start. Compare `subscriptions` with `users` after the launch.
- A free week costs up to about 30 cents of engines, and now everyone who signs
  up can use it. The monthly budgets (ADR 0039) are the limit on the total.
- Someone with several Apple accounts can have several free weeks. Each needs
  its own sign-up and voice, for 10 minutes; not worth more code now.
- If the app moves to another Apple developer account, Apple gives everyone new
  IDs. The hashes then match nothing, and people who deleted their account
  could have a second week.
- The privacy pages name the hash that stays after deletion.
- In App Store Connect the owner removes the introductory offer from both
  products.

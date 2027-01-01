# App Store listing

What goes into App Store Connect for the first version (checkpoint 18.14).
Copy each block as it is. Written 2026-12-27, from what the app and the
server do; if either changes, change this too.

## Before you start

1. **The name.** Search "Shinar" in the trademark registers of the countries
   you will sell in, in classes 9 (apps), 38 (messaging) and 42 (software):
   USPTO (United States), UKIPO (United Kingdom), and the Nigerian registry.
   WIPO's Global Brand Database searches many at once. Look for the same or a
   similar-sounding name on software or messaging. ADR 0021.
2. **The icon** is part of the build: the S since 2026-12-30 (ADR 0045).
3. **The server** is up, with `BILLING=on`, and the build has the paywall.

## App information

| Field | Value |
| --- | --- |
| Name | Shinar |
| Subtitle | Break the language barrier |
| Primary category | Social Networking |
| Secondary category | Travel |
| Age rating | 16+ (answer the questions as they are; then set the higher rating) |
| Support URL | https://shinar.app/support |
| Marketing URL | https://shinar.app |
| Privacy Policy URL | https://shinar.app/privacy |
| Copyright | 2027, and your name as Apple shows the seller |

In the age rating's questions: people can send each other messages, yes;
user-generated content, yes; no advertising, no gambling, no unrestricted
web access.

## Promotional text

> For the people you love who speak another language. Talk in yours. They hear you in theirs, in your own voice.

## Keywords

```
translate,translator,voice,message,family,interpreter,spanish,french,yoruba,chat,speak,abroad
```

## Description

```
Break the language barrier. Be heard in your own voice.

Rosa speaks Spanish. Her grandson speaks English. She sends him a voice note in Spanish, and he hears it in English, in her voice. He answers in English, and she hears him in Spanish.

VOICE NOTES, IN YOUR VOICE
Record up to 30 seconds in your language. The other person hears it in theirs, spoken in your voice. The original words are a tap away.

MESSAGES
Type in your language. They read it in theirs, and can tap to hear it in your voice.

FACE TO FACE
Two people, one phone, each speaking their own language.

LET SOMEONE HEAR YOU BEFORE THEY JOIN
Send something you said face to face as a link. It plays in their browser, in their language and your voice, for 7 days. Stop it any time.

YOUR VOICE STAYS YOURS
You read a short passage once, about 20 seconds, and agree to it being kept. It is used only to speak your own words. Delete it any time. Prefer not to record it? Your messages are read in the phone's voice instead.

ONLY PEOPLE YOU KNOW
People find you by the ID you give them, or by a link you send. You can block or report anyone.

GOOD TO KNOW
A voice note takes a few seconds to translate and speak: Shinar is for notes, not calls. Some languages work better than others. To talk both ways, both people need Shinar, on an iPhone with iOS 18 or later. Messages are translated on our server, so they are not end-to-end encrypted.

WHAT IT COSTS
Reading and hearing what you are sent is always free. Your first week of sending, and of Face to face, is free too: 10 minutes in your voice and 50 messages, with nothing to buy and no payment details. After that you need a subscription: 1 month, renewing, at the price shown in the app.
Solo, for one person: 60 minutes in your voice and 500 messages a month.
Duo, for two people who share it: 120 minutes and 1,000 messages a month. One person pays, and invites the other.
On both, each person can send up to 5 minutes and 50 messages a day. Payment is charged to your Apple account when you confirm the purchase, and the subscription renews each month unless you cancel at least 24 hours before, in your Apple account's settings.

Terms of Use: https://shinar.app/terms
Privacy: https://shinar.app/privacy
```

## Screenshots

Ready to upload, in `app-store/` (its README says which file goes where): six
screenshots, an app preview, the header and the search results image. In this
order, each with real words from the app and Rosa's story:

1. A room, with a Spanish note heard in English. "She speaks Spanish. You hear English, in her voice."
2. Recording a note. "Talk in your language. They hear theirs."
3. Face to face. "Two people, one phone."
4. Recording your voice. "Record your voice once. It stays yours."
5. Add someone. "Only people with your ID can find you."
6. Chats, in dark. "Everyone you love, in your language."

## App Privacy

Do you collect data: **yes**. Used for tracking: **no**, for all of it.

| Apple's type | What it is here | Linked to the person | Purpose |
| --- | --- | --- | --- |
| Name | the name on the profile | yes | App functionality |
| Email address | only when Apple shares it | yes | App functionality |
| Emails or text messages | what is typed, and the words written down | yes | App functionality |
| Audio data | the kept voice, and voice notes | yes | App functionality |
| Other user content | reports, with their notes | yes | App functionality |
| User ID | the account and its ID | yes | App functionality |
| Device ID | the phone's address for notifications | yes | App functionality |
| Purchase history | the subscription, from Apple, and who shares a Duo plan | yes | App functionality |
| Product interaction | minutes and messages used; and what ML Kit tells Google about how it is used | yes | App functionality, Analytics |
| Performance data | what ML Kit tells Google about how it performs | no | Analytics |

Not collected: location, contacts, photos, browsing, health, payment details.
Apple's "Sensitive info" includes biometric data. The voice is kept to speak
in it, never to recognise anyone, so it is declared as Audio data.

Before submitting, compare the two ML Kit lines with Google's own list for
Apple's form: https://developers.google.com/ml-kit/ios-data-disclosure

## Review notes

Put the two codes in from `TEST_ACCOUNTS` on the server. Never write them
here: this repository is public.

```
Shinar lets two people who speak different languages talk: a voice note or message sent in one language is heard and read in the other, in the sender's own voice.

SIGNING IN
Sign in with Apple works. To see a conversation from both sides, use our two test accounts, which are already in a room together, one in English and one in Spanish:
1. On the sign-in screen, press and hold the line "Email sign-in is coming soon."
2. Enter the email address and its code.
   Account 1 (English): test1@shinar.test, code: CODE 1
   Account 2 (Spanish): test2@shinar.test, code: CODE 2
This entry exists for review and testing only.

THE SUBSCRIPTION
Reading and hearing are free. Sending, and Face to face, are free for the first 7 days after signing up, up to 10 minutes in the person's voice and 50 messages, with nothing bought. After that they need a subscription, 1 month: "Shinar" (Solo), or "Shinar Duo". To see the paywall at any time: You tab, Subscribe. It also appears once the free week is used up, in a room in place of the message field and on Face to face. A test account whose free week is over shows it there. Restore purchases is in the You tab.

THE DUO PLAN
One person buys Duo with In-App Purchase, and can invite one other person by their Shinar ID, in the You tab, under "Share with one other person". That person accepts in their own You tab, and can then send too; both share one month's amount, which our server counts. Nothing is sold outside the app, and the invited person pays nothing. Either can end it at any time.

LISTENING LINKS
In Face to face, Share can send something the person said, translated and in their own voice, as a link to a page on shinar.app. Whoever opens it hears it, sees the sender's name and ID, and can report it. It ends after 7 days, or when the sender stops it in the You tab.

THE VOICE
A person records only their own voice, reading a passage we show, after agreeing to it being kept. It is used only to speak that person's own messages, and can be deleted in the You tab, under Your voice. Recording it can be skipped.

THIRD-PARTY AI
Before the app opens, the screen "How your words travel" names the services that process what people say (Groq, Microsoft Azure AI Translator, Fish Audio) and asks for agreement.

SAFETY (Guideline 1.2)
Press and hold a message to report it, or use the menu at the top of a room to report or block the person. Reports reach us at once and are looked into within 24 hours. Offensive words are masked in translations. People can be found only by their exact ID.

DELETING AN ACCOUNT
You tab, Delete account. It deletes the profile, the voice and everything said, and revokes Sign in with Apple.

A voice note takes 2 to 10 seconds to arrive, since it is translated and then spoken.
```

## The day it goes live

1. `ON_THE_APP_STORE = true` in `web/lib/site.ts`: the hero, the question
   about cost, and the terms then say the trial and the price.
2. In the same file, the answers that still speak of testing: who can try
   it, the limit's shared allowance, TestFlight, and leaving; and the
   waitlist, which becomes the way to hear about Android. The support page's
   part about TestFlight.
3. The App Store badge, from Apple's marketing page, beside the hero's
   buttons.
4. Tell the waitlist, as it was promised, then delete the iPhone addresses.
5. The marketing brief: sections 2, 5 and 7 (price, stores, allowance).

import type { Metadata } from "next";
import { Contact } from "@/components/Contact";
import { TextPage } from "@/components/TextPage";
import { APP_NAME, MINIMUM_AGE, ON_THE_APP_STORE } from "@/lib/site";

export const metadata: Metadata = { title: `Terms · ${APP_NAME}` };

// The terms of use (ADR 0032). The App Store asks apps where people message
// each other to have terms with no tolerance for abuse, and a way to report
// it: in the app since checkpoint 16.2, and by email (ADR 0035).
export default function Terms() {
  return (
    <TextPage title="Terms of use">
      <p>
        These are the rules for using {APP_NAME}: the app and this website. By using {APP_NAME} you agree to them.
        &ldquo;We&rdquo; is {APP_NAME}; write to <Contact />. How we handle your data is on the{" "}
        <a href="/privacy">privacy page</a>.
      </p>

      <h2>Who can use it</h2>
      <p>
        You must be {MINIMUM_AGE} or over. Your account is yours alone: don&rsquo;t share it, or use someone else&rsquo;s.
      </p>

      {ON_THE_APP_STORE ? (
        <>
          <h2>Limits</h2>
          <p>
            Each month, the Solo plan includes 60 minutes in your voice, for voice notes and the interpreter together,
            and 500 messages, for one person. The Duo plan includes 120 minutes and 1,000 messages, shared by two
            people. On both, each person can send up to 5 minutes and 50 messages in any 24 hours. What you don&rsquo;t
            use doesn&rsquo;t carry over. We can change these limits, and will say so here first. Sometimes {APP_NAME} may be slow, or stop working for a while.
          </p>
        </>
      ) : (
        <>
          <h2>It&rsquo;s a test</h2>
          <p>
            {APP_NAME} is being tested, and is free while we test. Things will change, break or stop working, and
            messages can be lost. Each person can send 10 minutes of voice notes and 100 text messages in any 24 hours,
            and translation runs on a monthly allowance shared by every tester. We can change these limits, or end the
            test, at any time.
          </p>
        </>
      )}

      <h2>Subscription</h2>
      <p>
        On the App Store, sending voice notes and messages, and using the interpreter, needs a subscription, after a
        free week. The free week begins when you sign up, asks for no payment, and includes 10 minutes in your voice,
        for voice notes and the interpreter, and 50 messages. It ends after 7 days, and doesn&rsquo;t become a
        subscription by itself. Each person has one. Reading and hearing what you&rsquo;re sent is always free.
      </p>
      <p>
        The subscription is bought from Apple, at the price the app shows before you start, in your country&rsquo;s
        currency. It renews every month, and Apple charges your Apple account, until you cancel it in your
        iPhone&rsquo;s settings, under your name, then Subscriptions. Cancel at least 24 hours before it renews to stop
        the next charge; you keep what you&rsquo;ve paid for until then. Refunds are asked for from
        Apple. Deleting your {APP_NAME} account doesn&rsquo;t cancel the subscription.
      </p>

      <h2>Sharing a Duo plan</h2>
      <p>
        One person buys a Duo plan and pays for it, and can invite one other person by their ID. Once that person
        accepts, both can send, and they share what each month includes. Either can end the sharing at any time,
        and blocking the other person, or deleting your account, ends it too. It also ends
        when the plan does. Whoever leaves keeps their account and messages, and can still read and hear; to send, they
        need a plan of their own. The second person can change once in each month of the plan.
      </p>

      <h2>Listening links</h2>
      <p>
        You can send something you said with the interpreter as a link. Anyone who has it can hear and read it, and see
        your name and ID, for 7 days or until you stop it. These rules cover what you send this way too, and anyone who
        opens a link can report it from the page.
      </p>

      <h2>Only your own voice</h2>
      <p>
        Record only your own voice, reading the passage the app gives you. Never record someone else or play a recording
        of them, and never use {APP_NAME} to make anyone believe someone said something they didn&rsquo;t. Each
        person&rsquo;s voice is made only from the recording they gave, with their agreement, and only to speak their own
        words.
      </p>

      <h2>How to treat people</h2>
      <p>We have no tolerance for abuse or objectionable content. Don&rsquo;t use {APP_NAME} to:</p>
      <ul>
        <li>harass, threaten, bully or frighten anyone</li>
        <li>send hateful, violent or sexual content</li>
        <li>involve a child in anything sexual, ever</li>
        <li>pretend to be someone else</li>
        <li>send spam, scams, or anything illegal</li>
        <li>get around the limits, or break or overload {APP_NAME}</li>
      </ul>

      <h2>Reporting someone</h2>
      <p>
        If someone breaks these rules, report them in the app: press and hold their message, or use the menu at the top
        of the room. You can also write to <Contact /> with their ID and what happened. We look into every report within
        24 hours, and we delete what breaks these rules and close the accounts that send it.
      </p>

      <h2>What you say</h2>
      <p>
        What you say and write stays yours. You let us keep it, write it down, translate it and speak it in your voice,
        only to carry it to the people in your rooms, as the privacy page describes. You&rsquo;re responsible for what you
        send.
      </p>

      <h2>Translations can be wrong</h2>
      <p>
        {APP_NAME}&rsquo;s translations and voices are made by machines. They can be wrong, miss words, or change what you
        meant. Don&rsquo;t rely on {APP_NAME} where a mistake could hurt someone: for medical, legal or safety matters, or
        in an emergency.
      </p>

      <h2>Stopping</h2>
      <p>
        You can stop at any time: delete your account in Profile. We can suspend or close an account that breaks these
        terms, and we can end the test.
      </p>

      <h2>No promises beyond these</h2>
      <p>
        {APP_NAME} is offered as it is, while we test it, with no promise that it will work, be available, or suit what
        you need. As far as the law allows, we are not responsible for any loss that comes from using it, or from not
        being able to. Nothing here takes away rights the law gives you.
      </p>

      <h2>Apple and Google</h2>
      <p>
        On iPhone, Apple&rsquo;s standard licence agreement for apps, and Apple&rsquo;s terms for TestFlight, also apply.
        Apple and Google are not responsible for {APP_NAME}, or for supporting it.
      </p>

      <h2>The law</h2>
      <p>
        {APP_NAME} is run from Nigeria, and these terms are governed by the laws of Nigeria.
      </p>

      <h2>Changes</h2>
      <p>
        When these terms change, the date at the top changes too. If a change matters, we&rsquo;ll say so here and in a
        new version&rsquo;s notes before it takes effect. Using {APP_NAME} after that means you agree to the new terms.
      </p>
    </TextPage>
  );
}

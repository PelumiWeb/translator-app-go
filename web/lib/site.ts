// The name is written once, here, until its trademark check is done (ADR 0021).
// The wordmark is always the name in lowercase.
export const APP_NAME = "Shinar";
export const WORDMARK = APP_NAME.toLowerCase();
export const NAME_STORY = `${APP_NAME} is named for the plain in Genesis 11 where everyone still shared one language, before Babel and the language barrier.`;

// The theme of everything Shinar says is breaking the language barrier
// (ADR 0033). The promise and its sub-line are the same words as the apps'
// Welcome screen; change them together.
export const PROMISE = "Break the language barrier. Be heard in your own voice.";
export const PROMISE_LINE = "Talk to anyone. You speak your language. They hear theirs, in your voice.";

// Under the hero's buttons: what trying it costs and takes, before anyone
// scrolls to the form.
//
// ON_THE_APP_STORE is changed to true the day the app goes live there: the
// hero and the question about cost then say the trial and the price. The
// price is the United States'; Apple sets it elsewhere.
export const ON_THE_APP_STORE: boolean = false;
export const HERO_NOTE = ON_THE_APP_STORE
  ? "Hearing is free. Sending is free for 7 days, then from $4.99 a month."
  : "Free while we test. On iPhone, by invitation.";

// The site's address, the domain bought on 2026-12-27. Link previews need it:
// they fetch the preview image by its full address. The iPhone app's SITE_HOST
// build setting is the same name; change them together.
export const SITE_URL = "https://shinar.app";

// The app's Apple ID in App Store Connect (App Information, Apple ID), as
// Apple's StoreKit sandbox names it too. The invitation page's download
// button and Safari's banner use it; until the app is live on the App
// Store, Apple's page for it says it is not available. Empty, the button
// would lead to this site's home page.
export const APP_STORE_ID = "6829580347";
export const APP_STORE_URL = APP_STORE_ID ? `https://apps.apple.com/app/id${APP_STORE_ID}` : "/";

// A language as a chip shows it: its own name, and its code for `lang`.
export type Language = { name: string; lang: string };

export const ENGLISH: Language = { name: "English", lang: "en" };
export const SPANISH: Language = { name: "Español", lang: "es" };

export type Example = { title: string; text: string; language: Language };

// Who it's for: people a language apart who already know each other, each
// pair beside its languages (the Glaze design names French and Portuguese
// for the second and third).
export const WHO = {
  title: "Made for people a language apart",
  examples: [
    {
      title: "A grandmother and her grandson",
      text: "She speaks Spanish; he grew up speaking English. Her notes reach him in his language, in her voice.",
      language: SPANISH,
    },
    {
      title: "Your partner’s family",
      text: "Say what you mean in your language. They hear it in theirs, in your voice.",
      language: { name: "Français", lang: "fr" },
    },
    {
      title: "The friend who moved home",
      text: "Keep talking, each in your own language. A voice note waits until they’re free.",
      language: { name: "Português", lang: "pt" },
    },
  ] satisfies Example[],
  line: "You add people by their ID or their code, and nobody can find you without one.",
  // Drawn beside the line: an ID as Add someone shows it, and its QR code.
  // The design drew an 8-character code, which the app does not have.
  id: "@mateo",
};

export type Way = { title: string; text: string };

// What a tester can do today (marketing brief, section 4).
export const WAYS = {
  title: "Three ways to talk",
  line: "In a room of two, wherever each of you is, or face to face.",
  voice: {
    title: "Voice notes",
    text: "Speak for up to 30 seconds. They hear it in their language, in your voice, whenever they’re free.",
  },
  text: {
    title: "Text messages",
    text: "When you’d rather type. They read it in their language, and can tap to hear it in your voice.",
  },
  interpreter: {
    title: "The interpreter",
    text: "Face to face, on one phone. Each of you speaks your own language, and the phone says it in the other’s.",
  },
} satisfies Record<string, Way | string>;

// The words of the example, from the design: Rosa in Madrid, and her
// grandson, Mateo, in Lagos.
export const ROSA = {
  name: "Rosa",
  spanish: "A tu abuelo le habría encantado esa foto. Ven en agosto, el jardín estará lleno.",
  englishPhrases: ["Your grandfather would have loved that photo.", "Come in August,", "the garden will be full."],
  spanishShort: "Ven en agosto, el jardín estará lleno.",
  englishShort: "Come in August, the garden will be full.",
  duration: "0:14",
  grandson: "Mateo",
};

// The hero: Rosa's note crossing from her card to his, on a loop
// (components/HeroCrossing.tsx).
export const CROSSING = {
  label: "Rosa’s voice note crossing from Spanish to English",
  // For screen readers, in place of the animation.
  description: `Rosa, in Madrid, says in Spanish: “${ROSA.spanishShort}” On her grandson’s phone, in Lagos, it arrives in English, in her voice: “${ROSA.englishShort}”`,
  her: "Rosa, in Madrid",
  him: "On her grandson’s phone, in Lagos",
  recording: "Rosa is recording",
  translating: "Translating into English",
  preparing: "Preparing her voice in English",
  playing: "In her voice",
  play: "Play the animation",
  pause: "Pause the animation",
};

export type Stage = {
  title: string;
  body: string;
  time: string;
  // Where it happens: Rosa's phone, or her grandson's.
  place: "Madrid" | "Lagos";
};

// A voice note's journey, as the app does it today (brief round 4, section 3).
export const STAGES: Stage[] = [
  {
    title: "She speaks",
    body: "Rosa taps the microphone and talks, in Spanish, for up to 30 seconds.",
    time: "As long as she talks",
    place: "Madrid",
  },
  {
    title: "Her words are written down",
    body: `Her phone writes down what she said, word by word. When it can’t, ${APP_NAME}’s server does it.`,
    time: "About a second",
    place: "Madrid",
  },
  {
    title: "The note is sent",
    body: `The recording, her words and her language go to ${APP_NAME}’s server.`,
    time: "Under a second",
    place: "Madrid",
  },
  {
    title: "It is translated",
    body: "Her words are put into English, the language her grandson speaks.",
    time: "Under a second",
    place: "Madrid",
  },
  {
    title: "Her voice says it in English",
    body: "The English words are spoken in Rosa’s own voice, made from the recording she gave when she joined and agreed to keep.",
    time: "2 to 5 seconds, the longest wait",
    place: "Madrid",
  },
  {
    title: "It reaches him",
    body: "His phone is told straight away. If he has their conversation open, the note appears; if not, he gets a notification.",
    time: "About a second",
    place: "Lagos",
  },
  {
    title: "He hears her",
    body: "He plays it: English, in his grandmother’s voice. The words light up as she speaks, and her Spanish is a tap away.",
    time: "As long as the note",
    place: "Lagos",
  },
];

// The walkthrough's own words (components/Walkthrough.tsx): the two
// conversation headers, Rosa's screens and his.
export const WALKTHROUGH = {
  title: "How a voice note crosses the language barrier",
  line: "Rosa, in Madrid, speaks Spanish. Her grandson, in Lagos, speaks English. They don’t share a language. This is what happens between them, in a few seconds.",
  // Rosa's phone shows her conversation with him; his shows hers.
  him: { name: ROSA.grandson, line: "Hears English" },
  her: { name: "Abuela Rosa", line: "Speaks Spanish" },
  listening: "Listening",
  recorded: "0:07",
  writing: "Writing down what she said",
  sending: "Sending",
  translating: "Translating into English",
  preparing: "Preparing her voice in English",
  // The notification as the server words it (server/internal/rooms/push.go).
  notification: { title: "Rosa", time: "now", body: `Sent a voice note · ${ROSA.duration}` },
  playing: "In her voice",
  play: "Play the walkthrough",
  pause: "Pause the walkthrough",
};

// The sample in the hero plays these two files, one after the other, when both
// are in web/public/sample/ (see web/README.md). Without them it is left out.
export const SAMPLE = {
  original: "/sample/original.mp3",
  translated: "/sample/translated.mp3",
};

// Where people write to have their email address taken off the waitlist, to
// ask about what is kept, or to report someone. When it is empty, the
// waitlist's note asks them to reply to an email from us instead.
export const CONTACT_EMAIL = "Pelumiogundipe905@gmail.com";

// The waitlist (ADR 0030). Testing is on iPhone only, through TestFlight;
// Android sign-ups are kept for when there is an Android test.
export const WAITLIST = {
  title: "Try it first",
  line: `Join with someone you don’t share a language with. ${APP_NAME} is being tested on iPhone. Leave your email, and we’ll send you an invitation through TestFlight, Apple’s app for trying apps before they’re out.`,
  android: "On Android? Leave your email too, and we’ll write when it’s ready for Android.",
  joinedIPhone: "You’re on the list. Your invitation will come from TestFlight, by email.",
  joinedAndroid: `You’re on the list. We’ll write when ${APP_NAME} is ready for Android.`,
  // How joining goes, above the form: the pair comes first, since a room
  // needs both people.
  steps: [
    "Join the list with the person you want to talk to.",
    `Your invitation comes by email, from TestFlight. Install ${APP_NAME} from it.`,
    "Record your voice, add them by their ID, and send your first note.",
  ],
  privacy: `We use your email only to invite you to ${APP_NAME} and to tell you when it’s out. To invite you on iPhone, we give it to Apple, whose TestFlight sends the invitation. We never give it to anyone else.`,
  // Posted to the name that served the page: Vercel passes it on to Shinar's
  // server (web/vercel.json), so the page never needs to know the server's
  // address.
  path: "/v1/waitlist",
};

// The help and legal pages say when they last changed. Change it with them.
export const PAGES_UPDATED = "27 December 2026";

// Whoever may use the app (ADR 0032).
export const MINIMUM_AGE = 16;

export type Question = { question: string; answer: string };

// The questions on the home page: what Shinar does, the tester FAQ of the
// soft launch, and two that visitors ask before they join. The answers match
// the app's privacy page; they make no promise it does not. Where an answer
// names CONTACT_EMAIL, the page makes it a link.
export const FAQ: Question[] = [
  {
    question: `What does ${APP_NAME} do?`,
    answer: `It breaks the language barrier between two people. You send a voice note in your language, and the other person hears it in theirs, in your own voice. They answer in their language, and you hear it in yours, in their voice. Text messages are translated too, and the interpreter helps two people talk face to face, on one phone.`,
  },
  {
    question: "Who can try it?",
    answer: `${APP_NAME} is being tested on iPhone, with iOS 18 or later: the iPhone XS and XR and everything newer. It’s for people ${MINIMUM_AGE} and over. On Android? Leave your email too, and we’ll write when it’s ready for Android.`,
  },
  {
    question: "Does it cost anything?",
    answer: ON_THE_APP_STORE
      ? "Reading and hearing what you’re sent is always free. Sending is free for your first 7 days, with 10 minutes in your voice and 50 messages, and you don’t give any payment details. Then choose a plan: Solo, for one person, is $4.99 a month in the United States, with 60 minutes in your voice and 500 messages. Duo, for two people who share it, is $8.99, with 120 minutes and 1,000 messages between them. The app shows the price in your currency before you agree. It renews each month until you cancel, in your Apple account’s settings."
      : "No. It’s free while we test.",
  },
  {
    question: "Why does the other person need it too?",
    answer: `${APP_NAME} turns your note into their language on its way to them, so they need ${APP_NAME} to hear it. You need it to hear their reply in yours. Join with the person you want to talk to. To let someone hear you before they join, say something in Face to face and send it as a listening link: it plays in their browser, in your voice, for 7 days.`,
  },
  {
    question: "Why does a note take a few seconds?",
    answer: `Each note is written down, translated, then spoken in your voice. That last step takes longest, usually 2 to 5 seconds. ${APP_NAME} is for voice notes, not calls.`,
  },
  {
    question: "Which languages work?",
    answer: `${APP_NAME} understands speech in many languages, but some work better than others. Yorùbá and Hausa are weaker, and Igbo isn’t in yet. On the interpreter, two languages that aren’t English are translated through English, so the result is plainer.`,
  },
  {
    question: "What happens to my voice?",
    answer: `Your recording is kept on ${APP_NAME}’s server with the date you agreed. It’s used only to speak your own words when someone plays a message you sent, and it’s never given to other people. Delete it any time in Profile, and your messages use the phone’s voice. Deleting your account deletes your voice too.`,
  },
  {
    question: `Can ${APP_NAME} read my messages?`,
    answer: `Yes. Messages are not end-to-end encrypted: the server reads the words in order to translate them. They’re kept so the people in the room can read and play them. TestFlight also shows us your name, email, install date, how often you open the app, and crash reports.`,
  },
  {
    question: "Why did I hear the phone’s voice?",
    answer: "When the sender’s voice can’t be made, or they chose not to keep one, your phone reads the words aloud instead. The card says when this happens.",
  },
  {
    question: "I reached the limit",
    answer: ON_THE_APP_STORE
      ? "Each month, Solo includes 60 minutes in your voice, for voice notes and the interpreter together, and 500 messages. Duo includes 120 minutes and 1,000 messages, shared by two people. On both, each person can send up to 5 minutes and 50 messages in any 24 hours. Profile shows how much you’ve used, and when the month starts again. Past a limit, your note waits on its card, and you can send it later. Reading and hearing what you’re sent never stops."
      : `Each person can send 10 minutes of voice notes and 100 text messages in any 24 hours. On iPhone, Profile shows how much you’ve sent. Past that, your note waits on its card, and you can send it later. During testing, translation also runs on a small monthly allowance shared by every tester. If it runs out, translation stops for everyone until the next month. It’s a test, and we’re watching it.`,
  },
  {
    question: "How do I leave?",
    answer: `To delete your account and everything in it, go to Profile in ${APP_NAME} and choose Delete account. To stop testing, choose Stop Testing on ${APP_NAME}’s page in TestFlight. To come off the waitlist, ${CONTACT_EMAIL ? `write to ${CONTACT_EMAIL}` : "reply to any email from us"}.`,
  },
];

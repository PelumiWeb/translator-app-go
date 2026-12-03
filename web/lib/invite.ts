import type { Metadata } from "next";
import { APP_NAME, APP_STORE_ID } from "./site";

// The invitation page, /i/<language>/<ID> (ADR 0038): what someone sees
// when they open an invitation from the app, in the language the inviter
// chose for them. The same 21 languages the iPhone app is written in.
//
// Translated by Claude. `line` and `addSomeone` are the app's own words
// (Localizable.xcstrings: the Welcome screen's sub-line and the Add someone
// screen), so the page and the app say the same thing; change them
// together. A native speaker should read Yoruba and Hausa before launch, as
// for the app.
//
// {app} is the name, from site.ts (ADR 0021); {id} is the inviter's ID.

export type InviteWords = {
  // The language's name in itself, for the list of languages.
  name: string;
  // The page's `lang`, where it is not the key: Chinese is written in
  // simplified characters.
  htmlLang?: string;
  dir?: "rtl";
  heading: string;
  invitedBy: string;
  promise: string;
  line: string;
  get: string;
  open: string;
  platform: string;
  price: string;
  stepsTitle: string;
  steps: [string, string];
  stepWithId: string;
  step: string;
  addSomeone: string;
  readIn: string;
  help: string;
  privacy: string;
  terms: string;
};

export const INVITE: Record<string, InviteWords> = {
  en: {
    name: "English",
    heading: "You’re invited to {app}",
    invitedBy: "Invited by",
    promise: "Break the language barrier. Be heard in your own voice.",
    line: "Talk to anyone. You speak your language. They hear theirs, in your voice.",
    get: "Get {app} on the App Store",
    open: "Open in {app}",
    platform: "For iPhone, with iOS 18 or later.",
    price: "Listening is free. To send, try it free for 7 days, then subscribe.",
    stepsTitle: "How to start",
    steps: ["Get {app} on your iPhone.", "Sign up with your name, your language and a recording of your voice."],
    stepWithId: "Open this invitation again, or type {id} in {add}.",
    step: "Ask for their ID, and type it in {add}.",
    addSomeone: "Add someone",
    readIn: "Read this in",
    help: "Help",
    privacy: "Privacy",
    terms: "Terms",
  },
  es: {
    name: "Español",
    heading: "Te han invitado a {app}",
    invitedBy: "Invitación de",
    promise: "Rompe la barrera del idioma. Que te escuchen con tu propia voz.",
    line: "Habla con quien quieras. Tú hablas tu idioma. Te oyen en el suyo, con tu voz.",
    get: "Descarga {app} en el App Store",
    open: "Abrir en {app}",
    platform: "Para iPhone, con iOS 18 o posterior.",
    price: "Escuchar es gratis. Para enviar, pruébalo gratis 7 días y luego suscríbete.",
    stepsTitle: "Cómo empezar",
    steps: ["Descarga {app} en tu iPhone.", "Regístrate con tu nombre, tu idioma y una grabación de tu voz."],
    stepWithId: "Vuelve a abrir esta invitación o escribe {id} en {add}.",
    step: "Pide su ID y escríbelo en {add}.",
    addSomeone: "Añadir a alguien",
    readIn: "Leer en",
    help: "Ayuda",
    privacy: "Privacidad",
    terms: "Condiciones",
  },
  fr: {
    name: "Français",
    heading: "On vous invite sur {app}",
    invitedBy: "Invitation de",
    promise: "Brisez la barrière de la langue. Faites-vous entendre avec votre propre voix.",
    line: "Parlez à qui vous voulez. Vous parlez votre langue. On vous entend dans la sienne, avec votre voix.",
    get: "Téléchargez {app} sur l’App Store",
    open: "Ouvrir dans {app}",
    platform: "Pour iPhone, avec iOS 18 ou version ultérieure.",
    price: "L’écoute est gratuite. Pour envoyer, essayez gratuitement pendant 7 jours, puis abonnez-vous.",
    stepsTitle: "Pour commencer",
    steps: [
      "Téléchargez {app} sur votre iPhone.",
      "Inscrivez-vous avec votre nom, votre langue et un enregistrement de votre voix.",
    ],
    stepWithId: "Rouvrez cette invitation, ou saisissez {id} dans {add}.",
    step: "Demandez son ID, puis saisissez-le dans {add}.",
    addSomeone: "Ajouter quelqu'un",
    readIn: "Lire en",
    help: "Aide",
    privacy: "Confidentialité",
    terms: "Conditions",
  },
  pt: {
    name: "Português",
    heading: "Convidaram você para o {app}",
    invitedBy: "Convite de",
    promise: "Quebre a barreira do idioma. Seja ouvido com sua própria voz.",
    line: "Fale com qualquer pessoa. Você fala seu idioma. Elas ouvem o delas, com a sua voz.",
    get: "Baixe o {app} na App Store",
    open: "Abrir no {app}",
    platform: "Para iPhone, com iOS 18 ou posterior.",
    price: "Ouvir é grátis. Para enviar, experimente grátis por 7 dias e depois assine.",
    stepsTitle: "Como começar",
    steps: ["Baixe o {app} no seu iPhone.", "Cadastre-se com seu nome, seu idioma e uma gravação da sua voz."],
    stepWithId: "Abra este convite de novo ou digite {id} em {add}.",
    step: "Peça o ID da pessoa e digite em {add}.",
    addSomeone: "Adicionar alguém",
    readIn: "Ler em",
    help: "Ajuda",
    privacy: "Privacidade",
    terms: "Termos",
  },
  de: {
    name: "Deutsch",
    heading: "Du bist zu {app} eingeladen",
    invitedBy: "Einladung von",
    promise: "Überwinde die Sprachbarriere. Werde mit deiner eigenen Stimme gehört.",
    line: "Sprich mit allen. Du sprichst deine Sprache. Sie hören ihre, mit deiner Stimme.",
    get: "Lade {app} im App Store",
    open: "In {app} öffnen",
    platform: "Für iPhone, ab iOS 18.",
    price: "Zuhören ist kostenlos. Zum Senden 7 Tage gratis testen, danach abonnieren.",
    stepsTitle: "So fängst du an",
    steps: [
      "Lade {app} auf dein iPhone.",
      "Registriere dich mit deinem Namen, deiner Sprache und einer Aufnahme deiner Stimme.",
    ],
    stepWithId: "Öffne diese Einladung noch einmal oder gib {id} unter {add} ein.",
    step: "Frag nach der ID und gib sie unter {add} ein.",
    addSomeone: "Jemanden hinzufügen",
    readIn: "Lesen auf",
    help: "Hilfe",
    privacy: "Datenschutz",
    terms: "Bedingungen",
  },
  it: {
    name: "Italiano",
    heading: "Hai un invito per {app}",
    invitedBy: "Invito di",
    promise: "Abbatti la barriera della lingua. Fatti sentire con la tua voce.",
    line: "Parla con chiunque. Tu parli la tua lingua. Gli altri ti sentono nella loro, con la tua voce.",
    get: "Scarica {app} dall’App Store",
    open: "Apri in {app}",
    platform: "Per iPhone, con iOS 18 o successivo.",
    price: "Ascoltare è gratis. Per inviare, provalo gratis per 7 giorni, poi abbonati.",
    stepsTitle: "Come iniziare",
    steps: [
      "Scarica {app} sul tuo iPhone.",
      "Registrati con il tuo nome, la tua lingua e una registrazione della tua voce.",
    ],
    stepWithId: "Apri di nuovo questo invito, oppure scrivi {id} in {add}.",
    step: "Chiedi il suo ID e scrivilo in {add}.",
    addSomeone: "Aggiungi qualcuno",
    readIn: "Leggi in",
    help: "Aiuto",
    privacy: "Privacy",
    terms: "Termini",
  },
  nl: {
    name: "Nederlands",
    heading: "Je bent uitgenodigd voor {app}",
    invitedBy: "Uitnodiging van",
    promise: "Doorbreek de taalbarrière. Word gehoord met je eigen stem.",
    line: "Praat met iedereen. Jij spreekt je eigen taal. Zij horen de hunne, met jouw stem.",
    get: "Download {app} in de App Store",
    open: "Open in {app}",
    platform: "Voor iPhone, met iOS 18 of later.",
    price: "Luisteren is gratis. Om te versturen probeer je het 7 dagen gratis, daarna neem je een abonnement.",
    stepsTitle: "Zo begin je",
    steps: ["Download {app} op je iPhone.", "Meld je aan met je naam, je taal en een opname van je stem."],
    stepWithId: "Open deze uitnodiging opnieuw, of typ {id} bij {add}.",
    step: "Vraag om hun ID en typ het bij {add}.",
    addSomeone: "Voeg iemand toe",
    readIn: "Lezen in",
    help: "Hulp",
    privacy: "Privacy",
    terms: "Voorwaarden",
  },
  pl: {
    name: "Polski",
    heading: "Masz zaproszenie do {app}",
    invitedBy: "Zaproszenie od",
    promise: "Przełam barierę językową. Niech słyszą cię twoim własnym głosem.",
    line: "Rozmawiaj z każdym. Mówisz w swoim języku. Inni słyszą cię w swoim, twoim głosem.",
    get: "Pobierz {app} z App Store",
    open: "Otwórz w {app}",
    platform: "Na iPhone’a z iOS 18 lub nowszym.",
    price: "Słuchanie jest bezpłatne. Aby wysyłać, wypróbuj za darmo przez 7 dni, a potem wykup subskrypcję.",
    stepsTitle: "Jak zacząć",
    steps: ["Pobierz {app} na iPhone’a.", "Zarejestruj się, podając imię, język i nagranie swojego głosu."],
    stepWithId: "Otwórz to zaproszenie ponownie albo wpisz {id} w {add}.",
    step: "Poproś o ID i wpisz je w {add}.",
    addSomeone: "Dodaj kogoś",
    readIn: "Czytaj w języku",
    help: "Pomoc",
    privacy: "Prywatność",
    terms: "Warunki",
  },
  ru: {
    name: "Русский",
    heading: "Вас пригласили в {app}",
    invitedBy: "Приглашение от",
    promise: "Преодолейте языковой барьер. Пусть вас слышат вашим собственным голосом.",
    line: "Говорите с кем угодно. Вы говорите на своём языке. Вас слышат на своём, вашим голосом.",
    get: "Скачайте {app} в App Store",
    open: "Открыть в {app}",
    platform: "Для iPhone с iOS 18 или новее.",
    price: "Слушать бесплатно. Чтобы отправлять, попробуйте бесплатно 7 дней, а затем оформите подписку.",
    stepsTitle: "Как начать",
    steps: ["Скачайте {app} на iPhone.", "Зарегистрируйтесь: укажите имя и язык и запишите свой голос."],
    stepWithId: "Снова откройте это приглашение или введите {id} в разделе «{add}».",
    step: "Попросите ID собеседника и введите его в разделе «{add}».",
    addSomeone: "Добавить собеседника",
    readIn: "Читать на языке",
    help: "Помощь",
    privacy: "Конфиденциальность",
    terms: "Условия",
  },
  uk: {
    name: "Українська",
    heading: "Вас запросили до {app}",
    invitedBy: "Запрошення від",
    promise: "Подолайте мовний бар'єр. Нехай вас чують вашим власним голосом.",
    line: "Говоріть із ким завгодно. Ви говорите своєю мовою. Вас чують своєю, вашим голосом.",
    get: "Завантажте {app} з App Store",
    open: "Відкрити в {app}",
    platform: "Для iPhone з iOS 18 або новішою.",
    price: "Слухати безкоштовно. Щоб надсилати, спробуйте безкоштовно 7 днів, а потім оформіть підписку.",
    stepsTitle: "Як почати",
    steps: ["Завантажте {app} на iPhone.", "Зареєструйтеся: вкажіть ім’я та мову й запишіть свій голос."],
    stepWithId: "Знову відкрийте це запрошення або введіть {id} у розділі «{add}».",
    step: "Попросіть ID співрозмовника й введіть його в розділі «{add}».",
    addSomeone: "Додати співрозмовника",
    readIn: "Читати мовою",
    help: "Допомога",
    privacy: "Конфіденційність",
    terms: "Умови",
  },
  tr: {
    name: "Türkçe",
    heading: "{app} için bir davetin var",
    invitedBy: "Davet eden",
    promise: "Dil engelini aş. Kendi sesinle duyul.",
    line: "Herkesle konuş. Sen kendi dilini konuşursun. Onlar kendi dillerinde, senin sesinle duyar.",
    get: "{app} uygulamasını App Store’dan indir",
    open: "{app} uygulamasında aç",
    platform: "iPhone için, iOS 18 veya sonrası.",
    price: "Dinlemek ücretsiz. Göndermek için 7 gün ücretsiz dene, sonra abone ol.",
    stepsTitle: "Nasıl başlanır",
    steps: ["{app} uygulamasını iPhone’una indir.", "Adın, dilin ve sesinin bir kaydıyla kaydol."],
    stepWithId: "Bu daveti yeniden aç ya da {add} bölümüne {id} yaz.",
    step: "Kimliğini iste ve {add} bölümüne yaz.",
    addSomeone: "Birini ekle",
    readIn: "Şu dilde oku",
    help: "Yardım",
    privacy: "Gizlilik",
    terms: "Koşullar",
  },
  ar: {
    name: "العربية",
    dir: "rtl",
    heading: "دعوة إلى {app}",
    invitedBy: "دعوة من",
    promise: "اكسر حاجز اللغة. ليسمعك الناس بصوتك أنت.",
    line: "تحدّث مع أي شخص. أنت تتكلم بلغتك، وهم يسمعونك بلغتهم، بصوتك.",
    get: "حمّل {app} من App Store",
    open: "افتح في {app}",
    platform: "لأجهزة iPhone، بنظام iOS 18 أو أحدث.",
    price: "الاستماع مجاني. للإرسال، جرّبه مجانًا لمدة 7 أيام، ثم اشترك.",
    stepsTitle: "كيف تبدأ",
    steps: ["حمّل {app} على iPhone.", "سجّل باسمك ولغتك وتسجيل لصوتك."],
    stepWithId: "افتح هذه الدعوة مرة أخرى، أو اكتب {id} في {add}.",
    step: "اطلب معرّفه واكتبه في {add}.",
    addSomeone: "إضافة شخص",
    readIn: "اقرأ بلغة",
    help: "المساعدة",
    privacy: "الخصوصية",
    terms: "الشروط",
  },
  hi: {
    name: "हिन्दी",
    heading: "आपको {app} का न्योता मिला है",
    invitedBy: "न्योता भेजने वाले",
    promise: "भाषा की दीवार तोड़िए। अपनी ही आवाज़ में सुने जाइए।",
    line: "किसी से भी बात कीजिए। आप अपनी भाषा बोलते हैं। वे अपनी भाषा में सुनते हैं, आपकी आवाज़ में।",
    get: "App Store से {app} डाउनलोड करें",
    open: "{app} में खोलें",
    platform: "iPhone के लिए, iOS 18 या उसके बाद के वर्शन पर।",
    price: "सुनना मुफ़्त है। भेजने के लिए 7 दिन मुफ़्त आज़माएँ, फिर सब्सक्राइब करें।",
    stepsTitle: "शुरू कैसे करें",
    steps: [
      "अपने iPhone पर {app} डाउनलोड करें।",
      "अपने नाम, अपनी भाषा और अपनी आवाज़ की एक रिकॉर्डिंग के साथ साइन अप करें।",
    ],
    stepWithId: "यह न्योता फिर से खोलें, या {add} में {id} लिखें।",
    step: "उनकी ID पूछें और {add} में लिखें।",
    addSomeone: "किसी को जोड़ें",
    readIn: "इस भाषा में पढ़ें",
    help: "मदद",
    privacy: "निजता",
    terms: "शर्तें",
  },
  zh: {
    name: "中文",
    htmlLang: "zh-Hans",
    heading: "你收到了 {app} 的邀请",
    invitedBy: "邀请人",
    promise: "打破语言障碍。用你自己的声音被听见。",
    line: "和任何人交谈。你说你的语言，对方听到他们的语言，而且是你的声音。",
    get: "从 App Store 下载 {app}",
    open: "在 {app} 中打开",
    platform: "适用于 iPhone，需要 iOS 18 或更高版本。",
    price: "收听免费。发送消息可免费试用 7 天，之后订阅。",
    stepsTitle: "如何开始",
    steps: ["在你的 iPhone 上下载 {app}。", "用你的名字、你的语言和一段你的录音注册。"],
    stepWithId: "再次打开这个邀请，或在“{add}”中输入 {id}。",
    step: "问对方要 ID，然后在“{add}”中输入。",
    addSomeone: "添加联系人",
    readIn: "阅读语言",
    help: "帮助",
    privacy: "隐私",
    terms: "条款",
  },
  ja: {
    name: "日本語",
    heading: "{app} への招待が届きました",
    invitedBy: "招待した人",
    promise: "言葉の壁を越えよう。あなた自身の声で届けよう。",
    line: "誰とでも話せます。あなたは自分の言語で話し、相手は自分の言語で、あなたの声で聞きます。",
    get: "App Store で {app} を入手",
    open: "{app} で開く",
    platform: "iPhone 用。iOS 18 以降が必要です。",
    price: "聞くのは無料です。送るには、7 日間の無料体験のあとサブスクリプションに登録してください。",
    stepsTitle: "はじめかた",
    steps: ["iPhone に {app} をダウンロードします。", "名前、話す言語、声の録音で登録します。"],
    stepWithId: "この招待をもう一度開くか、「{add}」で {id} を入力します。",
    step: "相手の ID を聞いて、「{add}」で入力します。",
    addSomeone: "相手を追加",
    readIn: "表示する言語",
    help: "ヘルプ",
    privacy: "プライバシー",
    terms: "利用規約",
  },
  ko: {
    name: "한국어",
    heading: "{app} 초대장이 도착했어요",
    invitedBy: "초대한 사람",
    promise: "언어의 장벽을 넘으세요. 당신의 목소리 그대로 전하세요.",
    line: "누구와도 대화하세요. 당신은 당신의 언어로 말하고, 상대는 자신의 언어로, 당신의 목소리로 듣습니다.",
    get: "App Store에서 {app} 받기",
    open: "{app}에서 열기",
    platform: "iPhone용, iOS 18 이상.",
    price: "듣기는 무료예요. 보내려면 7일 무료 체험 후 구독하세요.",
    stepsTitle: "시작하는 방법",
    steps: ["iPhone에 {app} 앱을 받으세요.", "이름, 사용하는 언어, 목소리 녹음으로 가입하세요."],
    stepWithId: "이 초대를 다시 열거나, {add}에 ID({id})를 입력하세요.",
    step: "상대의 ID를 물어보고 {add}에 입력하세요.",
    addSomeone: "사람 추가",
    readIn: "다른 언어로 보기",
    help: "도움말",
    privacy: "개인정보",
    terms: "약관",
  },
  id: {
    name: "Bahasa Indonesia",
    heading: "Kamu diundang ke {app}",
    invitedBy: "Undangan dari",
    promise: "Dobrak batasan bahasa. Didengar dengan suaramu sendiri.",
    line: "Bicara dengan siapa saja. Kamu bicara dalam bahasamu. Mereka mendengar dalam bahasa mereka, dengan suaramu.",
    get: "Unduh {app} di App Store",
    open: "Buka di {app}",
    platform: "Untuk iPhone, dengan iOS 18 atau yang lebih baru.",
    price: "Mendengarkan gratis. Untuk mengirim, coba gratis 7 hari, lalu berlangganan.",
    stepsTitle: "Cara memulai",
    steps: ["Unduh {app} di iPhone-mu.", "Daftar dengan namamu, bahasamu, dan rekaman suaramu."],
    stepWithId: "Buka undangan ini lagi, atau ketik {id} di {add}.",
    step: "Minta ID-nya, lalu ketik di {add}.",
    addSomeone: "Tambahkan seseorang",
    readIn: "Baca dalam",
    help: "Bantuan",
    privacy: "Privasi",
    terms: "Ketentuan",
  },
  vi: {
    name: "Tiếng Việt",
    heading: "Bạn được mời dùng {app}",
    invitedBy: "Lời mời từ",
    promise: "Phá bỏ rào cản ngôn ngữ. Được lắng nghe bằng chính giọng của bạn.",
    line: "Trò chuyện với bất kỳ ai. Bạn nói ngôn ngữ của bạn. Họ nghe bằng ngôn ngữ của họ, với giọng của bạn.",
    get: "Tải {app} trên App Store",
    open: "Mở trong {app}",
    platform: "Dành cho iPhone, iOS 18 trở lên.",
    price: "Nghe miễn phí. Để gửi, hãy dùng thử miễn phí 7 ngày, sau đó đăng ký gói.",
    stepsTitle: "Cách bắt đầu",
    steps: ["Tải {app} về iPhone của bạn.", "Đăng ký bằng tên, ngôn ngữ của bạn và một bản ghi giọng nói của bạn."],
    stepWithId: "Mở lại lời mời này, hoặc nhập {id} trong {add}.",
    step: "Hỏi ID của họ rồi nhập trong {add}.",
    addSomeone: "Thêm người",
    readIn: "Đọc bằng",
    help: "Trợ giúp",
    privacy: "Quyền riêng tư",
    terms: "Điều khoản",
  },
  sw: {
    name: "Kiswahili",
    heading: "Umealikwa kwenye {app}",
    invitedBy: "Mwaliko kutoka kwa",
    promise: "Vunja kizuizi cha lugha. Sikika kwa sauti yako mwenyewe.",
    line: "Ongea na mtu yeyote. Unazungumza lugha yako. Wao wanasikia lugha yao, kwa sauti yako.",
    get: "Pakua {app} kwenye App Store",
    open: "Fungua kwenye {app}",
    platform: "Kwa iPhone, yenye iOS 18 au mpya zaidi.",
    price: "Kusikiliza ni bure. Ili kutuma, jaribu bure kwa siku 7, kisha ulipie usajili.",
    stepsTitle: "Jinsi ya kuanza",
    steps: ["Pakua {app} kwenye iPhone yako.", "Jisajili kwa jina lako, lugha yako na rekodi ya sauti yako."],
    stepWithId: "Fungua mwaliko huu tena, au andika {id} kwenye {add}.",
    step: "Omba kitambulisho chake, kisha ukiandike kwenye {add}.",
    addSomeone: "Ongeza mtu",
    readIn: "Soma kwa",
    help: "Msaada",
    privacy: "Faragha",
    terms: "Masharti",
  },
  yo: {
    name: "Yorùbá",
    heading: "A pè ọ́ wá sí {app}",
    invitedBy: "Ìpè láti ọ̀dọ̀",
    promise: "Wó ògiri èdè lulẹ̀. Jẹ́ kí wọ́n gbọ́ ọ ní ohùn ara rẹ.",
    line: "Bá ẹnikẹ́ni sọ̀rọ̀. O ń sọ èdè rẹ. Wọ́n ń gbọ́ tiwọn, ní ohùn rẹ.",
    get: "Gba {app} lórí App Store",
    open: "Ṣí i nínú {app}",
    platform: "Fún iPhone, pẹ̀lú iOS 18 tàbí èyí tó tẹ̀lé e.",
    price: "Gbígbọ́ jẹ́ ọ̀fẹ́. Láti fi ránṣẹ́, gbìyànjú rẹ̀ lọ́fẹ̀ẹ́ fún ọjọ́ 7, lẹ́yìn náà sanwó oṣooṣù.",
    stepsTitle: "Bí o ṣe lè bẹ̀rẹ̀",
    steps: ["Gba {app} sórí iPhone rẹ.", "Forúkọ sílẹ̀ pẹ̀lú orúkọ rẹ, èdè rẹ àti ohùn rẹ tí o gbà sílẹ̀."],
    stepWithId: "Ṣí ìpè yìí lẹ́ẹ̀kan sí i, tàbí tẹ {id} sínú {add}.",
    step: "Béèrè ID wọn, kí o sì tẹ̀ ẹ́ sínú {add}.",
    addSomeone: "Fi ẹnìkan kún un",
    readIn: "Kà á ní",
    help: "Ìrànlọ́wọ́",
    privacy: "Àṣírí",
    terms: "Àwọn òfin",
  },
  ha: {
    name: "Hausa",
    heading: "An gayyace ku zuwa {app}",
    invitedBy: "Gayyata daga",
    promise: "Ku karya shingen harshe. A ji ku da muryarku ta kanku.",
    line: "Ku yi magana da kowa. Kuna magana da harshenku. Su kuma suna ji da nasu, da muryarku.",
    get: "Sauke {app} a App Store",
    open: "Buɗe a {app}",
    platform: "Don iPhone, mai iOS 18 ko sabo.",
    price: "Saurara kyauta ne. Don aikawa, gwada kyauta na kwana 7, sannan ku biya kuɗin wata-wata.",
    stepsTitle: "Yadda za a fara",
    steps: ["Sauke {app} a iPhone ɗinku.", "Ku yi rajista da sunanku, harshenku da rikodin muryarku."],
    stepWithId: "Ku sake buɗe wannan gayyatar, ko ku rubuta {id} a {add}.",
    step: "Ku tambayi ID ɗinsu, sannan ku rubuta shi a {add}.",
    addSomeone: "Ƙara wani",
    readIn: "Karanta da",
    help: "Taimako",
    privacy: "Sirri",
    terms: "Sharuɗɗa",
  },
};

export type InviteLanguage = { tag: string; name: string; htmlLang: string };

// Every language an invitation can be in, for the list at the foot of the
// page and for choosing one from the browser's.
export const INVITE_LANGUAGES: InviteLanguage[] = Object.entries(INVITE).map(([tag, words]) => ({
  tag,
  name: words.name,
  htmlLang: words.htmlLang ?? tag,
}));

// The name in place of {app}.
export function withName(text: string): string {
  return text.replaceAll("{app}", APP_NAME);
}

// An ID as the app checks it (Core/Account/Profile.swift, Handles): 3 to 20
// letters, numbers, dots and underscores. A path with anything else names
// nobody, and the page says nothing of who invited.
const ID = /^[a-z0-9._]{3,20}$/;

// The inviter's ID in an invitation's path: /i/<language>/<ID>, or
// /add/<ID> from a QR code.
export function idFromPath(path: string): string | null {
  const parts = path.split("/").filter(Boolean);
  let raw: string | undefined;
  if (parts[0] === "i" && parts.length === 3) raw = parts[2];
  if (parts[0] === "add" && parts.length === 2) raw = parts[1];
  if (!raw) return null;
  let id: string;
  try {
    id = decodeURIComponent(raw).toLowerCase().replace(/^@/, "");
  } catch {
    return null;
  }
  return ID.test(id) ? id : null;
}

// The invitation's language from the browser's, for a QR code's /add/<ID>:
// the first of the visitor's languages that an invitation can be in.
export function languageFor(preferred: readonly string[]): string {
  for (const tag of preferred) {
    const base = tag.toLowerCase().split("-")[0];
    if (base in INVITE) return base;
  }
  return "en";
}

// What a link to an invitation shows in a chat: the heading and the promise
// in its language, over a picture with no words (app/i/og.png). Never in a
// search engine: the address names a person.
export function inviteMetadata(lang: string): Metadata {
  const words = INVITE[lang];
  const title = withName(words.heading);
  const image = { url: "/i/og.png", width: 1200, height: 630, alt: title };
  return {
    title,
    description: words.promise,
    robots: { index: false },
    openGraph: { title, description: words.promise, type: "website", images: [image] },
    twitter: { card: "summary_large_image", title, description: words.promise, images: [image] },
    // Safari's banner on an iPhone: Get, or Open where the app is installed.
    ...(APP_STORE_ID ? { itunes: { appId: APP_STORE_ID } } : {}),
  };
}

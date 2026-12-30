// Package config reads the server's settings from environment variables.
package config

import (
	"os"
	"strconv"
	"time"
)

type Config struct {
	HTTPAddr    string
	DatabaseURL string
	AudioDir    string
	VoicesDir   string // users' kept voice samples, apart from job audio
	MessagesDir string // the audio of room messages
	ReportsDir  string // copies of reported recordings, until each report is closed
	LinksDir    string // what listening links play (ADR 0042)
	ModelsDir   string

	// Cloudflare R2 (ADR 0040), for voices, messages and reports in place of
	// the three directories above: the account's ID, the bucket, and an API
	// token's key pair, which is secret. All or none.
	R2AccountID       string
	R2Bucket          string
	R2AccessKeyID     string
	R2SecretAccessKey string

	Workers int

	// JobLease is how long a worker may go without a heartbeat before its
	// job is given to another. SweepInterval is how often that is checked.
	JobLease      time.Duration
	SweepInterval time.Duration

	// FakeFailAttempts makes the fake provider fail the first N attempts of
	// every job, to watch retries happen. 0 in normal use.
	FakeFailAttempts int

	// TranscribeEngine names the service that transcribes recordings the
	// phones send: "groq" for Whisper large-v3 on Groq, or "fake", which
	// answers every recording with the same sentence. A Groq key on its own
	// chooses "groq"; with no key and no engine named, it is "fake".
	TranscribeEngine string
	// GroqAPIKey is secret, like the other keys: server/.env. GroqModel
	// picks one of Groq's Whisper models; empty for whisper-large-v3.
	GroqAPIKey string
	GroqModel  string

	// VoiceEngine names the engine that speaks in users' voices: "fish" for
	// Fish Audio; "fake", which answers with beeps, for development; or
	// empty for none, in which case requests to speak are refused and the
	// phones use their own voices. A Fish Audio key on its own chooses "fish".
	VoiceEngine string

	// FishAudioAPIKey is secret: it lives in server/.env, which git ignores.
	// FishAudioModel picks one of their models; empty for their default.
	FishAudioAPIKey string
	FishAudioModel  string

	// TranslateEngine names the service that translates room messages:
	// "google" for Google Cloud Translation; "azure" for Azure AI
	// Translator; "fake", which marks the text with the language instead,
	// for development; or empty for none, in which case messages reach only
	// listeners of the language they were said in. A key on its own chooses
	// its engine.
	TranslateEngine string
	// GoogleTranslateKey is secret, like the Fish Audio key: server/.env.
	GoogleTranslateKey string
	// AzureTranslatorKey is secret too. AzureTranslatorRegion is the
	// resource's location from its Keys and Endpoint page.
	AzureTranslatorKey    string
	AzureTranslatorRegion string

	// AppleAudience is the iOS app's bundle ID, which Sign in with Apple
	// writes into every identity token it issues for the app.
	AppleAudience string
	// GoogleClientID is the "web" OAuth client ID from the Google Cloud
	// project, which Google writes into the tokens it issues for the Android
	// app. Empty turns Sign in with Google off.
	GoogleClientID string
	// TestAccounts lists email addresses that sign in with a fixed code
	// instead of one sent by mail, as "address:code" pairs separated by
	// commas. Secret: server/.env. Empty for none.
	TestAccounts string

	// Push notifications to iPhones (ADR 0026): the path of the key file
	// from the developer account (AuthKey_<id>.p8), its key ID, and the
	// team's ID. AppleAudience, the bundle ID, is where they go. No file
	// turns iPhone notifications off.
	APNsKeyFile string
	APNsKeyID   string
	APNsTeamID  string
	// FCMServiceAccountFile is the path of the Firebase project's service
	// account key, for notifications to Android phones. Empty turns them off.
	// Both key files are secret, and kept outside the repository.
	FCMServiceAccountFile string

	// The Sign in with Apple key, for revoking a deleted account's sign-in
	// (ADR 0018); none means sign-ins are not revoked. Its team is APNsTeamID.
	AppleSignInKeyFile string
	AppleSignInKeyID   string

	// What one person may send in any 24 hours while no subscription is
	// required (ADR 0029): minutes of voice notes, and text messages.
	DailyVoiceMinutes int
	DailyTexts        int

	// What may be spent on each engine in a calendar month, in US dollars
	// (ADR 0039). Text, not numbers, so that main can refuse to start on a
	// mistake instead of quietly using a default. Empty for main's defaults.
	BudgetFish      string
	BudgetTranslate string
	BudgetGroq      string

	// ReportsNotifyHandle is the ID of the owner's account, whose phones are
	// told of each new report (ADR 0035) and of budgets running out. Empty
	// for no one.
	ReportsNotifyHandle string

	// RequireSubscription makes sending need the free week (ADR 0044) or a
	// subscription (BILLING=on, ADR 0034). Purchases are taken and recorded
	// either way. The trial's cap is counted over the whole week.
	RequireSubscription bool
	TrialVoiceMinutes   int
	TrialTexts          int
	// What a month's subscription includes, and how much of it can go in any
	// 24 hours (ADR 0041).
	SoloVoiceMinutes    int
	SoloTexts           int
	DuoVoiceMinutes     int // for the plan's two people together (ADR 0043)
	DuoTexts            int
	PlanDayVoiceMinutes int
	PlanDayTexts        int
}

// Load is called once from main. Nothing else in the server reads the
// environment, which keeps every other package testable with plain values.
func Load() Config {
	return Config{
		HTTPAddr: env("HTTP_ADDR", ":8080"),
		// No user or password: a Homebrew Postgres trusts local connections
		// and pgx defaults the user to the current OS user.
		DatabaseURL: env("DATABASE_URL", "postgres://localhost:5432/voice_translation?sslmode=disable"),
		AudioDir:    env("AUDIO_DIR", "data/audio"),
		VoicesDir:   env("VOICES_DIR", "data/voices"),
		MessagesDir: env("MESSAGES_DIR", "data/messages"),
		ReportsDir:  env("REPORTS_DIR", "data/reports"),
		LinksDir:    env("LINKS_DIR", "data/links"),
		ModelsDir:   env("MODELS_DIR", "data/models"),

		R2AccountID:       env("R2_ACCOUNT_ID", ""),
		R2Bucket:          env("R2_BUCKET", ""),
		R2AccessKeyID:     env("R2_ACCESS_KEY_ID", ""),
		R2SecretAccessKey: env("R2_SECRET_ACCESS_KEY", ""),

		Workers: envInt("WORKERS", 4),

		JobLease:      envDuration("JOB_LEASE", 2*time.Minute),
		SweepInterval: envDuration("SWEEP_INTERVAL", 30*time.Second),

		FakeFailAttempts: envInt("FAKE_FAIL_ATTEMPTS", 0),

		TranscribeEngine: env("TRANSCRIBE_ENGINE", ""),
		GroqAPIKey:       env("GROQ_API_KEY", ""),
		GroqModel:        env("GROQ_MODEL", ""),

		VoiceEngine:     env("VOICE_ENGINE", ""),
		FishAudioAPIKey: env("FISH_AUDIO_API_KEY", ""),
		FishAudioModel:  env("FISH_AUDIO_MODEL", ""),

		TranslateEngine:    env("TRANSLATE_ENGINE", ""),
		GoogleTranslateKey: env("GOOGLE_TRANSLATE_KEY", ""),

		AzureTranslatorKey:    env("AZURE_TRANSLATOR_KEY", ""),
		AzureTranslatorRegion: env("AZURE_TRANSLATOR_REGION", "global"),

		AppleAudience:  env("APPLE_AUDIENCE", "com.pelumi.shinar"),
		GoogleClientID: env("GOOGLE_CLIENT_ID", ""),
		TestAccounts:   env("TEST_ACCOUNTS", ""),

		APNsKeyFile:           env("APNS_KEY_FILE", ""),
		APNsKeyID:             env("APNS_KEY_ID", ""),
		APNsTeamID:            env("APNS_TEAM_ID", "4USZRKF452"),
		FCMServiceAccountFile: env("FCM_SERVICE_ACCOUNT_FILE", ""),
		AppleSignInKeyFile:    env("APPLE_SIGNIN_KEY_FILE", ""),
		AppleSignInKeyID:      env("APPLE_SIGNIN_KEY_ID", ""),

		DailyVoiceMinutes: envInt("DAILY_VOICE_MINUTES", 10),
		DailyTexts:        envInt("DAILY_TEXT_MESSAGES", 100),

		BudgetFish:      env("BUDGET_FISH_USD", ""),
		BudgetTranslate: env("BUDGET_TRANSLATE_USD", ""),
		BudgetGroq:      env("BUDGET_GROQ_USD", ""),

		ReportsNotifyHandle: env("REPORTS_NOTIFY_HANDLE", ""),

		RequireSubscription: env("BILLING", "") == "on",
		TrialVoiceMinutes:   envInt("TRIAL_VOICE_MINUTES", 10),
		TrialTexts:          envInt("TRIAL_TEXT_MESSAGES", 50),
		SoloVoiceMinutes:    envInt("SOLO_VOICE_MINUTES", 60),
		SoloTexts:           envInt("SOLO_TEXT_MESSAGES", 500),
		DuoVoiceMinutes:     envInt("DUO_VOICE_MINUTES", 120),
		DuoTexts:            envInt("DUO_TEXT_MESSAGES", 1000),
		PlanDayVoiceMinutes: envInt("PLAN_DAILY_VOICE_MINUTES", 5),
		PlanDayTexts:        envInt("PLAN_DAILY_TEXT_MESSAGES", 50),
	}
}

func envInt(key string, fallback int) int {
	n, err := strconv.Atoi(os.Getenv(key))
	if err != nil || n < 1 {
		return fallback
	}
	return n
}

// envDuration reads a value such as "30s" or "2m".
func envDuration(key string, fallback time.Duration) time.Duration {
	d, err := time.ParseDuration(os.Getenv(key))
	if err != nil || d <= 0 {
		return fallback
	}
	return d
}

func env(key, fallback string) string {
	if v := os.Getenv(key); v != "" {
		return v
	}
	return fallback
}

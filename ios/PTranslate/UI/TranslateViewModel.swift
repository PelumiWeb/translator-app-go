import Foundation
import Observation

enum RecordingPhase {
    case idle
    case recording
    case working
}

/// Where a run is, in more detail than `RecordingPhase`; the screen words each one.
enum InterpreterStage: Equatable {
    case idle
    case recording
    case preparingAudio
    case uploading
    case queued
    case transcribing
    case reconnecting
    case downloadingLanguage
    case translating
    case preparingSpeech
    case speaking(SpeechVoice)
    case done
    case failed
}

@MainActor
@Observable
final class TranslateViewModel {
    private(set) var phase = RecordingPhase.idle
    private(set) var stage = InterpreterStage.idle

    /// When the recording in progress began; the screen counts up from it.
    private(set) var recordingStarted: Date?

    /// What was said, in the source language.
    private(set) var text = ""

    /// The same, in the target language. Empty until translated.
    private(set) var translation = ""

    /// The translation, spoken in the user's own voice, once it has been: for them to share. Nil when it was the
    /// phone's voice, or nothing was spoken.
    var ownVoice: (audio: PCMAudio, language: Language)? {
        guard let audio = spoken.audio, let language = spoken.language else { return nil }
        return (audio, language)
    }

    var canShareVoice: Bool { ownVoice != nil }

    /// Where the last transcript came from and how long it took.
    private(set) var details: String?

    /// Why the result came from where it did, when that needs saying.
    private(set) var routing: String?

    private(set) var error: String?
    private(set) var route: TranscriptionRoute

    private(set) var source = Language.english
    private(set) var target = Language.spanish

    /// Empty until `loadLanguages` has run.
    private(set) var sourceLanguages: [Language] = []
    private(set) var targetLanguages: [Language] = []

    /// False on a phone that cannot run Whisper (`WhisperSupport`): every recording goes to the server, and there
    /// is no route to choose or model to download.
    let onDeviceAvailable: Bool

    /// The on-device speech model: missing, downloading, ready or failed.
    var model: ModelState { models.state }

    /// This phone's measured speed as a real-time factor, or nil if it has not been measured.
    var deviceSpeed: Double? { speed.realTimeFactor }

    var measuringSpeed: Bool { speed.measuring }

    /// True when `deviceSpeed` is over the limit the automatic route allows.
    var deviceTooSlow: Bool {
        deviceSpeed.map { $0 > thresholds.maxRealTimeFactor } ?? false
    }

    /// The work the last tap started, the model download, and the speed measurement. Tests wait on them.
    @ObservationIgnored private(set) var work: Task<Void, Never>?
    @ObservationIgnored private(set) var download: Task<Void, Never>?
    @ObservationIgnored private(set) var measurement: Task<Void, Never>?
    @ObservationIgnored private(set) var stopping: Task<Void, Never>?
    /// Making the spoken translation into a file to share.
    @ObservationIgnored private(set) var sharing: Task<Void, Never>?
    /// The server is making a listening link.
    private(set) var makingLink = false

    @ObservationIgnored private let recorder: any AudioRecorder
    @ObservationIgnored private let pipeline: SpeechTranslationPipeline
    @ObservationIgnored private let translator: any Translator
    @ObservationIgnored private let spoken: SpokenClip
    @ObservationIgnored private let makeLink: (_ jobID: String) async throws -> ListeningLink
    @ObservationIgnored private let models: any ModelInstaller
    @ObservationIgnored private let routeSetting: RouteSetting
    @ObservationIgnored private let speed: any DeviceSpeed
    @ObservationIgnored private let thresholds: FallbackThresholds
    @ObservationIgnored private let requestMicrophone: () async -> Bool
    @ObservationIgnored private let maxRecording: Duration
    @ObservationIgnored private let now: () -> Duration

    @ObservationIgnored private var recording: (any Recording)?
    @ObservationIgnored private var autoStop: Task<Void, Never>?

    /// - Parameter now: a clock for timing transcriptions, as time since any fixed point.
    init(
        recorder: any AudioRecorder,
        pipeline: SpeechTranslationPipeline,
        translator: any Translator,
        models: any ModelInstaller,
        route: RouteSetting,
        speed: any DeviceSpeed,
        onDeviceAvailable: Bool = true,
        thresholds: FallbackThresholds = FallbackThresholds(),
        requestMicrophone: @escaping () async -> Bool,
        spoken: SpokenClip = SpokenClip(),
        makeLink: @escaping (_ jobID: String) async throws -> ListeningLink = { _ in throw CancellationError() },
        maxRecording: Duration = .seconds(30),
        now: @escaping () -> Duration = { clockOrigin.duration(to: .now) }
    ) {
        self.recorder = recorder
        self.spoken = spoken
        self.makeLink = makeLink
        self.pipeline = pipeline
        self.translator = translator
        self.models = models
        routeSetting = route
        self.route = route.current
        self.speed = speed
        self.onDeviceAvailable = onDeviceAvailable
        self.thresholds = thresholds
        self.requestMicrophone = requestMicrophone
        self.maxRecording = maxRecording
        self.now = now
    }

    isolated deinit {
        recording?.cancel() // let go of the microphone if the screen goes away
        autoStop?.cancel()
        work?.cancel()
        sharing?.cancel()
    }

    /// The one button: starts a recording, or stops it and sends it off.
    func recordTapped() {
        switch phase {
        case .idle:
            work = Task { await startRecording() }
        case .recording:
            let startedAt = now()
            work = Task { await stopAndProcess(startedAt: startedAt) }
        case .working:
            break
        }
    }

    /// Makes the translation spoken in the user's voice into an audio file, then hands it to `present` to share.
    func shareVoiceTapped(present: @escaping @MainActor (URL) -> Void) {
        guard let voice = ownVoice else { return }
        sharing?.cancel()
        sharing = Task {
            do {
                present(try await voice.audio.m4aFile(named: VoiceSharing.fileName(voice.language)))
            } catch is CancellationError {
            } catch {
                self.error = String(localized: "Your voice couldn't be shared just now.")
            }
        }
    }

    /// Makes a listening link of the translation spoken in the user's voice, or takes the one made before, then hands
    /// `present` the message that goes with it, in the listener's language, and the page's address.
    func shareLinkTapped(present: @escaping @MainActor (String, URL) -> Void) {
        guard let voice = ownVoice, let jobID = spoken.jobID, !makingLink else { return }
        error = nil
        makingLink = true
        sharing?.cancel()
        sharing = Task {
            defer { makingLink = false }
            do {
                let made = spoken.link.flatMap { $0.expiresAt > .now ? $0 : nil }
                let link = if let made { made } else { try await makeLink(jobID) }
                // A new recording may have begun meanwhile, and this is no longer what is on the screen.
                guard !Task.isCancelled, spoken.jobID == jobID, let token = link.token else { return }
                spoken.link = link
                present(listeningMessage(in: voice.language), listeningPage(token: token, in: voice.language))
            } catch is CancellationError {
            } catch {
                self.error = Self.linkRefusal((error as? BackendError)?.code)
            }
        }
    }

    private static func linkRefusal(_ code: String?) -> String {
        switch code {
        case "speech_not_found": String(localized: "This is too old for a link now. Say it again, or send the audio file.")
        case "link_limit_reached": String(localized: "You've made as many links as one day allows. Send the audio file instead, or try again tomorrow.")
        default: String(localized: "The link couldn't be made just now. Try again, or send the audio file.")
        }
    }

    /// Throws the recording in progress away, as if it never began: nothing is written down or translated.
    func cancelTapped() {
        guard phase == .recording else { return }
        discardRecording()
    }

    /// Throws the recording in progress away and starts a new one at once, after a false start.
    func startOverTapped() {
        guard phase == .recording else { return }
        discardRecording()
        work = Task { await startRecording() }
    }

    private func discardRecording() {
        recording?.cancel()
        recording = nil
        autoStop?.cancel()
        autoStop = nil
        recordingStarted = nil
        phase = .idle
        stage = .idle
    }

    /// The choice of route: automatic, this device, or the server. Not during a recording: the next result must
    /// come from the route that was showing when it was made.
    func routeSelected(_ selected: TranscriptionRoute) {
        guard phase == .idle, onDeviceAvailable || selected == .cloud else { return }
        routeSetting.current = selected
        route = selected
    }

    /// The languages can be changed only between recordings: a run uses the ones showing when it started.
    func sourceSelected(_ language: Language) {
        guard phase == .idle else { return }
        source = language
    }

    func targetSelected(_ language: Language) {
        guard phase == .idle else { return }
        target = language
    }

    /// Swaps the two languages, when each can take the other's place.
    func swapLanguagesTapped() {
        guard phase == .idle, sourceLanguages.contains(target), targetLanguages.contains(source) else { return }
        (source, target) = (target, source)
    }

    /// Stops the translation being spoken; the run then ends as usual.
    func stopSpeakingTapped() {
        guard case .speaking = stage else { return }
        stopping = Task { await pipeline.stopSpeaking() }
    }

    /// Fills the "From" and "To" lists. A language can be spoken only if Whisper transcribes it and the translator
    /// translates from it.
    func loadLanguages() async {
        let all = await translator.supportedLanguages
        sourceLanguages = all.filter(WhisperLanguages.supports)
        targetLanguages = all
    }

    func measureSpeedTapped() {
        guard !measuringSpeed else { return }
        measurement = Task { await speed.measureAgain() }
    }

    /// Starts, or after a failure continues, the download of the speech model.
    func downloadModelTapped() {
        guard onDeviceAvailable else { return }
        switch model {
        case .downloading, .verifying: return
        case .missing, .ready, .failed: break
        }
        download = Task {
            // A failure needs no handling here: the manager's state says what went wrong.
            _ = try? await models.ensureInstalled()
        }
    }

    private func startRecording() async {
        guard await requestMicrophone() else {
            error = String(localized: "Microphone permission is needed to record")
            return
        }
        // A second tap while iOS was asking for permission has already started one.
        guard phase == .idle else { return }

        do {
            recording = try recorder.start()
        } catch {
            self.error = error.localizedDescription
            return
        }
        phase = .recording
        stage = .recording
        recordingStarted = .now
        // A new recording clears the previous result but keeps the settings.
        text = ""
        translation = ""
        spoken.clear()
        details = nil
        routing = nil
        error = nil

        let limit = maxRecording
        autoStop = Task { [weak self] in
            try? await Task.sleep(for: limit)
            guard !Task.isCancelled, let self else { return }
            // Cleared first, so that stopping does not cancel this task, which goes on to run the pipeline.
            autoStop = nil
            await stopAndProcess(startedAt: now())
        }
    }

    private func stopAndProcess(startedAt: Duration) async {
        guard let finished = recording else { return }
        recording = nil
        autoStop?.cancel()
        autoStop = nil
        recordingStarted = nil
        phase = .working
        stage = .preparingAudio
        // Read once, so the whole run uses the languages chosen at this moment.
        let (source, target) = (source, target)

        let audio = finished.stop()
        guard audio.duration >= Self.minRecording else {
            finish(error: String(localized: "That was too short. Hold on a little longer"))
            return
        }

        do {
            for try await event in pipeline.process(audio, source: source, target: target) {
                show(event, audio: audio.duration, startedAt: startedAt, translating: source != target)
            }
            finish(error: nil)
        } catch {
            finish(error: error.localizedDescription)
        }
    }

    private func show(_ event: PipelineEvent, audio: Duration, startedAt: Duration, translating: Bool) {
        switch event {
        case .transcribing(let transcriptionStage):
            stage = transcriptionStage.interpreterStage
        case .partialTranscript(let partial):
            text = partial
        case .transcribed(let transcript):
            text = transcript.text
            details = Self.describe(transcript, audio: audio, elapsed: now() - startedAt)
            routing = transcript.note?.explanation
        case .downloadingLanguages:
            stage = .downloadingLanguage
        case .translating:
            stage = .translating
        case .translated(let translated):
            stage = .done
            // With the same language on both sides there is nothing to show twice.
            translation = translating ? translated : ""
        case .preparingSpeech:
            stage = .preparingSpeech
        case .speaking(let voice):
            stage = .speaking(voice)
        case .spoken:
            stage = .done
        case .speechFailed(let reason):
            // The translation is on screen; only the voice is missing.
            stage = .done
            error = reason
        }
    }

    /// For example "On device, 1.2 s for 4.0 s of audio (0.30x real time), confidence 0.87". The real-time factor
    /// is time taken divided by audio length: below 1 means faster than the speech itself.
    private static func describe(_ transcript: Transcript, audio: Duration, elapsed: Duration) -> String {
        let source = switch transcript.source {
        case .onDevice: "On device"
        case .cloud: "Cloud"
        }
        let seconds = elapsed / .seconds(1)
        let audioSeconds = audio / .seconds(1)
        let timing = String(
            format: "%.1f s for %.1f s of audio (%.2fx real time)",
            seconds, audioSeconds, seconds / audioSeconds
        )
        let confidence = transcript.confidence.map { String(format: ", confidence %.2f", $0) } ?? ""
        return "\(source), \(timing)\(confidence)"
    }

    private func finish(error: String?) {
        phase = .idle
        // With no new error, one already on screen stays: a result can be complete and still carry a note, such
        // as "could not be spoken".
        if let error {
            stage = .failed
            self.error = error
        } else if case .speaking = stage {
            stage = .done
        }
    }

    private static let minRecording = Duration.milliseconds(300)
}

/// The fixed point the default clock measures from.
private let clockOrigin = ContinuousClock.now

private extension RoutingNote {
    var explanation: String {
        switch self {
        case .noModel: "Sent to the server: there is no speech model on this device"
        case .slowDevice: "Sent to the server: this device is too slow for the model"
        case .lowConfidence: "Sent to the server: this device was not confident in its own result"
        case .noSpeechOnDevice: "Sent to the server: this device heard sound but found no words"
        case .garbledOnDevice: "Sent to the server: this device could not make out the speech"
        case .onDeviceFailed: "Sent to the server: the model on this device failed"
        case .cloudUnavailable: "This device's result was kept: the server could not be reached"
        }
    }
}

private extension TranscriptionStage {
    var interpreterStage: InterpreterStage {
        switch self {
        case .uploading: .uploading
        case .queued: .queued
        case .processing: .transcribing
        case .reconnecting: .reconnecting
        }
    }
}

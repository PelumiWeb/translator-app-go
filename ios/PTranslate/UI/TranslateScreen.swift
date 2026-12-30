import SwiftUI

/// Face to face: speak in one language, and it is said in another, in your own voice. Two halves, as the design lays
/// the phone between two people: the listener's in gold at the top, turned to face them, with the translation; the
/// speaker's in glaze at the bottom, with what they said, the record brick and a line saying what is happening, so the
/// screen never looks frozen. The two languages sit on the seam.
///
/// - Parameter hasOwnVoice: whether the user has recorded their voice, which changes some of the wording.
struct TranslateScreen: View {
    let viewModel: TranslateViewModel
    let hasOwnVoice: Bool

    var body: some View {
        InterpreterContent(
            state: InterpreterState(
                phase: viewModel.phase,
                stage: viewModel.stage,
                recordingStarted: viewModel.recordingStarted,
                text: viewModel.text,
                translation: viewModel.translation,
                error: viewModel.error,
                canShareVoice: viewModel.canShareVoice,
                makingLink: viewModel.makingLink,
                source: viewModel.source,
                target: viewModel.target,
                sourceLanguages: viewModel.sourceLanguages,
                targetLanguages: viewModel.targetLanguages
            ),
            hasOwnVoice: hasOwnVoice,
            actions: InterpreterActions(
                record: viewModel.recordTapped,
                cancel: viewModel.cancelTapped,
                startOver: viewModel.startOverTapped,
                shareLink: { viewModel.shareLinkTapped(present: VoiceSharing.present(message:link:)) },
                shareFile: { viewModel.shareVoiceTapped(present: VoiceSharing.present) },
                stopSpeaking: viewModel.stopSpeakingTapped,
                selectSource: { viewModel.sourceSelected($0) },
                selectTarget: { viewModel.targetSelected($0) },
                swap: viewModel.swapLanguagesTapped
            )
        )
        .task { await viewModel.loadLanguages() }
    }
}

/// What the interpreter shows, gathered so the view can be previewed without a view model.
struct InterpreterState {
    var phase: RecordingPhase
    var stage: InterpreterStage
    /// When the recording in progress began.
    var recordingStarted: Date?
    var text: String
    var translation: String
    var error: String?
    /// The translation has been spoken in the user's own voice, which can be shared.
    var canShareVoice = false
    /// A listening link is being made.
    var makingLink = false
    var source: Language
    var target: Language
    var sourceLanguages: [Language]
    var targetLanguages: [Language]
}

struct InterpreterActions {
    var record: () -> Void
    /// While recording: throw it away.
    var cancel: () -> Void = {}
    /// While recording: throw it away and record again.
    var startOver: () -> Void = {}
    /// Shares the translation spoken in the user's voice, as a link to listen to it.
    var shareLink: () -> Void = {}
    /// The same, as an audio file.
    var shareFile: () -> Void = {}
    var stopSpeaking: () -> Void
    var selectSource: (Language) -> Void
    var selectTarget: (Language) -> Void
    var swap: () -> Void
}

private enum Side: Identifiable {
    case source, target
    var id: Self { self }
}

private struct InterpreterContent: View {
    let state: InterpreterState
    let hasOwnVoice: Bool
    let actions: InterpreterActions

    @State private var picking: Side?
    @State private var sharing = false
    /// Room for half the language pill, which sits on the seam and grows with the text.
    @ScaledMetric(relativeTo: .subheadline) private var seamInset: CGFloat = 44

    private var idle: Bool { state.phase == .idle }

    private var speaking: Bool {
        if case .speaking = state.stage { true } else { false }
    }

    var body: some View {
        VStack(spacing: 0) {
            theirHalf
            yourHalf
        }
        .overlay {
            LanguageChips(
                source: state.source,
                target: state.target,
                enabled: idle,
                swapEnabled: state.sourceLanguages.contains(state.target) && state.targetLanguages.contains(state.source),
                onSourceTapped: { picking = .source },
                onTargetTapped: { picking = .target },
                onSwapTapped: actions.swap
            )
            .padding(.horizontal, 16)
        }
        .sensoryFeedback(trigger: state.stage) { old, new in
            // A light tap when recording starts, a confirmation when it stops, as the design asks.
            if new == .recording { return .impact(weight: .light) }
            if old == .recording { return .success }
            return nil
        }
        .sheet(item: $picking) { side in
            switch side {
            case .source:
                LanguagePicker(title: "You speak", options: state.sourceLanguages, selected: state.source, onSelect: actions.selectSource)
            case .target:
                LanguagePicker(title: "They hear", options: state.targetLanguages, selected: state.target, onSelect: actions.selectTarget)
            }
        }
    }

    /// The listener's half, in gold and turned to face them: their language in its own name, and the translation.
    private var theirHalf: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text(verbatim: state.target.ownName)
                    .textRole(.captionStrong)
                    .foregroundStyle(Palette.onGold.opacity(0.75))
                if !state.translation.isEmpty {
                    // Press and hold to copy it.
                    Text(state.translation)
                        .textRole(.faceLine)
                        .foregroundStyle(Palette.onGold)
                        .textSelection(.enabled)
                }
            }
            .environment(\.locale, Locale(identifier: state.target.tag))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.vertical, 24)
        }
        .defaultScrollAnchor(.bottom)
        // Before turning, the top is the seam's side.
        .padding(.top, seamInset)
        .rotationEffect(.degrees(180))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.gold.ignoresSafeArea(edges: .top))
        .accessibilityLabel(Text("They hear \(state.target.localName)"))
        .accessibilityElement(children: .contain)
    }

    /// The speaker's half, in glaze: what they said, the record brick at the bottom, and what is happening. With large
    /// text, or a long sentence, the half scrolls rather than running over the seam.
    private var yourHalf: some View {
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 0) {
                said
                Spacer(minLength: 16)
                controls
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    said
                    controls
                }
            }
            .defaultScrollAnchor(.bottom)
        }
        .padding(.horizontal, 24)
        .padding(.top, seamInset)
        .padding(.bottom, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.glaze.ignoresSafeArea(edges: .bottom))
    }

    /// What the speaker said, and what can be done with it.
    private var said: some View {
        VStack(alignment: .leading, spacing: 16) {
            if state.text.isEmpty && state.translation.isEmpty && state.stage == .idle {
                Text("What you say appears here. They read it at the top, and hear it in your voice.")
                    .textRole(.body)
                    .foregroundStyle(Palette.onGlaze2)
            }
            // Press and hold to copy it.
            if !state.text.isEmpty {
                Text(state.text)
                    .textRole(.transcript)
                    .foregroundStyle(Palette.onGlaze)
                    .textSelection(.enabled)
            }
            // From the moment it is heard, not only once it has been said to the end.
            if idle || speaking, state.canShareVoice {
                Button { sharing = true } label: {
                    Label(state.makingLink ? "Making the link…" : "Share in your voice", systemImage: "square.and.arrow.up")
                        .textRole(.previewStrong)
                        .foregroundStyle(Palette.onGlaze)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Palette.onGlaze.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .disabled(state.makingLink)
                .confirmationDialog("Share in your voice", isPresented: $sharing, titleVisibility: .visible) {
                    Button("Send a link", action: actions.shareLink)
                    Button("Send the audio file", action: actions.shareFile)
                } message: {
                    Text("Anyone who has the link can listen for 7 days, and sees your name and ID. You can stop it sooner in the You tab, under Listening links.")
                }
            }
            if let error = state.error {
                Label {
                    Text(error).textRole(.preview)
                } icon: {
                    Image(systemName: "info.circle")
                }
                .foregroundStyle(Palette.onGlaze)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The record brick and what is happening, with cancel and start over while recording.
    private var controls: some View {
        TimelineView(.periodic(from: state.recordingStarted ?? .now, by: 0.2)) { context in
            let elapsed = state.recordingStarted.map { Duration.seconds(context.date.timeIntervalSince($0)) } ?? .zero
            let words = words(elapsed: elapsed)
            // While recording, a false start can be thrown away: cancelled, or started over at once.
            let recording = state.phase == .recording
            HStack(spacing: 14) {
                RecordControl(
                    state: controlState,
                    label: controlLabel,
                    value: state.stage == .recording ? clock(elapsed) : nil,
                    enabled: state.phase != .working || speaking,
                    size: 72,
                    gold: true,
                    action: speaking ? actions.stopSpeaking : actions.record
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text(words.headline)
                        .textRole(.bodyStrong)
                        .monospacedDigit()
                    if let subline = words.subline {
                        Text(subline).textRole(.caption).foregroundStyle(Palette.onGlaze2)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityElement(children: .combine)
                Spacer(minLength: 0)
                if recording {
                    SlabButton(systemImage: "xmark", label: "Cancel", action: actions.cancel)
                    SlabButton(systemImage: "arrow.counterclockwise", label: "Start over", action: actions.startOver)
                }
            }
            .foregroundStyle(Palette.onGlaze)
        }
    }

    private var controlState: RecordControlState {
        switch state.stage {
        case .recording: .recording
        case .preparingSpeech: .preparingVoice
        case .speaking: .speaking
        case .idle, .done, .failed: .idle
        default: .working
        }
    }

    private var controlLabel: LocalizedStringKey {
        switch state.stage {
        case .recording: "Stop recording"
        case .speaking: "Stop speaking"
        case .preparingSpeech: "Preparing the voice"
        case .idle, .done, .failed: "Start recording"
        default: "Working"
        }
    }

    /// The headline and the line under it, for each stage of a run.
    private func words(elapsed: Duration) -> (headline: String, subline: String?) {
        let source = state.source.ownName
        let target = state.target.ownName
        switch state.stage {
        case .idle: return (String(localized: "Tap to speak"), String(localized: "You speak \(source). They hear \(target)."))
        case .recording: return (String(localized: "Listening · \(clock(elapsed))"), String(localized: "Tap to stop when you are done"))
        case .preparingAudio, .transcribing: return (String(localized: "Writing down what you said…"), String(localized: "Usually a second or two"))
        case .uploading: return (String(localized: "Writing down what you said…"), String(localized: "Sending it to the server"))
        case .queued: return (String(localized: "Writing down what you said…"), String(localized: "Waiting for the server"))
        case .reconnecting: return (String(localized: "Writing down what you said…"), String(localized: "Connection lost. Reconnecting"))
        case .downloadingLanguage: return (String(localized: "Getting \(target) ready…"), String(localized: "Only the first time"))
        case .translating: return (String(localized: "Translating into \(target)…"), nil)
        case .preparingSpeech: return (hasOwnVoice ? String(localized: "Preparing your voice…") : String(localized: "Preparing speech…"), String(localized: "Usually a few seconds"))
        case .speaking(.own): return (String(localized: "Speaking in your voice"), String(localized: "Tap to stop"))
        case .speaking(.phone):
            return (
                String(localized: "Speaking in the phone's voice"),
                hasOwnVoice ? String(localized: "Your voice could not be made this time") : String(localized: "Record your voice in the You tab to hear yourself")
            )
        case .speaking(.phoneAllowanceUsed(let allowance)):
            let why = switch allowance {
            case .trial: String(localized: "Your free week's minutes in your voice are used. Your voice comes back when your subscription starts.")
            case .month: String(localized: "This month's minutes in your voice are used. Your voice comes back when your subscription renews.")
            case .day: String(localized: "You've used the minutes in your voice that one day allows. Your voice comes back later.")
            }
            return (String(localized: "Speaking in the phone's voice"), why)
        case .done: return (String(localized: "Tap to speak again"), String(localized: "You speak \(source). They hear \(target)."))
        case .failed: return (String(localized: "Tap to try again"), nil)
        }
    }
}

#Preview("Preparing your voice") {
    InterpreterContent(
        state: InterpreterState(
            phase: .working, stage: .preparingSpeech,
            text: "Where can I buy a ticket for the night train to Seville?",
            translation: "¿Dónde puedo comprar un billete para el tren nocturno a Sevilla?",
            error: nil, source: .english, target: .spanish, sourceLanguages: [.english, .spanish],
            targetLanguages: [.english, .spanish]
        ),
        hasOwnVoice: true,
        actions: InterpreterActions(record: {}, stopSpeaking: {}, selectSource: { _ in }, selectTarget: { _ in }, swap: {})
    )
}

#Preview("Recording, with cancel and start over") {
    InterpreterContent(
        state: InterpreterState(
            phase: .recording, stage: .recording, recordingStarted: .now.addingTimeInterval(-4),
            text: "", translation: "",
            error: nil, source: .english, target: .spanish, sourceLanguages: [.english, .spanish],
            targetLanguages: [.english, .spanish]
        ),
        hasOwnVoice: true,
        actions: InterpreterActions(record: {}, stopSpeaking: {}, selectSource: { _ in }, selectTarget: { _ in }, swap: {})
    )
}

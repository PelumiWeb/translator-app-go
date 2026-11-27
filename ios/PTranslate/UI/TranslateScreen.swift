import SwiftUI

/// The interpreter: speak in one language, and it is said in another, in your own voice. Laid out as the design's
/// interpreter: the two languages, what was said and its translation, then the record control and a line saying what
/// is happening, so the screen never looks frozen.
///
/// - Parameters:
///   - hasOwnVoice: whether the user has recorded their voice, which changes some of the wording.
///   - onSettingsTapped: opens settings; nil in the tabbed app, where they are under Profile.
struct TranslateScreen: View {
    let viewModel: TranslateViewModel
    let hasOwnVoice: Bool
    var onSettingsTapped: (() -> Void)?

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
                shareVoice: { viewModel.shareVoiceTapped(present: VoiceSharing.present) },
                stopSpeaking: viewModel.stopSpeakingTapped,
                selectSource: { viewModel.sourceSelected($0) },
                selectTarget: { viewModel.targetSelected($0) },
                swap: viewModel.swapLanguagesTapped,
                settings: onSettingsTapped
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
    /// Shares the translation spoken in the user's voice.
    var shareVoice: () -> Void = {}
    var stopSpeaking: () -> Void
    var selectSource: (Language) -> Void
    var selectTarget: (Language) -> Void
    var swap: () -> Void
    var settings: (() -> Void)?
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

    private var idle: Bool { state.phase == .idle }

    private var speaking: Bool {
        if case .speaking = state.stage { true } else { false }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Settings in a row of its own, so long language names below never run into it.
            HStack {
                Spacer()
                if let settings = actions.settings {
                Button(action: settings) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 17))
                        .foregroundStyle(Palette.fg2)
                        .frame(width: 36, height: 36)
                }
                .glassButtonStyle()
                .buttonBorderShape(.circle)
                .disabled(!idle)
                .accessibilityLabel("Settings")
                }
            }
            .frame(minHeight: 24)
            .padding(.trailing, -12)

            LanguageChips(
                source: state.source,
                target: state.target,
                enabled: idle,
                swapEnabled: state.sourceLanguages.contains(state.target) && state.targetLanguages.contains(state.source),
                onSourceTapped: { picking = .source },
                onTargetTapped: { picking = .target },
                onSwapTapped: actions.swap
            )
            .padding(.top, 4)

            // What was said and what it became. Long translations scroll; they are never cut short.
            ScrollView {
                VStack(spacing: 16) {
                    if state.text.isEmpty && state.translation.isEmpty && state.stage == .idle {
                        Text("What you say appears here, and under it what they will hear.")
                            .font(.pearlMessage)
                            .foregroundStyle(Palette.fg3)
                    }
                    // Press and hold either to copy it.
                    if !state.text.isEmpty {
                        Text(state.text)
                            .font(.pearlMessage)
                            .foregroundStyle(Palette.fg2)
                            .textSelection(.enabled)
                    }
                    if !state.translation.isEmpty {
                        Text(state.translation)
                            .font(.pearlTranslation)
                            .tracking(-0.4)
                            .foregroundStyle(Palette.them)
                            .textSelection(.enabled)
                    }
                    if idle, state.canShareVoice {
                        Button(action: actions.shareVoice) {
                            Label("Share in your voice", systemImage: "square.and.arrow.up")
                        }
                        .font(.pearlBody)
                        .foregroundStyle(Palette.them)
                    }
                    if let error = state.error {
                        Notice(text: error)
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            }
            .defaultScrollAnchor(.center)

            TimelineView(.periodic(from: state.recordingStarted ?? .now, by: 0.2)) { context in
                let elapsed = state.recordingStarted.map { Duration.seconds(context.date.timeIntervalSince($0)) } ?? .zero
                VStack(spacing: 4) {
                    // While recording, a false start can be thrown away: cancelled, or started over at once. The two
                    // stay in the layout, hidden, so the microphone never moves.
                    let recording = state.phase == .recording
                    // Tucked into the rings' faint edge, so the three fit a phone's width.
                    HStack(spacing: -16) {
                        SideControl(systemImage: "xmark", label: "Cancel", action: actions.cancel)
                            .opacity(recording ? 1 : 0)
                            .disabled(!recording)
                            .accessibilityHidden(!recording)
                        RecordControl(
                            state: controlState,
                            label: controlLabel,
                            value: state.stage == .recording ? clock(elapsed) : nil,
                            enabled: state.phase != .working || speaking,
                            area: 220,
                            circle: 88,
                            action: speaking ? actions.stopSpeaking : actions.record
                        )
                        SideControl(systemImage: "arrow.counterclockwise", label: "Start over", action: actions.startOver)
                            .opacity(recording ? 1 : 0)
                            .disabled(!recording)
                            .accessibilityHidden(!recording)
                    }
                    let words = words(elapsed: elapsed)
                    Text(words.headline)
                        .font(.pearlHeadline)
                        .foregroundStyle(Palette.fg)
                        .monospacedDigit()
                    Text(words.subline ?? " ")
                        .font(.pearlSmall)
                        .foregroundStyle(Palette.fg2)
                }
                .multilineTextAlignment(.center)
            }
            .padding(.bottom, 16)
        }
        .padding(.horizontal, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.bg.ignoresSafeArea())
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
                hasOwnVoice ? String(localized: "Your voice could not be made this time") : String(localized: "Record your voice in Settings to hear yourself")
            )
        case .done: return (String(localized: "Tap to speak again"), String(localized: "You speak \(source). They hear \(target)."))
        case .failed: return (String(localized: "Tap to try again"), nil)
        }
    }
}

/// A small round action beside the record control, named under its icon.
private struct SideControl: View {
    let systemImage: String
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Palette.fg)
                    .frame(width: 48, height: 48)
                    .background(Palette.bgRaised, in: Circle())
                Text(label).font(.pearlMeta).foregroundStyle(Palette.fg2)
            }
            .frame(width: 72)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
        actions: InterpreterActions(record: {}, stopSpeaking: {}, selectSource: { _ in }, selectTarget: { _ in }, swap: {}, settings: {})
    )
    .preferredColorScheme(.dark)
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
        actions: InterpreterActions(record: {}, stopSpeaking: {}, selectSource: { _ in }, selectTarget: { _ in }, swap: {}, settings: {})
    )
    .preferredColorScheme(.dark)
}

import AVFoundation
import SwiftUI

/// A conversation: who it is with under the glaze slab, the messages, newest at the bottom, and the composer: type, or
/// record a voice note in the glaze sheet.
struct RoomScreen: View {
    @Bindable var viewModel: RoomViewModel
    let subscriptions: Subscriptions
    let onRecordVoice: () -> Void

    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @State private var confirmingBlock = false
    @State private var paywall = false

    var body: some View {
        let other = viewModel.room?.other
        VStack(spacing: 0) {
            slab(other).fixedSize(horizontal: false, vertical: true)
            ScrollViewReader { scroller in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(Array(viewModel.messages.enumerated()), id: \.element.id) { index, message in
                            if startsDay(viewModel.messages, at: index) {
                                DayHeading(date: message.createdAt)
                            }
                            HStack {
                                if message.mine {
                                    Spacer(minLength: 40)
                                    // Press and hold one of the user's own to copy it, or share it in their voice.
                                    card(message, other: other).contextMenu {
                                        copyButton(message)
                                        if viewModel.canShareVoice(message) {
                                            Button { viewModel.shareVoiceTapped(message, present: VoiceSharing.present) } label: {
                                                Label("Share in your voice", systemImage: "square.and.arrow.up")
                                            }
                                        }
                                    }
                                } else {
                                    // Press and hold one of theirs to copy it, or report it.
                                    card(message, other: other).contextMenu {
                                        copyButton(message)
                                        Button { viewModel.reportTapped(message) } label: {
                                            Label(message.isText ? String(localized: "Report this message") : String(localized: "Report this voice note"), systemImage: "flag")
                                        }
                                    }
                                    Spacer(minLength: 24)
                                }
                            }
                            .id(message.id)
                        }
                        // Notes on their way are today's; a heading, if the last message was another day.
                        if !viewModel.pending.isEmpty, !(viewModel.messages.last.map { Calendar.current.isDateInToday($0.createdAt) } ?? false) {
                            DayHeading(date: .now)
                        }
                        ForEach(viewModel.pending) { note in
                            HStack {
                                Spacer(minLength: 40)
                                PendingNoteCard(note: note) { viewModel.retryPending(note) }
                            }
                            .id(note.id)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                .defaultScrollAnchor(.bottom)
                .overlay {
                    if !viewModel.loading && viewModel.messages.isEmpty && viewModel.pending.isEmpty {
                        Text(emptyText(other))
                            .textRole(.body).foregroundStyle(Palette.ink2)
                            .multilineTextAlignment(.center).padding(.horizontal, 40)
                    }
                }
                .onChange(of: viewModel.messages.count + viewModel.pending.count) {
                    let last = viewModel.pending.last?.id ?? viewModel.messages.last?.id
                    if let last { withAnimation { scroller.scrollTo(last, anchor: .bottom) } }
                }
                .overlay(alignment: .top) {
                    if !viewModel.connected {
                        Toast(text: "Connection lost. Reconnecting…").padding(.top, 8)
                    }
                }
            }
            // Before the messages, which can scroll in what is left: large text makes the recording sheet tall.
            composer(other: other).layoutPriority(1)
        }
        .background(Palette.ground)
        // The slab begins under the navigation bar, in the same glaze, so the two read as one.
        .toolbarBackground(Palette.glaze, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            if let other {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { viewModel.reportPersonTapped() } label: {
                            Label("Report \(other.shownName)", systemImage: "flag")
                        }
                        if viewModel.youBlocked {
                            Button { viewModel.unblockTapped() } label: {
                                Label("Unblock \(other.shownName)", systemImage: "hand.raised.slash")
                            }
                        } else {
                            Button(role: .destructive) { confirmingBlock = true } label: {
                                Label("Block \(other.shownName)", systemImage: "hand.raised")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis").foregroundStyle(Palette.onGlaze)
                    }
                    .accessibilityLabel("More")
                }
            }
        }
        .confirmationDialog("Block \(other?.shownName ?? String(localized: "Someone"))?", isPresented: $confirmingBlock, titleVisibility: .visible) {
            Button("Block", role: .destructive, action: viewModel.blockConfirmed)
        } message: {
            Text("Neither of you will be able to send messages here until you unblock them. They won't be told.")
        }
        .sheet(item: $viewModel.reporting) { target in
            ReportSheet(target: target, name: other?.shownName ?? String(localized: "Someone")) { reason, note, alsoBlock in
                await viewModel.sendReport(reason: reason, note: note, alsoBlock: alsoBlock)
            }
        }
        .paywall(isPresented: $paywall, subscriptions: subscriptions)
        .onChange(of: viewModel.needsSubscription) { _, needed in
            // The server refused a send: the user's standing changed since it was last heard.
            if needed {
                paywall = true
                viewModel.needsSubscription = false
                Task { await subscriptions.refresh() }
            }
        }
        .alert("Thanks for telling us", isPresented: $viewModel.reportSent) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("We look at every report within a day.")
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task { await viewModel.follow() }
        .onChange(of: scenePhase) { _, phase in
            // Back from Settings with the microphone allowed puts the mic back.
            if phase == .active { viewModel.permissionChecked(granted: AVAudioApplication.shared.recordPermission == .granted) }
        }
        .sensoryFeedback(trigger: viewModel.notes.phase) { _, phase in
            switch phase {
            case .recording: .impact(weight: .light)
            case .stopped: .success
            case .idle, .paused: nil
            }
        }
    }

    /// Who the conversation is with: their tile, their name, and the two languages.
    private func slab(_ other: Profile?) -> some View {
        HeaderSlab(bottom: 18) {
            HStack(spacing: 14) {
                if let other {
                    AvatarTile(name: other.shownName, size: 56, style: .onSlab)
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: other.shownName).textRole(.name).lineLimit(2).minimumScaleFactor(0.7)
                            .accessibilityAddTraits(.isHeader)
                        if let theirs = other.lang, let mine = viewModel.myLanguage.map(Language.init) {
                            LanguagePair(theirs: theirs, yours: mine)
                        }
                    }
                } else if viewModel.room != nil {
                    Text("Deleted account").textRole(.name).accessibilityAddTraits(.isHeader)
                }
            }
        }
    }

    @ViewBuilder
    private func card(_ message: Message, other: Profile?) -> some View {
        if message.isText && message.mine {
            MyTextCard(
                message: message, playing: viewModel.playing == message.id, waiting: viewModel.waitingToHear.contains(message.id),
                onListen: { viewModel.listenTapped(message) }, onRetry: { viewModel.retryTapped(message) }
            )
        } else if message.isText {
            TheirTextCard(
                message: message, myLanguage: viewModel.myLanguage, playing: viewModel.playing == message.id,
                playingLength: viewModel.playingLength, waiting: viewModel.waitingToHear.contains(message.id),
                showOriginal: viewModel.originals.contains(message.id),
                onListen: { viewModel.listenTapped(message) }, onToggleOriginal: { viewModel.originalToggled(message) }
            )
        } else if message.mine {
            MyNoteCard(
                message: message, playing: viewModel.playing == message.id, playingLength: viewModel.playingLength,
                onPlay: { viewModel.playTapped(message) }, onRetry: { viewModel.retryTapped(message) }, onRecordVoice: onRecordVoice
            )
        } else {
            TheirNoteCard(
                message: message, name: other?.shownName ?? String(localized: "Someone"), myLanguage: viewModel.myLanguage,
                playing: viewModel.playing == message.id, playingLength: viewModel.playingLength,
                fresh: viewModel.fresh.contains(message.id), showOriginal: viewModel.originals.contains(message.id),
                onPlay: { viewModel.playTapped(message) }, onToggleOriginal: { viewModel.originalToggled(message) }
            )
        }
    }

    private func copyButton(_ message: Message) -> some View {
        Button {
            UIPasteboard.general.string = message.copiedText(
                myLanguage: viewModel.myLanguage, showingOriginal: viewModel.originals.contains(message.id)
            )
        } label: {
            Label("Copy", systemImage: "doc.on.doc")
        }
    }

    private func emptyText(_ other: Profile?) -> String {
        guard let other else { return String(localized: "No one else is in this room.") }
        let language = other.lang?.localName ?? String(localized: "their language")
        if other.displayName.isEmpty {
            return String(localized: "Say something, or write it. They'll get it in \(language), in your voice.")
        }
        return String(localized: "Say something to \(other.displayName), or write it. They'll get it in \(language), in your voice.")
    }

    @ViewBuilder
    private func composer(other: Profile?) -> some View {
        let notices = VStack(spacing: 12) {
            if let problem = viewModel.problem {
                Notice(text: problem).frame(maxWidth: .infinity, alignment: .leading)
            }
            if let hint = viewModel.hint {
                Hint(text: hint.words, systemImage: hint == .silent ? "ear" : "arrow.counterclockwise")
            }
        }
        switch viewModel.notes.phase {
        case _ where other == nil && viewModel.room != nil:
            notices.padding(.horizontal, 16).padding(.bottom, 10)
        case _ where subscriptions.locked:
            VStack(spacing: 12) {
                notices
                // Before recording, not after: nothing is recorded that could not be sent.
                Banner(
                    systemImage: "waveform",
                    title: "Subscribe to keep sending",
                    message: "Reading and hearing what \(other?.shownName ?? String(localized: "Someone")) sends you is always free.",
                    action: "See the plans",
                    onAction: { paywall = true }
                )
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        case _ where viewModel.youBlocked:
            VStack(spacing: 12) {
                notices
                Banner(
                    systemImage: "hand.raised",
                    title: "You blocked \(other?.shownName ?? String(localized: "Someone"))",
                    message: "Neither of you can send messages here. They haven't been told.",
                    action: "Unblock",
                    onAction: viewModel.unblockTapped
                )
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
        case .recording, .paused:
            RecordingSheet(
                notes: viewModel.notes, listener: other, onPause: viewModel.pauseTapped, onResume: viewModel.resumeTapped,
                onStop: viewModel.stopTapped, onSend: viewModel.sendNoteTapped, onCancel: viewModel.cancelTapped,
                onStartOver: startOver
            )
        case .stopped:
            ReviewSheet(
                audio: viewModel.notes.audio, playing: viewModel.reviewing, onPlay: viewModel.reviewPlayTapped,
                onDelete: viewModel.cancelTapped, onSend: viewModel.sendNoteTapped, onStartOver: startOver
            )
        case .idle:
            VStack(spacing: 12) {
                notices
                // Without the microphone the user can still write; the banner says how to record.
                if viewModel.micDenied {
                    Banner(
                        systemImage: "mic.slash",
                        title: "\(Brand.name) needs your microphone",
                        message: "To record, allow microphone access in Settings.",
                        action: "Open Settings"
                    ) {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
                TextComposer(
                    draft: $viewModel.draft, other: other, myLanguage: viewModel.myLanguage.map(Language.init),
                    showsMic: !viewModel.micDenied,
                    // One kind can run out in the free week before the other. The paywall comes before the recording,
                    // and what was typed stays.
                    onSend: { if subscriptions.standing?.freeTextsUsedUp == true { paywall = true } else { viewModel.sendTextTapped() } },
                    onMic: { if subscriptions.voiceLocked { paywall = true } else { viewModel.micTapped() } }
                )
            }
            .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 10)
        }
    }

    /// Throws the note away and records a new one at once.
    private func startOver() {
        viewModel.cancelTapped()
        viewModel.micTapped()
    }
}

/// Over the first message of each day.
private struct DayHeading: View {
    let date: Date

    var body: some View {
        Text(dayHeading(date))
            .textRole(.caption).foregroundStyle(Palette.ink2)
            .frame(maxWidth: .infinity)
            .padding(.top, 6)
            .accessibilityAddTraits(.isHeader)
    }
}

private extension RoomViewModel.Hint {
    /// The design's words for each recording that was not sent. No blame, and what to try next.
    var words: String {
        switch self {
        case .tooShort: String(localized: "That was very short. Tap the mic, say something, then send.")
        case .silent: String(localized: "We didn't hear anything. Check nothing is covering the microphone, then try again.")
        case .noSpeech: String(localized: "No words came through. Try again, a little closer to the phone.")
        case .unclear: String(localized: "We couldn't quite make that out. Please say it again.")
        }
    }
}

/// Typing a message, with the record brick beside it; once there are words, the brick sends them.
private struct TextComposer: View {
    @Binding var draft: String
    let other: Profile?
    let myLanguage: Language?
    let showsMic: Bool
    let onSend: () -> Void
    let onMic: () -> Void

    var body: some View {
        let canSend = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        HStack(alignment: .bottom, spacing: 12) {
            TextField("Message", text: $draft, prompt: prompt.foregroundStyle(Palette.inkMuted), axis: .vertical)
                .textRole(.body).foregroundStyle(Palette.ink)
                .tint(Palette.glaze)
                .lineLimit(1...6)
                .textInputAutocapitalization(.sentences)
                .padding(.horizontal, 16).padding(.vertical, 14)
                .frame(minHeight: 52)
                .background(Palette.field, in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.line, lineWidth: 1.5))
            if canSend {
                ComposerBrick(systemImage: "arrow.up", label: "Send", action: onSend)
            } else if showsMic {
                ComposerBrick(systemImage: "mic.fill", label: "Record a voice note", action: onMic)
            }
        }
    }

    /// "Message Rosa in English": who reads it, and the language to write in.
    private var prompt: Text {
        guard let other, !other.displayName.isEmpty, let myLanguage else { return Text("Message") }
        let first = other.displayName.split(separator: " ").first.map(String.init) ?? other.displayName
        return Text("Message \(first) in \(myLanguage.localName)")
    }
}

/// The composer's brick: glaze, with a gold glyph.
private struct ComposerBrick: View {
    let systemImage: String
    let label: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Palette.gold)
                .frame(width: 58, height: 58)
                .background(Palette.glaze, in: RoundedRectangle(cornerRadius: 16))
                .shadow(color: Palette.onGold.opacity(0.35), radius: 8, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The glaze sheet a note is recorded in: listening, the time against the 30 seconds, a brick for each second, the
/// microphone's level, pause and stop; then cancel, send, and start over.
private struct RecordingSheet: View {
    let notes: NoteRecorder
    let listener: Profile?
    let onPause: () -> Void
    let onResume: () -> Void
    let onStop: () -> Void
    let onSend: () -> Void
    let onCancel: () -> Void
    let onStartOver: () -> Void

    var body: some View {
        let paused = notes.phase == .paused
        GlazeSheet {
            if let listener, let language = listener.lang {
                Text("\(listener.shownName) will hear it in \(language.localName), in your voice.")
                    .textRole(.caption).foregroundStyle(Palette.onGlaze2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            TimelineView(.animation(minimumInterval: 0.05, paused: paused)) { _ in
                let elapsed = notes.elapsed
                let left = max(RoomViewModel.maxNote - elapsed, .zero)
                let time = VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        LiveDot(live: !paused)
                        (paused ? Text("Paused") : Text("Listening")).textRole(.previewStrong).fixedSize()
                    }
                    Text(verbatim: clock(elapsed)).textRole(.timer).fixedSize()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(paused ? Text("Paused, \(clock(elapsed))") : Text("Recording, \(clock(elapsed))"))
                let controls = VStack(alignment: .trailing, spacing: 10) {
                    HStack(spacing: 8) {
                        if paused {
                            SlabButton(systemImage: "mic.fill", label: "Resume", action: onResume)
                        } else {
                            SlabButton(systemImage: "pause.fill", label: "Pause", action: onPause)
                        }
                        SlabButton(systemImage: "stop.fill", label: "Stop", action: onStop)
                    }
                    (elapsed >= RoomViewModel.countdownFrom
                        ? Text("\(Int((left / .seconds(1)).rounded(.up))) s left")
                        : Text("\(Int(RoomViewModel.maxNote / .seconds(1))) seconds max"))
                        .textRole(.preview).foregroundStyle(Palette.onGlaze2).fixedSize()
                }
                VStack(alignment: .leading, spacing: 18) {
                    // Side by side, or the controls under the time when large text leaves no room.
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .bottom, spacing: 12) {
                            time
                            Spacer(minLength: 0)
                            controls
                        }
                        VStack(alignment: .leading, spacing: 12) {
                            time
                            controls
                        }
                    }
                    SecondBricks(elapsed: elapsed, limit: Int(RoomViewModel.maxNote / .seconds(1)))
                    LevelBricks(level: paused ? 0 : notes.level)
                }
            }
            SheetActions(leading: "Cancel", onLeading: onCancel, onSend: onSend, onStartOver: onStartOver)
        }
    }
}

/// A stopped note, to listen to before sending: play, its bricks and length; then delete, send, or start over.
private struct ReviewSheet: View {
    let audio: PCMAudio?
    let playing: Bool
    let onPlay: () -> Void
    let onDelete: () -> Void
    let onSend: () -> Void
    let onStartOver: () -> Void

    @State private var started: Date?

    var body: some View {
        let length = audio?.duration ?? .zero
        GlazeSheet {
            HStack(spacing: 12) {
                Button(action: onPlay) {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 17)).foregroundStyle(Palette.onGold)
                        .frame(width: 44, height: 44)
                        .background(Palette.gold, in: RoundedRectangle(cornerRadius: 11))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(playing ? Text("Stop") : Text("Listen to your note"))
                TimelineView(.animation(minimumInterval: 0.1, paused: !playing)) { context in
                    let total = max(length / .seconds(1), 0.1)
                    let played = started.map { min(context.date.timeIntervalSince($0) / total, 1) } ?? 0
                    BrickWaveform(levels: audio?.levels(30) ?? [], played: played, idle: Palette.onGlaze.opacity(0.3))
                }
                Text(verbatim: clock(length)).textRole(.caption).monospacedDigit().foregroundStyle(Palette.onGlaze2)
            }
            SheetActions(leading: "Delete", onLeading: onDelete, onSend: onSend, onStartOver: onStartOver)
        }
        .onChange(of: playing) { _, playing in started = playing ? .now : nil }
    }
}

/// The glaze sheet at the bottom of a conversation, its top corners rounded, running under the home indicator.
private struct GlazeSheet<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        let stack = VStack(alignment: .leading, spacing: 20) {
            content
        }
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 8)
        // Whole when it fits; with large text, scrolled within the screen.
        ViewThatFits(in: .vertical) {
            stack
            ScrollView { stack }
        }
        .foregroundStyle(Palette.onGlaze)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 30, topTrailingRadius: 30)
                .fill(Palette.glaze)
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

/// The sheet's last row: a way out on the left, the gold send brick in the middle, start over on the right.
private struct SheetActions: View {
    let leading: LocalizedStringKey
    let onLeading: () -> Void
    let onSend: () -> Void
    let onStartOver: () -> Void

    var body: some View {
        // In a row as the design has it; with large text, send above the two words, or above each of them.
        ViewThatFits(in: .horizontal) {
            HStack {
                way.frame(minWidth: 96, alignment: .leading)
                Spacer(minLength: 8)
                send
                Spacer(minLength: 8)
                startOver.frame(minWidth: 96, alignment: .trailing)
            }
            VStack(spacing: 12) {
                send
                HStack {
                    way
                    Spacer(minLength: 16)
                    startOver
                }
            }
            VStack(spacing: 8) {
                send
                startOver
                way
            }
        }
        .textRole(.bodyMedium)
        .foregroundStyle(Palette.onGlaze)
        .buttonStyle(.plain)
    }

    private var way: some View {
        Button(leading, action: onLeading).fixedSize().frame(minHeight: 44)
    }

    private var startOver: some View {
        Button("Start over", action: onStartOver).fixedSize().frame(minHeight: 44)
    }

    private var send: some View {
        Button(action: onSend) {
            Image(systemName: "arrow.up")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(Palette.onGold)
                .frame(width: 84, height: 84)
                .background(Palette.gold, in: RoundedRectangle(cornerRadius: 24))
                .shadow(color: Palette.onGold.opacity(0.5), radius: 10, y: 8)
        }
        .accessibilityLabel("Send")
    }
}

/// The gold dot beside "Listening", pulsing while the microphone is on; still with Reduce Motion, or when paused.
private struct LiveDot: View {
    let live: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dim = false

    var body: some View {
        Circle()
            .fill(Palette.gold)
            .frame(width: 10, height: 10)
            .opacity(live ? (dim ? 0.35 : 1) : 0.5)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { dim = true }
            }
            .accessibilityHidden(true)
    }
}

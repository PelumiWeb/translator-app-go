import SwiftUI

// The voice note tiles, in every state: the user's on their own blue, whatever happens to them; the other person's on
// a surface, their words lighting up as they are heard.

/// The user's note, from the moment the server has it.
struct MyNoteCard: View {
    let message: Message
    let playing: Bool
    let playingLength: Duration?
    let onPlay: () -> Void
    let onRetry: () -> Void
    let onRecordVoice: () -> Void

    var body: some View {
        let delivery = message.delivery
        let listener = delivery.map { Language($0.lang).localName } ?? ""
        VStack(alignment: .trailing, spacing: 5) {
            VStack(alignment: .leading, spacing: 10) {
                if let delivery, delivery.status == .ready, delivery.voice != .phone {
                    NotePlayRow(
                        id: message.id, playing: playing, duration: message.duration, playingLength: playingLength,
                        onBubble: true, label: "Play what they hear", onPlay: onPlay
                    )
                }
                Text(message.transcript).textRole(.body).foregroundStyle(Palette.onGlaze)
                switch delivery?.status {
                case .translating?:
                    progress(done: 2, "Translating into \(listener)")
                case .speaking?:
                    progress(done: 3, "Preparing your voice in \(listener)")
                case .failed?:
                    FailedRow(text: "Couldn't translate this. Your words are kept.", onRetry: onRetry)
                default:
                    EmptyView()
                }
            }
            .padding(.horizontal, 15).padding(.vertical, 12)
            .frame(maxWidth: 300, alignment: .leading)
            .background(Palette.bubbleMine, in: .message(mine: true))
            meta(delivery)
        }
    }

    @ViewBuilder
    private func meta(_ delivery: Rendition?) -> some View {
        let time = message.createdAt.formatted(date: .omitted, time: .shortened)
        Group {
            switch (delivery?.status, delivery?.voice) {
            case (nil, _):
                Text("Sent")
            case (.ready?, .phone?):
                HStack(spacing: 4) {
                    Text("Delivered in the phone's voice ·")
                    Button("Record yours", action: onRecordVoice).foregroundStyle(Palette.link).fontWeight(.semibold)
                        .frame(minHeight: 32)
                }
            case (.ready?, .original?):
                Text("Delivered · \(time)")
            case (.ready?, _):
                Text("Delivered in your voice · \(time)")
            default:
                EmptyView()
            }
        }
        .textRole(.micro)
        .foregroundStyle(Palette.ink2)
        .buttonStyle(.plain)
    }

    private func progress(done: Int, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 10) {
            BrickProgress(done: done)
            Text(text).textRole(.caption).foregroundStyle(Palette.onGlaze2)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The user's note before the server has it: being written down, sending, or not sent.
struct PendingNoteCard: View {
    let note: RoomViewModel.PendingNote
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch note.stage {
            case .writing:
                // Words arrive one by one; the last few are still being decided, so they are fainter.
                let words = note.text.split(separator: " ").map(String.init)
                let settled = max(words.count - 2, 0)
                let firm = words.prefix(settled).joined(separator: " ") + (settled > 0 ? " " : "")
                let faint = Text(words.dropFirst(settled).joined(separator: " ")).foregroundStyle(Palette.onGlaze2.opacity(0.6))
                Text("\(firm)\(faint)▍")
                    .textRole(.body).foregroundStyle(Palette.onGlaze)
                progress(done: 0, "Writing down what you said…")
            case .sending:
                Text(note.text).textRole(.body).foregroundStyle(Palette.onGlaze)
                progress(done: 1, "Sending")
            case .failed:
                Text(note.text).textRole(.body).foregroundStyle(Palette.onGlaze)
                FailedRow(text: "Couldn't send this. Your words are kept.", onRetry: onRetry)
            }
        }
        .padding(.horizontal, 15).padding(.vertical, 12)
        .frame(maxWidth: 300, alignment: .leading)
        .background(Palette.bubbleMine, in: .message(mine: true))
    }

    private func progress(done: Int, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 10) {
            BrickProgress(done: done)
            Text(text).textRole(.caption).foregroundStyle(Palette.onGlaze2)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Something of the user's that did not go through, on their blue: what happened, and Retry.
struct FailedRow: View {
    let text: LocalizedStringKey
    let onRetry: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(Palette.onGlaze.opacity(0.2)).frame(height: 1)
            HStack(spacing: 10) {
                Image(systemName: "exclamationmark.circle")
                Text(text).textRole(.caption)
                Spacer(minLength: 4)
                Button("Retry", action: onRetry)
                    .textRole(.captionStrong)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(Palette.onGlaze.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
                    .buttonStyle(.plain)
            }
            .foregroundStyle(Palette.onGlaze)
        }
    }
}

/// The other person's note, as the user hears it: in their language, in the sender's voice, the words lighting up as
/// they play.
struct TheirNoteCard: View {
    let message: Message
    /// The sender's name, for "In Rosa's own voice".
    let name: String
    let myLanguage: String?
    let playing: Bool
    let playingLength: Duration?
    let fresh: Bool
    let showOriginal: Bool
    let onPlay: () -> Void
    let onToggleOriginal: () -> Void

    var body: some View {
        let rendition = message.rendition(for: myLanguage)
        let ready = rendition?.status == .ready
        let text = ready ? rendition?.text.nilIfEmpty : nil
        let original = Language(message.lang).ownName
        VStack(alignment: .leading, spacing: 12) {
            if ready {
                HStack(spacing: 10) {
                    NotePlayRow(
                        id: message.id, playing: playing, duration: message.duration, playingLength: playingLength,
                        onBubble: false, label: "Play", onPlay: onPlay
                    )
                    if fresh && !playing {
                        BrickDot().accessibilityLabel("New")
                    }
                }
            }
            if let text {
                LitTranscript(text: text, playing: playing, length: playingLength)
            } else if rendition == nil || rendition?.status == .failed {
                Text(message.transcript).textRole(.transcript).foregroundStyle(Palette.ink)
            } else {
                Text(rendition?.status == .speaking ? "Preparing their voice…" : "Translating from \(original)…")
                    .textRole(.body).foregroundStyle(Palette.ink2)
            }
            if showOriginal, text != nil {
                Text(message.transcript)
                    .textRole(.original).foregroundStyle(Palette.ink2)
                    .environment(\.locale, Locale(identifier: message.lang))
                    .accessibilityLabel(Text("Original · \(original)"))
                    .accessibilityValue(message.transcript)
            }
            footer(rendition: rendition, ready: ready, original: original)
        }
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 4)
        .frame(maxWidth: 334, alignment: .leading)
        .background(Palette.surface, in: .message(mine: false))
    }

    /// Whose voice it is in, and the original a tap away.
    @ViewBuilder
    private func footer(rendition: Rendition?, ready: Bool, original: String) -> some View {
        if rendition?.status == .failed {
            Text("Couldn't be translated · Original · \(original)").textRole(.caption).foregroundStyle(Palette.ink2)
                .padding(.bottom, 10)
        } else if ready {
            HStack(spacing: 12) {
                if rendition?.voice == .phone {
                    Label("Spoken by your phone's voice", systemImage: "iphone")
                } else {
                    Label("In \(name)'s own voice", systemImage: "waveform")
                }
                Spacer(minLength: 0)
                if rendition?.voice != .original {
                    TextButton(showOriginal ? "Hide original" : "Show original", role: .captionStrong, action: onToggleOriginal)
                        .padding(.trailing, -8)
                }
            }
            .textRole(.caption)
            .foregroundStyle(Palette.ink2)
            .labelStyle(SmallIconLabel())
            .frame(minHeight: 44)
        } else {
            Spacer().frame(height: 10)
        }
    }
}

/// A label with its icon small, as in a tile's footer.
struct SmallIconLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 12, weight: .semibold))
            configuration.title
        }
    }
}

/// The play brick, the note's bricks lighting as it plays, and the time: "0:09 / 0:14" while playing.
private struct NotePlayRow: View {
    let id: String
    let playing: Bool
    let duration: Duration
    let playingLength: Duration?
    /// On the user's own blue rather than a surface.
    let onBubble: Bool
    let label: LocalizedStringKey
    let onPlay: () -> Void

    @State private var started: Date?

    var body: some View {
        let length = playing ? playingLength ?? duration : duration
        HStack(spacing: 12) {
            Button(action: onPlay) {
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 17))
                    .foregroundStyle(onBubble ? Palette.onGold : Palette.onPlayBrick)
                    .frame(width: 44, height: 44)
                    .background(onBubble ? Palette.gold : Palette.playBrick, in: RoundedRectangle(cornerRadius: 11))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(playing ? "Stop" : label)
            TimelineView(.animation(minimumInterval: 0.1, paused: !playing || started == nil)) { context in
                let total = max(length / .seconds(1), 0.1)
                let elapsed = started.map { min(context.date.timeIntervalSince($0), total) } ?? 0
                HStack(spacing: 12) {
                    BrickWaveform(
                        levels: brickLevels(for: id), played: playing ? elapsed / total : 0,
                        idle: onBubble ? Palette.onGlaze.opacity(0.3) : Palette.brickIdle
                    )
                    Text(verbatim: playing ? "\(clock(.seconds(elapsed))) / \(clock(length))" : clock(length))
                        .textRole(.caption).monospacedDigit()
                        .foregroundStyle(onBubble ? Palette.onGlaze2 : Palette.ink2)
                        .fixedSize()
                }
            }
        }
        .onChange(of: playingLength) { _, length in started = playing && length != nil ? .now : nil }
        .onChange(of: playing) { _, playing in if !playing { started = nil } }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

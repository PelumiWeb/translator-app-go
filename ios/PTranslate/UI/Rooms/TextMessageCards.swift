import SwiftUI

// Text messages, in the voice notes' colours: the user's on their own blue, the other person's on a surface. The words
// come first; the voice is a tap away, made the first time anyone asks for it.

/// Where hearing a text message stands, for the listen control.
private enum Listening {
    case idle, preparing, playing

    init(_ rendition: Rendition?, playing: Bool, waiting: Bool) {
        if playing {
            self = .playing
        } else if waiting || rendition?.status == .speaking {
            self = .preparing
        } else {
            self = .idle
        }
    }
}

/// The user's text message, from the moment the server has it. What became of it is under the bubble.
struct MyTextCard: View {
    let message: Message
    let playing: Bool
    let waiting: Bool
    let onListen: () -> Void
    let onRetry: () -> Void

    var body: some View {
        let delivery = message.delivery
        let listener = delivery.map { Language($0.lang).localName } ?? ""
        VStack(alignment: .trailing, spacing: 5) {
            VStack(alignment: .leading, spacing: 10) {
                Text(message.transcript).textRole(.body).foregroundStyle(Palette.onGlaze)
                if delivery?.status == .failed {
                    FailedRow(text: "Couldn't translate this. Your words are kept.", onRetry: onRetry)
                }
            }
            .padding(.horizontal, 15).padding(.vertical, 11)
            .frame(maxWidth: 300, alignment: .leading)
            .background(Palette.bubbleMine, in: .message(mine: true))
            Group {
                switch delivery?.status {
                case nil:
                    Text("Sent")
                case .translating?:
                    Text("Translating into \(listener)")
                case .failed?:
                    EmptyView()
                default:
                    HStack(spacing: 4) {
                        Text("Delivered · \(message.createdAt.formatted(date: .omitted, time: .shortened)) ·")
                        switch Listening(delivery, playing: playing, waiting: waiting) {
                        case .playing: Button("Stop", action: onListen).foregroundStyle(Palette.link).fontWeight(.semibold)
                        case .preparing: Text("Preparing your voice…")
                        case .idle: Button("Hear it in \(listener)", action: onListen).foregroundStyle(Palette.link).fontWeight(.semibold)
                        }
                    }
                    .frame(minHeight: 32)
                }
            }
            .textRole(.micro)
            .foregroundStyle(Palette.ink2)
            .buttonStyle(.plain)
        }
    }
}

/// The other person's text message, as the user reads it: in their language, with the sender's voice a tap away.
struct TheirTextCard: View {
    let message: Message
    let myLanguage: String?
    let playing: Bool
    let playingLength: Duration?
    let waiting: Bool
    let showOriginal: Bool
    let onListen: () -> Void
    let onToggleOriginal: () -> Void

    var body: some View {
        let rendition = message.rendition(for: myLanguage)
        let words = message.words(for: myLanguage)
        let original = Language(message.lang).ownName
        let translated = rendition.map { $0.lang != message.lang } ?? false
        VStack(alignment: .leading, spacing: 8) {
            if let words {
                LitTranscript(text: words, playing: playing, length: playingLength, role: .body)
            } else if rendition == nil || rendition?.status == .failed {
                Text(message.transcript).textRole(.body).foregroundStyle(Palette.ink)
            } else {
                Text("Translating from \(original)…").textRole(.body).foregroundStyle(Palette.ink2)
            }
            if showOriginal, words != nil, translated {
                Text(message.transcript)
                    .textRole(.original).foregroundStyle(Palette.ink2)
                    .environment(\.locale, Locale(identifier: message.lang))
                    .accessibilityLabel(Text("Original · \(original)"))
                    .accessibilityValue(message.transcript)
            }
            if rendition?.status == .failed {
                Text("Couldn't be translated · Original · \(original)").textRole(.caption).foregroundStyle(Palette.ink2)
            } else if words != nil {
                let state = Listening(rendition, playing: playing, waiting: waiting)
                let phoneVoice = rendition?.voice == .phone
                HStack(spacing: 10) {
                    ListenButton(state: state, action: onListen)
                    Text(label(state, phoneVoice: phoneVoice))
                        .textRole(.caption)
                        .foregroundStyle(Palette.ink2)
                    Spacer(minLength: 0)
                    if translated {
                        TextButton(showOriginal ? "Hide original" : "Show original", role: .captionStrong, action: onToggleOriginal)
                            .padding(.trailing, -8)
                    }
                }
            }
        }
        .padding(.horizontal, 15).padding(.top, 11).padding(.bottom, 8)
        .frame(maxWidth: 334, alignment: .leading)
        .background(Palette.surface, in: .message(mine: false))
    }

    private func label(_ state: Listening, phoneVoice: Bool) -> String {
        switch state {
        case .playing: phoneVoice ? String(localized: "Spoken by your phone's voice") : String(localized: "Playing in their voice")
        case .preparing: String(localized: "Preparing their voice…")
        case .idle: phoneVoice ? String(localized: "Listen · your phone's voice") : String(localized: "Listen in their voice")
        }
    }
}

/// The small play brick that speaks a text message in its sender's voice, laying bricks while the voice is made.
private struct ListenButton: View {
    let state: Listening
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                switch state {
                case .playing: Image(systemName: "pause.fill").font(.system(size: 15))
                case .preparing: ProgressView().tint(Palette.onPlayBrick).controlSize(.small)
                case .idle: Image(systemName: "speaker.wave.2.fill").font(.system(size: 15))
                }
            }
            .foregroundStyle(Palette.onPlayBrick)
            .frame(width: 44, height: 44)
            .background(Palette.playBrick, in: RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(state == .playing ? "Stop" : state == .preparing ? "Preparing their voice" : "Listen")
    }
}

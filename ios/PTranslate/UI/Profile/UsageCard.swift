import SwiftUI

/// How much of their limits the user has used: in the free week, or in the last 24 hours and the month of a
/// subscription, the minutes in their voice (voice notes and Face to face) and the messages; on a server that needs no
/// subscription, what they sent in the last 24 hours. Each limit is a row with ten bricks. Not designed yet: built
/// from Glaze's cards, type and bricks.
struct UsageCard: View {
    let usage: Standing.Usage
    /// When the month's amount starts again from nothing, when it will.
    var startsAgain: Date?
    /// Two people share the plan: its period counts them both, the last 24 hours only the user.
    var shared = false

    var body: some View {
        if let day = usage.day {
            UsageGroup(title: "Used in the last 24 hours", lines: usageLines(day, faceToFace: true))
        }
        switch usage.period {
        case .trial:
            UsageGroup(title: "Used in your free week", lines: usageLines(usage.amount, faceToFace: true), notes: [sharedNote, Self.faceToFace].compactMap(\.self))
        case .month:
            UsageGroup(
                title: "Used this month", lines: usageLines(usage.amount, faceToFace: true),
                notes: [startsAgain.map(startsAgainLine), sharedNote, Self.faceToFace].compactMap(\.self)
            )
        case .day:
            UsageGroup(title: "Sent in the last 24 hours", lines: usageLines(usage.amount, faceToFace: false))
        }
    }

    private var sharedNote: String? { shared ? String(localized: "Both people in the plan share this.") : nil }

    private static var faceToFace: String { String(localized: "Face to face counts only when it speaks in your voice.") }
}

private struct UsageGroup: View {
    let title: LocalizedStringKey
    let lines: [UsageLine]
    /// What needs saying under the card.
    var notes: [String] = []

    var body: some View {
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                GroupTitle(title: title)
                GroupedCard {
                    ForEach(lines.indices, id: \.self) { index in
                        if index > 0 { CardDivider() }
                        UsageRow(line: lines[index])
                    }
                }
                if !notes.isEmpty {
                    Text(verbatim: notes.joined(separator: " "))
                        .textRole(.caption).foregroundStyle(Palette.ink2)
                        .padding(.horizontal, 4)
                }
            }
        }
    }
}

private struct UsageRow: View {
    let line: UsageLine

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Side by side while they fit; at large text sizes, the amount goes under its name.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    title
                    Spacer(minLength: 8)
                    value
                }
                VStack(alignment: .leading, spacing: 2) {
                    title
                    value
                }
            }
            UsageBricks(fraction: line.fraction)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: line.title))
        .accessibilityValue(Text(verbatim: line.spoken))
    }

    private var title: some View {
        Text(verbatim: line.title).textRole(.body).foregroundStyle(Palette.ink)
    }

    private var value: some View {
        Text(verbatim: line.value).textRole(.body).foregroundStyle(Palette.ink2)
    }
}

/// One limit as the card shows it, in words already in the person's language.
struct UsageLine: Equatable {
    let title: String
    /// "3 min, 20 sec of 10 min", "12 of 50".
    let value: String
    /// The value for VoiceOver, in whole words.
    let spoken: String
    /// How much of it is used, 0 to 1.
    let fraction: Double
}

/// "Starts again from zero on 30 Jan."
func startsAgainLine(_ date: Date) -> String {
    String(localized: "Starts again from zero on \(date.formatted(.dateTime.day().month(.abbreviated))).")
}

/// A line for each limit there is: the voice, in minutes and seconds, then the messages. `faceToFace` says that the
/// interpreter's speech in the user's voice counts with their voice notes.
func usageLines(_ usage: Standing.Usage.Amount, faceToFace: Bool, locale: Locale = .current) -> [UsageLine] {
    var lines: [UsageLine] = []
    if usage.voiceMSLimit > 0 {
        let used = Duration.milliseconds(min(usage.voiceMS, usage.voiceMSLimit))
        let limit = Duration.milliseconds(usage.voiceMSLimit)
        lines.append(UsageLine(
            title: faceToFace ? String(localized: "Voice notes and Face to face") : String(localized: "Voice notes"),
            value: String(localized: "\(minutes(used, width: .abbreviated, locale: locale)) of \(minutes(limit, width: .abbreviated, locale: locale))"),
            spoken: String(localized: "\(minutes(used, width: .wide, locale: locale)) of \(minutes(limit, width: .wide, locale: locale))"),
            fraction: Double(usage.voiceMS) / Double(usage.voiceMSLimit)
        ))
    }
    if usage.textsLimit > 0 {
        let used = min(usage.texts, usage.textsLimit).formatted(.number.locale(locale))
        let limit = usage.textsLimit.formatted(.number.locale(locale))
        let value = String(localized: "\(used) of \(limit)")
        lines.append(UsageLine(
            title: String(localized: "Messages"), value: value, spoken: value,
            fraction: Double(usage.texts) / Double(usage.textsLimit)
        ))
    }
    return lines
}

/// "3 min, 20 sec", or "0 min" for less than a second, in the person's language.
private func minutes(_ duration: Duration, width: Duration.UnitsFormatStyle.UnitWidth, locale: Locale) -> String {
    let units: Set<Duration.UnitsFormatStyle.Unit> = duration < .seconds(1) ? [.minutes] : [.minutes, .seconds]
    let style = Duration.UnitsFormatStyle(allowedUnits: units, width: width, zeroValueUnits: duration < .seconds(1) ? .show(length: 1) : .hide)
    return duration.formatted(style.locale(locale))
}

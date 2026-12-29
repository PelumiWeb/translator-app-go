import StoreKit
import SwiftUI

/// Where the profile leads.
enum ProfileDestination: Hashable {
    case name, handle, language, privacy, blocked, links, duo, advanced, recordVoice
}

/// You: who the user is and how their people hear them, under the slab; then their voice, what is kept of it, the
/// profile, the plan, how much of their limits they have used, privacy, the advanced controls and the account, in
/// grouped cards.
struct ProfileScreen: View {
    let viewModel: ProfileViewModel
    let translate: TranslateViewModel
    let subscriptions: Subscriptions
    let duo: DuoPlan

    @State private var confirmingVoice = false
    @State private var confirmingAccount = false
    @State private var paywall = false
    @State private var managing = false
    @State private var restoring = false
    @State private var playStarted: Date?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                slab
                VStack(alignment: .leading, spacing: 22) {
                    if let problem = viewModel.problem {
                        Notice(text: problem)
                    }
                    ForEach(duo.duo?.invitations ?? []) { invitation in
                        DuoInvitationCard(
                            invitation: invitation,
                            paysAlready: subscriptions.standing.map { $0.renews && !$0.guest } ?? false,
                            plan: duo
                        )
                    }
                    if duo.duo?.invitations.isEmpty == false, let problem = duo.problem {
                        Notice(text: problem)
                    }
                    if viewModel.hasVoice {
                        voice
                    }
                    group("You") {
                        row("Name", value: viewModel.profile?.displayName, to: .name)
                        CardDivider()
                        row("ID", value: viewModel.profile.map { "@\($0.handle)" }, to: .handle)
                        CardDivider()
                        row("Language", value: viewModel.profile?.lang?.localName, to: .language)
                    }
                    if let standing = subscriptions.standing, standing.required || standing.state != .none {
                        plan(standing)
                    }
                    if let standing = subscriptions.standing, let usage = standing.usage {
                        UsageCard(usage: usage, startsAgain: standing.startsAgain, shared: duo.duo?.joined == true)
                    }
                    group("Privacy") {
                        row("What we keep, and why", to: .privacy)
                        CardDivider()
                        row("Listening links", to: .links)
                        CardDivider()
                        row("Blocked people", to: .blocked)
                    }
                    group("Advanced") {
                        NavigationLink(value: ProfileDestination.advanced) {
                            CardRow(title: "Speech to text", value: translate.route.shortLabel, detail: String(localized: "Where your words are written down"))
                        }
                        CardDivider()
                        NavigationLink(value: ProfileDestination.advanced) {
                            CardRow(title: "Speech model", detail: translate.modelSummary)
                        }
                        CardDivider()
                        CardRow(title: "This phone's speed", value: translate.speedSummary, chevron: false)
                    }
                    group("Account") {
                        Button(action: viewModel.signOutTapped) {
                            CardRow(title: "Sign out", chevron: false, tint: Palette.link)
                        }
                        CardDivider()
                        Button { confirmingAccount = true } label: {
                            CardRow(title: "Delete account", chevron: false, tint: Palette.danger)
                        }
                    }
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 16)
                .padding(.top, 18)
                .padding(.bottom, 32)
            }
        }
        .background(Palette.ground)
        .navigationTitle("You")
        .toolbar(.hidden, for: .navigationBar)
        .disabled(viewModel.busy)
        .task { await viewModel.refresh() }
        // What is used changes with every note sent, so it is asked for each time the tab opens.
        .task {
            await subscriptions.refresh()
            await duo.refresh()
        }
        .onChange(of: viewModel.playingVoice) { _, playing in playStarted = playing ? .now : nil }
        .paywall(isPresented: $paywall, subscriptions: subscriptions)
        .manageSubscriptionsSheet(isPresented: $managing)
        .onChange(of: managing) { _, open in
            if !open { Task { await subscriptions.refresh() } }
        }
        .alert("Delete your voice?", isPresented: $confirmingVoice) {
            Button("Delete my voice", role: .destructive, action: viewModel.deleteVoiceConfirmed)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your recording is deleted from our server and this phone. The people you talk to will hear your messages in the phone's voice. You can record again at any time.")
        }
        .alert("Delete your account?", isPresented: $confirmingAccount) {
            Button("Delete account", role: .destructive, action: viewModel.deleteAccountConfirmed)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(deleteWarning)
        }
    }

    /// Who the user is, and their voice as their people hear it, or the way to record it.
    private var slab: some View {
        HeaderSlab(spacing: 16, bottom: 22) {
            if let profile = viewModel.profile {
                HStack(spacing: 14) {
                    AvatarTile(name: profile.displayName, size: 56, style: .onSlab)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: profile.displayName).textRole(.name).lineLimit(2).minimumScaleFactor(0.7)
                            .accessibilityAddTraits(.isHeader)
                        Text("@\(profile.handle) · speaks \(profile.lang?.localName ?? "")").textRole(.preview).foregroundStyle(Palette.onGlaze2)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 12) {
                if viewModel.hasVoice {
                    HStack(spacing: 12) {
                        Button(action: viewModel.playVoiceTapped) {
                            Image(systemName: viewModel.playingVoice ? "pause.fill" : "play.fill")
                                .font(.system(size: 17)).foregroundStyle(Palette.onGold)
                                .frame(width: 48, height: 48)
                                .background(Palette.gold, in: RoundedRectangle(cornerRadius: 13))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(viewModel.playingVoice ? Text("Playing your voice") : Text("Play your voice"))
                        TimelineView(.animation(minimumInterval: 0.1, paused: !viewModel.playingVoice)) { context in
                            let total = max((viewModel.voiceLength ?? .seconds(20)) / .seconds(1), 0.1)
                            let played = playStarted.map { min(context.date.timeIntervalSince($0) / total, 1) } ?? 0
                            BrickWaveform(levels: brickLevels(for: viewModel.profile?.id ?? ""), played: played, idle: Palette.onGlaze.opacity(0.35))
                        }
                        if let language = viewModel.profile?.lang {
                            Chip(text: language.ownName, fill: Palette.onGlaze.opacity(0.16), foreground: Palette.onGlaze)
                        }
                    }
                    Text("This is how your people hear you").textRole(.preview).foregroundStyle(Palette.onGlaze2)
                } else {
                    Text("Be heard in your own voice").textRole(.bodyStrong)
                    Text("Used only to speak your own words. Without it, your messages use the phone's voice.")
                        .textRole(.preview).foregroundStyle(Palette.onGlaze2)
                    NavigationLink(value: ProfileDestination.recordVoice) {
                        Text("Record your voice")
                            .textRole(.bodyStrong).foregroundStyle(Palette.onGold)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Palette.gold, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
            .background(Palette.onGlaze.opacity(0.12), in: RoundedRectangle(cornerRadius: 18))
        }
        // The slab scrolls with the page: glaze above it fills the status bar, and the space a pull down opens.
        .background(alignment: .top) {
            Palette.glaze.frame(height: 1000).offset(y: -1000)
        }
    }

    /// The voice that is kept: that it is ready, recording it again, what is kept and why, and deleting it.
    private var voice: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "checkmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Palette.success)
                    .frame(width: 32, height: 32)
                    .background(Palette.successSoft, in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Your voice is ready").textRole(.previewStrong).foregroundStyle(Palette.ink)
                    if !voiceDetail.isEmpty {
                        Text(verbatim: voiceDetail).textRole(.caption).foregroundStyle(Palette.ink2)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            .padding(.horizontal, 4)
            GroupedCard {
                NavigationLink(value: ProfileDestination.recordVoice) {
                    CardRow(title: "Record my voice again")
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Your voice stays yours").textRole(.sectionSmall).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                promise("What we keep", "Your recording, on our server.")
                promise("What it's for", "Only to speak your own words, when someone plays a message you sent. Fish Audio makes the speech for us.")
                promise("Delete it any time", "Then your messages use the phone's voice.")
            }
            .padding(.horizontal, 4)
            Button("Delete my voice") { confirmingVoice = true }
                .buttonStyle(DangerButtonStyle())
        }
    }

    private func promise(_ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).textRole(.previewStrong).foregroundStyle(Palette.ink)
            Text(text).textRole(.caption).foregroundStyle(Palette.ink2)
        }
        .accessibilityElement(children: .combine)
    }

    private func plan(_ standing: Standing) -> some View {
        group("Plan") {
            CardRow(title: "Your plan", value: planLine(standing), detail: standing.plan.map(\.words), chevron: false)
            CardDivider()
            if standing.plan == .duo {
                NavigationLink(value: ProfileDestination.duo) {
                    CardRow(title: "Your Duo plan", value: duo.duo?.with?.shownName)
                }
                CardDivider()
            } else if standing.plan == .solo {
                // Apple's own view of the two plans: Duo is an upgrade there, at once.
                Button { paywall = true } label: { CardRow(title: "Share with one other person", chevron: false, tint: Palette.link) }
                CardDivider()
            }
            if standing.subscribed, !standing.guest {
                Button { managing = true } label: { CardRow(title: "Manage subscription", chevron: false, tint: Palette.link) }
                CardDivider()
            } else if !standing.subscribed {
                Button { paywall = true } label: {
                    CardRow(title: standing.state == .none ? "Start your free week" : "Subscribe", chevron: false, tint: Palette.link)
                }
                CardDivider()
            }
            Button {
                restoring = true
                Task {
                    // Asks Apple for this Apple account's purchases again, then hands them to the server.
                    try? await AppStore.sync()
                    await subscriptions.sync()
                    restoring = false
                }
            } label: {
                CardRow(title: restoring ? "Restoring…" : "Restore purchases", chevron: false, tint: Palette.link)
            }
            .disabled(restoring)
            if let problem = subscriptions.problem {
                Text(problem.words).textRole(.caption).foregroundStyle(Palette.ink2)
                    .padding(.horizontal, 16).padding(.bottom, 12)
            }
        }
    }

    private func group<Content: View>(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            GroupTitle(title: title)
            GroupedCard { content() }
        }
    }

    private func row(_ title: LocalizedStringKey, value: String? = nil, to destination: ProfileDestination) -> some View {
        NavigationLink(value: destination) {
            CardRow(title: title, value: value)
        }
    }

    /// Apple asks apps to say that deleting an account does not cancel a subscription, and how to cancel it.
    private var deleteWarning: String {
        let everything = String(localized: "Everything goes: your profile, your voice, and everything you said in your rooms. This can't be undone.")
        guard let standing = subscriptions.standing, standing.subscribed, !standing.guest else { return everything }
        return everything + " " + String(localized: "Your subscription is not cancelled with it: Apple keeps charging until you cancel it, under Manage subscription above, or in Settings, under your name, then Subscriptions.")
    }

    private var voiceDetail: String {
        let parts = [
            viewModel.voiceLength.map(clock),
            viewModel.keptVoice.map { String(localized: "recorded \($0.consentedAt.formatted(.dateTime.day().month(.abbreviated)))") },
        ]
        return parts.compactMap { $0 }.joined(separator: " · ")
    }
}

private extension TranscriptionRoute {
    var shortLabel: String {
        switch self {
        case .automatic: String(localized: "Automatic")
        case .onDevice: String(localized: "This device")
        case .cloud: String(localized: "Server")
        }
    }
}

private extension TranslateViewModel {
    var modelSummary: String {
        switch model {
        case .ready(let file):
            let bytes = (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            return String(localized: "Ready · \(bytes / (1024 * 1024)) MB on this phone")
        case .downloading, .verifying: return String(localized: "Downloading")
        case .missing, .failed: return String(localized: "Not on this phone")
        }
    }

    var speedSummary: String {
        guard deviceSpeed != nil else { return String(localized: "Not measured") }
        return deviceTooSlow ? String(localized: "Slow") : String(localized: "Fast")
    }
}

import AVFoundation
import SwiftUI

/// Chooses what the person sees from where they are: not signed in (welcome, then sign in), part way through
/// signing up (the step they reached), or in the app. The account is the one source of truth, so signing out, or a
/// session the server ended, brings them back to the welcome from anywhere.
struct AppRoot: View {
    let container: AppContainer
    let translate: TranslateViewModel
    let voiceSetup: VoiceSetupViewModel
    /// An ID from an invitation or a QR code that opened the app, offered once signed up.
    @Binding var addHandle: String?

    var body: some View {
        let account = container.account
        Group {
            if account.session != nil && account.step == .done && account.needsServicesConsent {
                // Before anything goes to the services that help: after signing up, and once for everyone who
                // signed up before the step was there.
                ServicesScreen(account: account)
            } else if account.session != nil && account.step == .done {
                MainTabs(container: container, translate: translate, voiceSetup: voiceSetup, addHandle: $addHandle)
            } else {
                // A new view, and so a new view model with fresh fields, for each person who signs in.
                OnboardingFlow(container: container, voiceSetup: voiceSetup)
                    .id(account.session?.profile.id ?? "signed out")
            }
        }
        .tint(Palette.link)
        .onChange(of: account.session?.token) { old, new in
            // Signing out, or deleting the account, leaves nothing of the person on this phone.
            if old != nil && new == nil {
                Task { await container.forgetLocalVoice() }
            }
        }
    }
}

/// Welcome, sign in, then the steps of signing up.
private struct OnboardingFlow: View {
    let container: AppContainer
    let voiceSetup: VoiceSetupViewModel

    @State private var viewModel: OnboardingViewModel
    @State private var signingIn = false

    init(container: AppContainer, voiceSetup: VoiceSetupViewModel) {
        self.container = container
        self.voiceSetup = voiceSetup
        _viewModel = State(initialValue: OnboardingViewModel(account: container.account, phoneLanguage: container.phoneLanguage))
    }

    var body: some View {
        let account = container.account
        let back = { viewModel.back(from: account.step) }
        Group {
            if account.session == nil {
                if signingIn {
                    SignInScreen(viewModel: viewModel, onBack: { signingIn = false })
                } else {
                    WelcomeScreen(onGetStarted: { signingIn = true })
                }
            } else {
                switch account.step {
                case .name: NameScreen(viewModel: viewModel, onBack: back)
                case .handle: HandleScreen(viewModel: viewModel, onBack: back)
                case .language: LanguageScreen(viewModel: viewModel, phoneLanguage: container.phoneLanguage, onBack: back)
                case .voice, .done:
                    VoiceSetupScreen(viewModel: voiceSetup, step: 4, onBack: back) { account.move(to: .done) }
                }
            }
        }
        .animation(.default, value: account.step)
    }
}

/// The signed-up app: Chats, Face to face and You in the system's tab bar, which iOS 26 draws in glass.
private struct MainTabs: View {
    let container: AppContainer
    let translate: TranslateViewModel
    let voiceSetup: VoiceSetupViewModel
    @Binding var addHandle: String?

    private enum TabID { case rooms, interpreter, profile }

    @State private var tab = TabID.rooms
    @State private var rooms: RoomsViewModel
    @State private var profile: ProfileViewModel
    @State private var roomsPath: [String] = []
    @State private var profilePath: [ProfileDestination] = []
    @State private var paywall = false
    @Environment(\.scenePhase) private var scenePhase

    init(container: AppContainer, translate: TranslateViewModel, voiceSetup: VoiceSetupViewModel, addHandle: Binding<String?>) {
        self.container = container
        self.translate = translate
        self.voiceSetup = voiceSetup
        _addHandle = addHandle
        _rooms = State(initialValue: RoomsViewModel(client: container.rooms, account: container.account, feed: container.roomFeed))
        _profile = State(initialValue: ProfileViewModel(account: container.account, voice: container.voice, player: container.player))
    }

    var body: some View {
        TabView(selection: $tab) {
            Tab("Chats", systemImage: "bubble.left", value: TabID.rooms) {
                NavigationStack(path: $roomsPath) {
                    RoomsScreen(viewModel: rooms, addHandle: $addHandle) { roomsPath.append($0.id) }
                        .navigationDestination(for: String.self) { roomID in
                            RoomDestination(container: container, roomID: roomID) {
                                tab = .profile
                                profilePath = [.recordVoice]
                            }
                        }
                }
            }
            Tab("Face to face", systemImage: "bubble.left.and.bubble.right", value: TabID.interpreter) {
                if container.subscriptions.voiceLocked {
                    LockedInterpreter { paywall = true }
                } else {
                    TranslateScreen(viewModel: translate, hasOwnVoice: container.voice.state.duration != nil)
                }
            }
            Tab("You", systemImage: "person.crop.circle", value: TabID.profile) {
                NavigationStack(path: $profilePath) {
                    ProfileScreen(viewModel: profile, translate: translate, subscriptions: container.subscriptions, duo: container.duo)
                        .navigationDestination(for: ProfileDestination.self) { destination in
                            profileDestination(destination)
                        }
                }
            }
            .badge(container.duo.duo?.invitations.count ?? 0)
        }
        .onChange(of: addHandle) { _, handle in
            if handle != nil {
                tab = .rooms
                roomsPath = []
            }
        }
        .onChange(of: container.notifications.roomToOpen, initial: true) { _, room in
            if let room {
                tab = .rooms
                roomsPath = [room]
                container.notifications.roomOpened()
            }
        }
        .task {
            // Apple asks for an address on every launch; it is the same one unless Apple has changed it.
            if await container.notifications.requestPermission() {
                UIApplication.shared.registerForRemoteNotifications()
            }
        }
        .task {
            await offerThePlansOnce()
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .background: container.roomFeed.pause()
            case .active: container.roomFeed.resume()
            default: break
            }
        }
        .onChange(of: scenePhase) { _, phase in
            // Back from Settings, where a subscription can be cancelled, or from buying elsewhere.
            guard phase == .active, container.account.token != nil else { return }
            Task {
                await container.subscriptions.refresh()
                await container.duo.refresh()
                await offerThePlansOnce()
            }
        }
        .onChange(of: translate.stage) { old, _ in
            // The free week's minutes ran out in Face to face: once the words have been said, in the phone's voice.
            if case .speaking(.phoneAllowanceUsed(.trial)) = old { paywall = true }
        }
        .onChange(of: paywall) { _, open in
            if !open { Task { await container.subscriptions.refresh() } }
        }
        .onChange(of: container.voice.state.duration == nil) { _, deleted in
            // The links to it stopped with the voice, and what it said is no longer offered to share.
            if deleted { container.spokenClip.clear() }
        }
        .paywall(isPresented: $paywall, subscriptions: container.subscriptions)
    }

    /// Someone new has the whole app for their free week, and no paywall (ADR 0044). The first time they come back
    /// with it over or used up, the plans are offered once, with "Not now".
    private func offerThePlansOnce() async {
        let subscriptions = container.subscriptions
        if subscriptions.standing == nil { await subscriptions.refresh() }
        guard let id = container.account.profile?.id, subscriptions.locked, subscriptions.standing?.freeWeekUsedUp == true else { return }
        let key = "plansOffered.\(id)"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        paywall = true
    }

    @ViewBuilder
    private func profileDestination(_ destination: ProfileDestination) -> some View {
        switch destination {
        case .name, .handle, .language:
            EditProfileScreen(container: container, field: destination) { profilePath.removeLast() }
        case .privacy:
            PrivacyScreen()
        case .blocked:
            BlockedScreen(client: container.rooms)
        case .duo:
            DuoScreen(plan: container.duo)
        case .links:
            ListeningLinksScreen(client: container.links) { container.spokenClip.linkStopped(id: $0) }
        case .advanced:
            AdvancedSettings(viewModel: translate)
        case .recordVoice:
            VoiceSetupScreen(viewModel: voiceSetup) {
                profilePath.removeAll { $0 == .recordVoice }
                Task { await profile.refresh() }
            }
            .toolbar(.hidden, for: .tabBar)
        }
    }
}

/// A room, with its own view model for as long as it is open.
private struct RoomDestination: View {
    let roomID: String
    let notifications: VoiceNoteNotifications
    let subscriptions: Subscriptions
    let onRecordVoice: () -> Void
    @State private var viewModel: RoomViewModel
    @Environment(\.scenePhase) private var scenePhase

    init(container: AppContainer, roomID: String, onRecordVoice: @escaping () -> Void) {
        self.roomID = roomID
        notifications = container.notifications
        subscriptions = container.subscriptions
        self.onRecordVoice = onRecordVoice
        _viewModel = State(
            initialValue: RoomViewModel(
                roomID: roomID,
                client: container.rooms,
                account: container.account,
                feed: container.roomFeed,
                recorder: container.recorder,
                transcriber: container.transcriber,
                player: container.messagePlayer,
                requestMicrophone: { await AVAudioApplication.requestRecordPermission() }
            )
        )
    }

    var body: some View {
        RoomScreen(viewModel: viewModel, subscriptions: subscriptions, onRecordVoice: onRecordVoice)
            // While the room is on the screen its notes appear as they arrive, so they need no notification, and
            // those that may have brought the person here are done with.
            .onAppear { notifications.roomOnScreen = roomID }
            .onDisappear {
                if notifications.roomOnScreen == roomID { notifications.roomOnScreen = nil }
            }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await notifications.clear(roomID: roomID)
                // So that a free week used up shows before something is recorded, not after.
                if subscriptions.standing?.inFreeWeek == true { await subscriptions.refresh() }
            }
    }
}

/// The name, ID or language, changed with the same screens as signing up.
private struct EditProfileScreen: View {
    let field: ProfileDestination
    let onSaved: () -> Void
    let phoneLanguage: Language?
    @State private var viewModel: OnboardingViewModel

    init(container: AppContainer, field: ProfileDestination, onSaved: @escaping () -> Void) {
        self.field = field
        self.onSaved = onSaved
        phoneLanguage = container.phoneLanguage
        _viewModel = State(
            initialValue: OnboardingViewModel(account: container.account, phoneLanguage: container.phoneLanguage, editing: true)
        )
    }

    var body: some View {
        Group {
            switch field {
            case .name: NameScreen(viewModel: viewModel, step: nil, button: "Save", onBack: onSaved)
            case .handle: HandleScreen(viewModel: viewModel, step: nil, button: "Save", onBack: onSaved)
            default: LanguageScreen(viewModel: viewModel, phoneLanguage: phoneLanguage, step: nil, button: "Save", onBack: onSaved)
            }
        }
        .navigationBarBackButtonHidden()
        .toolbar(.hidden, for: .tabBar)
        .onChange(of: viewModel.saved) { _, saved in if saved { onSaved() } }
    }
}

import AuthenticationServices
import SwiftUI

/// The steps of signing up shown with a progress bar. The speech model step is not designed yet.
let onboardingSteps = 4

/// The first screen: the promise, and a way in.
struct WelcomeScreen: View {
    let onGetStarted: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Lockup()
            Spacer()
            ShinarMark().frame(width: 200).frame(maxWidth: .infinity)
            Spacer()
            // The promise of the app, the website and the marketing alike (ADR 0033).
            Text("Break the language barrier. Be heard in your own voice.")
                .textRole(.title).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text("Talk to anyone. You speak your language. They hear theirs, in your voice.")
                .textRole(.body).foregroundStyle(Palette.ink2)
                .padding(.top, 12).padding(.bottom, 28)
            Button("Get started", action: onGetStarted).buttonStyle(PrimaryButtonStyle())
        }
        .padding(.horizontal, 28).padding(.vertical, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(Palette.ground)
    }
}

/// Sign in with Apple, with Apple's own button and sheet. Holding the line about email sign-in opens the sign-in for
/// test accounts, which the server gives fixed codes until it can send codes by mail.
struct SignInScreen: View {
    let viewModel: OnboardingViewModel
    let onBack: () -> Void

    /// Made fresh for each attempt: its hash goes to Apple, the raw value to the server.
    @State private var nonce = Nonce.random()
    @State private var testAccount = false
    @State private var testEmail = ""
    @State private var testCode = ""
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onBack) {
                Image(systemName: "chevron.left").font(.system(size: 22)).foregroundStyle(Palette.ink).frame(width: 44, height: 44)
            }
            .accessibilityLabel("Back")
            Text("Sign in to keep your conversations.")
                .textRole(.name).foregroundStyle(Palette.ink)
                .padding(.top, 24)
                .accessibilityAddTraits(.isHeader)
            Text("This is only to find your account on any phone. We never post anything.")
                .textRole(.body).foregroundStyle(Palette.ink2).padding(.top, 12)
            Spacer()
            if let problem = viewModel.signInProblem {
                Notice(text: problem).padding(.bottom, 16)
            }
            SignInWithAppleButton(.signIn) { request in
                nonce = Nonce.random()
                request.requestedScopes = [.fullName, .email]
                request.nonce = nonce.hashed
            } onCompletion: { result in
                completed(result)
            }
            // Apple's own colours: black on the white ground by day, white at night.
            .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
            .frame(height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .disabled(viewModel.signingIn)
            .overlay { if viewModel.signingIn { ProgressView().tint(colorScheme == .dark ? .black : .white) } }
            Text("Email sign-in is coming soon.")
                .textRole(.preview).foregroundStyle(Palette.inkMuted)
                .frame(maxWidth: .infinity).padding(.top, 18)
                .onLongPressGesture { testAccount = true }
            Text("By continuing you agree to the Terms and Privacy Policy.")
                .textRole(.caption).foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.top, 20)
        }
        .padding(.horizontal, 28).padding(.vertical, 16)
        .background(Palette.ground)
        .alert("Test account", isPresented: $testAccount) {
            TextField("Email", text: $testEmail)
                .textContentType(.username).keyboardType(.emailAddress)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            SecureField("Code", text: $testCode)
            Button("Sign in") {
                let (email, code) = (testEmail, testCode)
                Task { await viewModel.signInToTestAccount(email: email, code: code) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Sign in with the email and code of a test account.")
        }
    }

    private func completed(_ result: Result<ASAuthorization, any Error>) {
        switch result {
        case .success(let authorization):
            guard
                let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                let data = credential.identityToken,
                let token = String(data: data, encoding: .utf8)
            else {
                viewModel.signInFailed(cancelled: false)
                return
            }
            // Apple gives the name at the first sign-in only, and never puts it in the token.
            let name = credential.fullName.map { $0.formatted() }.flatMap { $0.isEmpty ? nil : $0 }
            let nonce = nonce
            // Traded on the server for what it needs to end the Apple sign-in when the account is deleted.
            let code = credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
            Task { await viewModel.signIn(identityToken: token, nonce: nonce, name: name, authorizationCode: code) }
        case .failure(let error):
            viewModel.signInFailed(cancelled: (error as? ASAuthorizationError)?.code == .canceled)
        }
    }
}

/// The frame of steps 1 to 3: header, question, content, and the button kept above the keyboard. With no `step`, as
/// when editing from the profile, the header is a back button alone.
private struct StepFrame<Content: View>: View {
    let step: Int?
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey?
    let button: LocalizedStringKey
    let buttonEnabled: Bool
    let saving: Bool
    let problem: String?
    let onBack: () -> Void
    let onContinue: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let step {
                OnboardingHeader(step: step, total: onboardingSteps, onBack: onBack)
            } else {
                Button(action: onBack) {
                    Image(systemName: "chevron.left").font(.system(size: 22)).foregroundStyle(Palette.ink).frame(width: 44, height: 44)
                }
                .accessibilityLabel("Back")
            }
            Text(title).textRole(.name).foregroundStyle(Palette.ink)
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle).textRole(.body).foregroundStyle(Palette.ink2).padding(.top, 8)
            }
            content.padding(.top, 20)
            if let problem {
                Notice(text: problem).padding(.top, 16)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .safeAreaInset(edge: .bottom) {
            Button(saving ? "Saving…" : button, action: onContinue)
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!buttonEnabled || saving)
                .padding(.horizontal, 16).padding(.bottom, 8)
        }
        .background(Palette.ground)
    }
}

struct NameScreen: View {
    @Bindable var viewModel: OnboardingViewModel
    var step: Int? = 1
    var button: LocalizedStringKey = "Continue"
    let onBack: () -> Void

    var body: some View {
        StepFrame(
            step: step, title: "What should people call you?", button: button,
            buttonEnabled: !viewModel.name.trimmingCharacters(in: .whitespaces).isEmpty,
            saving: viewModel.saving, problem: viewModel.problem, onBack: onBack, onContinue: viewModel.nameContinue
        ) {
            GlazeTextField(label: "Your name", text: $viewModel.name)
                .textContentType(.name)
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .onSubmit(viewModel.nameContinue)
            Text("Shown to the people you talk to.").textRole(.preview).foregroundStyle(Palette.ink2).padding(.top, 14)
        }
    }
}

struct HandleScreen: View {
    let viewModel: OnboardingViewModel
    var step: Int? = 2
    var button: LocalizedStringKey = "Continue"
    let onBack: () -> Void

    var body: some View {
        StepFrame(
            step: step, title: "Pick your ID.", subtitle: "This is how people find you.", button: button,
            buttonEnabled: viewModel.handleState == .available,
            saving: viewModel.saving, problem: viewModel.problem, onBack: onBack, onContinue: viewModel.handleContinue
        ) {
            GlazeTextField(label: "Your ID", text: Binding(get: { viewModel.handle }, set: { viewModel.handleChanged($0) }), prefix: "@") {
                switch viewModel.handleState {
                case .checking: ProgressView().tint(Palette.ink2)
                case .available: Image(systemName: "checkmark").foregroundStyle(Palette.ink)
                default: EmptyView()
                }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.asciiCapable)
            .submitLabel(.done)
            .onSubmit(viewModel.handleContinue)

            Group {
                switch viewModel.handleState {
                case .available:
                    Label("Available", systemImage: "checkmark.circle.fill").textRole(.previewStrong).foregroundStyle(Palette.success)
                case .invalid(let rule), .unchecked(let rule):
                    Text(rule).textRole(.preview).foregroundStyle(Palette.ink)
                case .taken(let suggestions):
                    VStack(alignment: .leading, spacing: 10) {
                        Text("@\(viewModel.handle) is taken. These are free:").textRole(.preview).foregroundStyle(Palette.ink2)
                        HStack(spacing: 8) {
                            ForEach(suggestions, id: \.self) { suggestion in
                                SuggestionChip(text: "@\(suggestion)") { viewModel.handleChanged(suggestion) }
                            }
                        }
                    }
                case .checking, .empty:
                    EmptyView()
                }
            }
            .padding(.top, 12)
            Text("Letters, numbers, dots and underscores.").textRole(.preview).foregroundStyle(Palette.ink2).padding(.top, 24)
        }
    }
}

/// Which language the person speaks: theirs, suggested from the phone, or any of Whisper's 99.
struct LanguageScreen: View {
    @Bindable var viewModel: OnboardingViewModel
    let phoneLanguage: Language?
    var step: Int? = 3
    var button: LocalizedStringKey?
    let onBack: () -> Void

    @State private var query = ""
    private let all = WhisperLanguages.all.sorted { $0.localName < $1.localName }

    var body: some View {
        StepFrame(
            step: step, title: "Which language do you speak?",
            button: button ?? viewModel.language.map { language -> LocalizedStringKey in "Continue in \(language.ownName)" } ?? "Continue",
            buttonEnabled: viewModel.language != nil,
            saving: viewModel.saving, problem: viewModel.problem, onBack: onBack, onContinue: viewModel.languageContinue
        ) {
            GlazeTextField(label: "Search languages", text: $query, placeholder: "Search \(all.count) languages", compact: true, systemImage: "magnifyingglass")
            List {
                if let phoneLanguage, query.isEmpty {
                    Section("From your phone") {
                        row(phoneLanguage, detail: Locale.current.region.flatMap { Locale.current.localizedString(forRegionCode: $0.identifier) })
                    }
                }
                Section {
                    ForEach(shown, id: \.tag) { row($0, detail: nil) }
                } header: {
                    if query.isEmpty && phoneLanguage != nil { Text("All languages") }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .contentMargins(.horizontal, 0, for: .scrollContent)
        }
    }

    private var shown: [Language] {
        guard !query.isEmpty else { return all }
        return all.filter { $0.ownName.localizedCaseInsensitiveContains(query) || $0.localName.localizedCaseInsensitiveContains(query) }
    }

    private func row(_ language: Language, detail: String?) -> some View {
        Button {
            viewModel.language = language
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.ownName).textRole(.body).foregroundStyle(Palette.ink)
                    if let detail { Text(detail).textRole(.caption).foregroundStyle(Palette.ink2) }
                }
                Spacer()
                if viewModel.language == language {
                    Image(systemName: "checkmark").foregroundStyle(Palette.ink).accessibilityLabel("Selected")
                } else if detail == nil, language.localName != language.ownName {
                    Text(language.localName).textRole(.caption).foregroundStyle(Palette.ink2)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Palette.surface)
    }
}

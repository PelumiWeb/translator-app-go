import CoreImage.CIFilterBuiltins
import SwiftUI
import Vision
import VisionKit

/// Adding someone: an invitation in the other person's language, or the user's QR code, then their ID, typed or
/// scanned, and who it finds.
struct AddSomeoneSheet: View {
    let viewModel: RoomsViewModel
    let me: Profile
    let onClose: () -> Void

    @State private var showingCode = false
    /// The language of the last invitation, kept for the next: people tend to invite their own circle.
    @AppStorage("inviteLanguage") private var inviteTag = ""
    @State private var scanning = false
    @State private var scanProblem: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HeaderSlab(bottom: 24) {
                    SlabButton(systemImage: "xmark", label: "Close", action: onClose)
                    Text("Add someone").textRole(.title).accessibilityAddTraits(.isHeader)
                    Text("Share your ID or QR code with the people you want to talk to. Nobody can search for you by name.")
                        .textRole(.preview).foregroundStyle(Palette.onGlaze2)
                }
                // The slab scrolls with the sheet: glaze above it fills the space a pull down opens.
                .background(alignment: .top) {
                    Palette.glaze.frame(height: 1000).offset(y: -1000)
                }
                VStack(alignment: .leading, spacing: 22) {
                    yours
                    theirs
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 22)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.ground)
        .fullScreenCover(isPresented: $scanning) {
            CodeScanner { raw in
                scanning = false
                if let handle = handle(fromCode: raw) {
                    viewModel.lookupChanged(handle)
                } else {
                    scanProblem = String(localized: "That code isn't a \(Brand.name) ID. Ask them to open Add someone, then QR code.")
                }
            } onCancel: {
                scanning = false
            }
            .ignoresSafeArea()
        }
    }

    /// The user's ID, to send as an invitation or show as a code.
    private var yours: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Your ID").textRole(.previewStrong).foregroundStyle(Palette.ink2).accessibilityAddTraits(.isHeader)
            Text(verbatim: "@\(me.handle)")
                .textRole(.section)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .background(Palette.field, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.line, lineWidth: 1.5))
                .textSelection(.enabled)
            VStack(spacing: 10) { shareButtons }
            if showingCode {
                VStack(spacing: 12) {
                    QRCodeImage(text: addLink(me.handle).absoluteString)
                        .padding(16)
                        .frame(width: 220, height: 220)
                        .background(Palette.onGlaze, in: RoundedRectangle(cornerRadius: 16))
                        .accessibilityLabel("Your QR code, for @\(me.handle)")
                    Text("Let them scan this with their phone's camera, or the app.")
                        .textRole(.preview).foregroundStyle(Palette.ink2)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(18)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
    }

    @ViewBuilder
    private var shareButtons: some View {
        theirLanguage
        let language = inviteLanguage
        ShareLink(
            item: inviteLink(me.handle, in: language),
            message: Text(verbatim: inviteMessage(from: firstName, handle: me.handle, in: language))
        ) {
            Label("Send an invite", systemImage: "square.and.arrow.up")
        }
        .buttonStyle(PrimaryButtonStyle())
        Text("The invite is in \(language.ownName). If they don't have \(Brand.name) yet, the link shows them how to get it.")
            .textRole(.caption).foregroundStyle(Palette.ink2)
            .frame(maxWidth: .infinity, alignment: .leading)
        Button { showingCode.toggle() } label: {
            Label("QR code", systemImage: "qrcode")
        }
        .buttonStyle(SecondaryButtonStyle())
        .accessibilityValue(showingCode ? Text("Shown") : Text("Hidden"))
    }

    /// The language the invitation is written in: theirs, as the user says. The last one chosen, else the user's own.
    private var theirLanguage: some View {
        Menu {
            Picker("They speak", selection: Binding(get: { inviteLanguage }, set: { inviteTag = $0.tag })) {
                ForEach(Language.withAppWords, id: \.self) { language in
                    Text(verbatim: language.ownName).tag(language)
                }
            }
        } label: {
            // Side by side while both fit; at large text sizes, the language under its label.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Text("They speak").textRole(.body).foregroundStyle(Palette.ink).fixedSize()
                    Spacer(minLength: 8)
                    chosenLanguage.fixedSize()
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("They speak").textRole(.body).foregroundStyle(Palette.ink)
                    chosenLanguage
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Palette.field, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Palette.line, lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private var chosenLanguage: some View {
        HStack(spacing: 6) {
            Text(verbatim: inviteLanguage.ownName).textRole(.bodyStrong).foregroundStyle(Palette.link)
            Image(systemName: "chevron.up.chevron.down").imageScale(.small).foregroundStyle(Palette.link)
        }
    }

    private var inviteLanguage: Language {
        let languages = Language.withAppWords
        if languages.contains(Language(inviteTag)) { return Language(inviteTag) }
        if let mine = me.lang, languages.contains(mine) { return mine }
        return .english
    }

    /// The name the invitation is signed with, as the person card shows people.
    private var firstName: String {
        me.displayName.split(separator: " ").first.map(String.init) ?? "@\(me.handle)"
    }

    /// Their ID, typed or scanned, and who it finds.
    @ViewBuilder
    private var theirs: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Their ID").textRole(.section).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            GlazeTextField(label: "Their ID", text: Binding(get: { viewModel.lookupHandle }, set: { viewModel.lookupChanged($0) }), placeholder: "their.id", prefix: "@") {
                if viewModel.lookup == .searching { ProgressView().tint(Palette.ink2) }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.asciiCapable)
            switch viewModel.lookup {
            case .found(let person): PersonCard(person: person, me: me, opening: viewModel.opening, onAdd: viewModel.addTapped)
            case .notFound(let reason): Notice(text: reason).frame(maxWidth: .infinity, alignment: .leading)
            case .idle, .searching: EmptyView()
            }
            if let scanProblem {
                Notice(text: scanProblem)
            }
            Button {
                scanProblem = nil
                if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    scanning = true
                } else {
                    scanProblem = String(localized: "The camera can't scan here. Allow camera access in Settings, or add them by ID.")
                }
            } label: {
                Label("Scan their code", systemImage: "qrcode.viewfinder")
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }
}

/// Who was found: their name, the language they speak, and Add; then what each will hear.
private struct PersonCard: View {
    let person: Profile
    let me: Profile
    let opening: Bool
    let onAdd: () -> Void

    var body: some View {
        let first = person.displayName.split(separator: " ").first.map(String.init) ?? "@\(person.handle)"
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                AvatarTile(name: person.shownName, size: 44)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: person.shownName).textRole(.bodyStrong).foregroundStyle(Palette.ink)
                    Text("Speaks \(person.lang?.localName ?? "")").textRole(.caption).foregroundStyle(Palette.ink2)
                }
                Spacer(minLength: 8)
                Button(opening ? "Opening…" : "Add \(first)", action: onAdd)
                    .buttonStyle(GoldButtonStyle())
                    .disabled(opening)
            }
            // Pronouns are not known, so the sentence is written around them.
            Text("You'll hear \(first) in \(me.lang?.localName ?? ""), in their own voice. They'll hear you in \(person.lang?.localName ?? ""), in yours.")
                .textRole(.caption).foregroundStyle(Palette.ink2)
        }
        .padding(12)
        .background(Palette.field, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Palette.lineSoft, lineWidth: 1.5))
    }
}

/// A QR code of `text`, from Core Image, drawn crisp: dark modules on a white tile, as scanners expect, in both modes.
private struct QRCodeImage: View {
    let text: String

    var body: some View {
        if let image = Self.render(text) {
            Image(decorative: image, scale: 1)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .colorMultiply(Palette.onGold)
        }
    }

    private static func render(_ text: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}

/// VisionKit's live scanner, set to QR codes; it asks for the camera itself.
private struct CodeScanner: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    let onCancel: () -> Void

    func makeUIViewController(context: Context) -> UINavigationController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        scanner.navigationItem.leftBarButtonItem = UIBarButtonItem(
            systemItem: .cancel,
            primaryAction: UIAction { _ in onCancel() }
        )
        try? scanner.startScanning()
        return UINavigationController(rootViewController: scanner)
    }

    func updateUIViewController(_ controller: UINavigationController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onCode: onCode)
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        private var done = false

        init(onCode: @escaping (String) -> Void) {
            self.onCode = onCode
        }

        func dataScanner(_ scanner: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            guard !done else { return }
            for case .barcode(let code) in items {
                if let raw = code.payloadStringValue {
                    done = true
                    scanner.stopScanning()
                    onCode(raw)
                    return
                }
            }
        }
    }
}

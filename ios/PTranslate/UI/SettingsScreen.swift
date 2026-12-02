import SwiftUI

@MainActor
private func sectionHeader(_ title: String) -> some View {
    Text(title)
        .textRole(.captionStrong)
        .foregroundStyle(Palette.ink2)
        .textCase(nil)
}

/// Advanced, opened from the profile: how speech is turned into text, the speech model on the phone, its speed, and
/// the last result's details.
struct AdvancedSettings: View {
    let viewModel: TranslateViewModel

    var body: some View {
        List {
            if viewModel.onDeviceAvailable {
                onDevice
            } else {
                Section {
                    Text("On the server. This iPhone's processor is too old for the speech model, so every recording is sent to the server.")
                        .textRole(.body)
                } header: {
                    sectionHeader("Turn speech into text")
                }
                .listRowBackground(Palette.surface)
            }

            if viewModel.details != nil || viewModel.routing != nil {
                Section {
                    if let details = viewModel.details {
                        Text(details).textRole(.caption)
                    }
                    if let routing = viewModel.routing {
                        Text(routing).textRole(.caption)
                    }
                } header: {
                    sectionHeader("Last result")
                }
                .listRowBackground(Palette.surface)
            }
        }
        .foregroundStyle(Palette.ink)
        .scrollContentBackground(.hidden)
        .background(Palette.ground)
        .navigationTitle("Advanced")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The route, the model and its speed, on a phone that can run the model.
    @ViewBuilder
    private var onDevice: some View {
        Section {
            Picker("Turn speech into text", selection: Binding(get: { viewModel.route }, set: { viewModel.routeSelected($0) })) {
                ForEach(TranscriptionRoute.allCases, id: \.self) { route in
                    Text(route.label).tag(route)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            .textRole(.body)
        } header: {
            sectionHeader("Turn speech into text")
        } footer: {
            Text(viewModel.route.description)
                .textRole(.caption)
                .foregroundStyle(Palette.ink2)
        }
        .listRowBackground(Palette.surface)

        Section {
            ModelStatus(model: viewModel.model, onDownload: viewModel.downloadModelTapped)
        } header: {
            sectionHeader("Speech model on this phone")
        }
        .listRowBackground(Palette.surface)

        if case .ready = viewModel.model {
            Section {
                Text(speedDescription)
                    .textRole(.body)
                if !viewModel.measuringSpeed {
                    Button("Measure again", action: viewModel.measureSpeedTapped)
                        .textRole(.body)
                }
            } header: {
                sectionHeader("This phone's speed")
            }
            .listRowBackground(Palette.surface)
        }
    }

    private var speedDescription: String {
        if viewModel.measuringSpeed { return "Measuring…" }
        guard let speed = viewModel.deviceSpeed else { return "Not measured yet" }
        let figure = String(format: "%.2fx real time", speed)
        return viewModel.deviceTooSlow ? "\(figure). Too slow, so the server is used" : figure
    }
}

/// Where the on-device speech model stands, and the download.
private struct ModelStatus: View {
    let model: ModelState
    let onDownload: () -> Void

    var body: some View {
        switch model {
        case .missing:
            Text("Not on this phone yet. It is 57 MB; Wi-Fi is best.")
                .textRole(.body)
            Button("Download speech model", action: onDownload)
                .buttonStyle(PrimaryButtonStyle())
        case .downloading(let bytes, let total):
            Text("Downloading: \(bytes / 1_048_576) of \(total / 1_048_576) MB")
                .textRole(.body)
            ProgressView(value: total > 0 ? Double(bytes) / Double(total) : 0)
                .tint(Palette.glaze)
        case .verifying:
            Text("Checking the download")
                .textRole(.body)
            ProgressView()
        case .failed(let reason):
            Text(reason)
                .textRole(.body)
            // The partial download is kept, so this continues, not restarts.
            Button("Try again", action: onDownload)
                .buttonStyle(PrimaryButtonStyle())
        case .ready:
            Text("Ready. Speech can be turned into text on this phone, offline.")
                .textRole(.body)
        }
    }
}

private extension TranscriptionRoute {
    var label: String {
        switch self {
        case .automatic: "Automatic"
        case .onDevice: "This phone only"
        case .cloud: "The server"
        }
    }

    // The automatic route can upload audio without asking each time, so it says so.
    var description: String {
        switch self {
        case .automatic: "On this phone when it can. Otherwise your recording is sent to the server."
        case .onDevice: "On this phone only. Nothing is uploaded."
        case .cloud: "Every recording is sent to the server."
        }
    }
}

"""Turns a copy of ios/ into the app that plays the App Store scenes.

    python3 prepare.py <path to the copy of ios/>

Every edit must find exactly what it replaces, so a change in the app that
matters here stops this script instead of giving a wrong picture.
"""
import pathlib
import shutil
import sys

ios = pathlib.Path(sys.argv[1]).resolve()
here = pathlib.Path(__file__).resolve().parent
assert (ios / "PTranslate.xcodeproj").exists(), "not a copy of ios/"
assert "scratchpad" in str(ios) or "tmp" in str(ios), "only ever on a throwaway copy"


def edit(name, *pairs):
    path = ios / "PTranslate" / name
    text = path.read_text()
    for old, new in pairs:
        assert text.count(old) == 1, f"{name}: found {text.count(old)} of: {old}"
        text = text.replace(old, new)
    path.write_text(text)


shutil.copy(here / "Demo.swift", ios / "PTranslate" / "Demo.swift")

edit(
    "AppContainer.swift",
    ("= EngineAudioRecorder()", "= DemoRecorder()"),
    ("= EngineAudioPlayer()", "= DemoPlayer()"),
    ("= MLKitTranslator()", "= DemoTranslator()"),
    ("KeychainSessionStore(defaults: .standard)", "DemoSession()"),
    ("UserDefaultsOnboardingProgress(defaults: .standard)", "DemoProgress()"),
    ("        self.synthesizer = synthesizer\n", "        self.synthesizer = DemoSynthesizer()\n"),
    ("        self.transcriber = transcriber\n", "        self.transcriber = DemoTranscriber()\n"),
    ("            transcriber: transcriber,\n", "            transcriber: DemoTranscriber(),\n"),
    ("            synthesizer: synthesizer\n", "            synthesizer: DemoSynthesizer()\n"),
)

# No permission question over the picture, and the scene's own steps.
edit(
    "UI/AppRoot.swift",
    ("            if await container.notifications.requestPermission() {", "            if false {"),
    ("        .task {\n            await offerThePlansOnce()\n        }", "        .task { await playScene() }"),
    (
        "    /// Someone new has the whole app",
        '''    private func playScene() async {
        func wait(_ seconds: Double) async { try? await Task.sleep(for: .seconds(seconds)) }
        let rosa = "11111111-0000-4000-8000-000000000001"
        switch Demo.shot {
        case "room", "roomplay", "record", "preview":
            await wait(3.5) // from Chats, as a person would: opened at launch, the clock stays dark
            roomsPath = [rosa]
            await wait(2.5)
            guard let room = Demo.room, let note = room.messages.last(where: { !$0.mine }) else { return }
            switch Demo.shot {
            case "roomplay":
                room.originalToggled(note)
                room.playTapped(note)
            case "record":
                room.micTapped()
            case "preview":
                room.playTapped(note)
                await wait(8)
                room.micTapped()
                await wait(4.5)
                room.sendNoteTapped()
            default: break
            }
        case "face", "facepreview":
            tab = .interpreter
            await wait(3)
            translate.recordTapped()
            await wait(3.5)
            translate.recordTapped()
        case "add":
            addHandle = "abuela.rosa"
        case "you": tab = .profile
        default: break
        }
    }

    /// Someone new has the whole app''',
    ),
    ("                requestMicrophone: { await AVAudioApplication.requestRecordPermission() }\n            )\n        )",
     "                requestMicrophone: { true }\n            )\n        )"),
    ("            // While the room is on the screen its notes", "            .onAppear { Demo.room = viewModel }\n            // While the room is on the screen its notes"),
)
edit(
    "PTranslateApp.swift",
    ("{ await AVAudioApplication.requestRecordPermission() }", "{ true }"),
    ("    @State private var covering = true", "    @State private var covering = false"),
    ("            .onOpenURL { url in", '''            .task {
                guard Demo.shot == "voice" else { return }
                try? await Task.sleep(for: .seconds(2))
                voiceSetup.recordTapped()
            }
            .onOpenURL { url in'''),
)
print("ready")

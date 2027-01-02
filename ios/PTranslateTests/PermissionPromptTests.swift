import Foundation
import Testing
@testable import PTranslate

/// What the microphone and camera prompts say, read from the built app. App Review refused version 1.0 because English
/// had no entry in `InfoPlist.xcstrings`, and Xcode then ships the key's name as the text.
struct PermissionPromptTests {
    @Test(arguments: ["NSMicrophoneUsageDescription", "NSCameraUsageDescription"])
    func everyLanguageExplainsThePrompt(key: String) throws {
        let languages = Bundle.main.localizations.filter { $0 != "Base" }
        #expect(languages.count == 21)
        for language in languages {
            let file = try #require(Bundle.main.url(forResource: "InfoPlist", withExtension: "strings", subdirectory: nil, localization: language), "\(language)")
            let text = try #require(NSDictionary(contentsOf: file)?[key] as? String, "\(language)")
            #expect(!text.contains("UsageDescription"), "\(language)")
            #expect(text.count > 30, "\(language): \(text)")
        }
    }
}

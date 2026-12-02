import Testing
@testable import PTranslate

/// Which word lights as a clip plays, with no timings from the server: each word its share of the clip by its length.
struct LitTranscriptTests {
    private let words = ["Ven", "en", "agosto", "mijo."]

    @Test(arguments: [
        (0.0, 0), (0.18, 0),
        (0.19, 1), (0.31, 1),
        (0.32, 2), (0.68, 2),
        (0.69, 3), (1.0, 3),
    ])
    func eachWordTakesItsShareOfTheClipByLength(progress: Double, word: Int) {
        #expect(spokenWord(at: progress, in: words) == word)
    }

    @Test func progressOutsideTheClipStaysOnItsEnds() {
        #expect(spokenWord(at: -0.5, in: words) == 0)
        #expect(spokenWord(at: 1.5, in: words) == 3)
    }

    @Test func noWordsIsTheFirstPlace() {
        #expect(spokenWord(at: 0.5, in: []) == 0)
    }
}

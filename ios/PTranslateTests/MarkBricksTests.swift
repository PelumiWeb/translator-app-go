import SwiftUI
import Testing

@testable import PTranslate

struct MarkBricksTests {
    @Test func theMarkFillsItsCroppedViewBox() {
        #expect(MarkBrick.all.count == 10)
        let mark = MarkBrick.all.map(\.path.boundingRect).reduce(CGRect.null) { $0.union($1) }
        #expect(MarkBrick.tightViewBox.contains(mark))
        // A margin of a few units each side; an arc bulging the wrong way would leave more, or spill out.
        #expect(abs(mark.width - 516) < 2)
        #expect(abs(mark.height - 876) < 2)
    }

    @Test func theSecondVoiceIsTheFirstTurnedAround() {
        for index in 0..<MarkBrick.firstVoiceCount {
            let first = MarkBrick.all[index].path.boundingRect
            let opposite = MarkBrick.all[9 - index].path.boundingRect
            #expect(abs(first.midX + opposite.midX - 1024) < 1)
            #expect(abs(first.midY + opposite.midY - 1024) < 1)
        }
    }
}

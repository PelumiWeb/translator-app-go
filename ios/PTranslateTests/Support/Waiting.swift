import Testing

/// Waits until `condition` holds, and fails the test if it still does not after 10 seconds and 500 looks.
///
/// Both, because either alone runs out on a busy build machine: a number of looks can pass before the work waited for
/// has run, and one long stall of the main actor can use up the time before that work has had a single turn.
@MainActor
func waitUntil(sourceLocation: SourceLocation = #_sourceLocation, _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(10)
    var looks = 0
    while !condition(), looks < 500 || ContinuousClock.now < deadline {
        looks += 1
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(condition(), "Still waiting after 10 seconds", sourceLocation: sourceLocation)
}

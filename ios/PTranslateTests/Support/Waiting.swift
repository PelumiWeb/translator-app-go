import Testing

/// Waits until `condition` holds, and fails the test if it still does not after 10 seconds. Measured in time, not in
/// turns of the main actor: on a busy build machine a fixed number of turns can pass before the work waited for runs.
@MainActor
func waitUntil(sourceLocation: SourceLocation = #_sourceLocation, _ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(10)
    while !condition(), ContinuousClock.now < deadline {
        try await Task.sleep(for: .milliseconds(5))
    }
    try #require(condition(), "Still waiting after 10 seconds", sourceLocation: sourceLocation)
}

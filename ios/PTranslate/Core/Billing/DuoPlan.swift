import Foundation
import Observation

/// Where the user stands with Duo plans (ADR 0043): the one they pay for or share, and who has invited them to one.
struct Duo: Decodable, Equatable, Sendable {
    enum Role: String, Decodable, Sendable {
        case payer, member
    }

    struct Person: Decodable, Equatable, Sendable {
        let id: String
        let displayName: String
        let handle: String

        var shownName: String { displayName.isEmpty ? "@\(handle)" : displayName }

        enum CodingKeys: String, CodingKey {
            case id, handle
            case displayName = "display_name"
        }
    }

    struct Invitation: Decodable, Equatable, Identifiable, Sendable {
        let id: String
        let from: Person
    }

    /// Nil for someone with no Duo plan.
    let role: Role?
    /// The other person: who holds the second place or is invited to it, or who pays.
    let with: Person?
    /// The other person has accepted.
    let joined: Bool
    /// A member's own subscription still renews, though the plan covers them.
    let paysToo: Bool
    let invitations: [Invitation]

    init(role: Role? = nil, with: Person? = nil, joined: Bool = false, paysToo: Bool = false, invitations: [Invitation] = []) {
        self.role = role
        self.with = with
        self.joined = joined
        self.paysToo = paysToo
        self.invitations = invitations
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        role = try? container.decodeIfPresent(Role.self, forKey: .role)
        with = try container.decodeIfPresent(Person.self, forKey: .with)
        joined = try container.decodeIfPresent(Bool.self, forKey: .joined) ?? false
        paysToo = try container.decodeIfPresent(Bool.self, forKey: .paysToo) ?? false
        invitations = try container.decodeIfPresent([Invitation].self, forKey: .invitations) ?? []
    }

    enum CodingKeys: String, CodingKey {
        case role, with, joined, invitations
        case paysToo = "pays_too"
    }
}

/// The Duo plan's second place: inviting, accepting, and ending it, whichever of the two asks. Every answer from the
/// server is the whole state, and changes what the user may send, so the subscription is asked for again after each.
@MainActor
@Observable
final class DuoPlan {
    /// Nil until the server has said, from a server without it, and when no one is signed in.
    private(set) var duo: Duo?
    private(set) var problem: String?
    private(set) var busy = false

    @ObservationIgnored private let client: BillingClient
    @ObservationIgnored private let onChange: @MainActor () async -> Void

    /// - Parameter onChange: told when who shares the plan has changed.
    init(client: BillingClient, onChange: @escaping @MainActor () async -> Void) {
        self.client = client
        self.onChange = onChange
    }

    /// On failure, what was known stays.
    func refresh() async {
        if let latest = try? await client.duo() { duo = latest }
    }

    /// Invites the person with this ID, as typed. Returns whether they were.
    @discardableResult
    func invite(_ typed: String) async -> Bool {
        let handle = Handles.normalise(typed)
        if let broken = Handles.problem(with: handle) {
            problem = broken
            return false
        }
        return await change { try await $0.inviteToDuo(handle: handle) }
    }

    func accept(_ invitation: Duo.Invitation) async {
        await change { try await $0.acceptDuo(invitationID: invitation.id) }
    }

    func decline(_ invitation: Duo.Invitation) async {
        await change { try await $0.declineDuo(invitationID: invitation.id) }
    }

    /// The payer takes the second place back or withdraws the invitation; the member leaves.
    func leave() async {
        await change { try await $0.leaveDuo() }
    }

    func signedOut() {
        duo = nil
        problem = nil
    }

    @discardableResult
    private func change(_ request: (BillingClient) async throws -> Duo) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        problem = nil
        do {
            duo = try await request(client)
            await onChange()
            return true
        } catch {
            problem = Self.words(for: (error as? BackendError)?.code)
            // It may have been refused because something changed: an invitation withdrawn, say.
            await refresh()
            return false
        }
    }

    static func words(for code: String?) -> String {
        switch code {
        case "user_not_found": String(localized: "No one has that ID.")
        case "cannot_invite_self": String(localized: "That's your own ID.")
        case "seat_taken": String(localized: "Someone is already in your plan, or invited to it.")
        case "seat_changed": String(localized: "The second person can change once a month. Try again after your plan renews.")
        case "invitation_not_found": String(localized: "That invitation is no longer open.")
        case "own_duo": String(localized: "You have a Duo plan of your own.")
        case "in_another_duo": String(localized: "You're already in someone else's plan. Leave it first.")
        default: String(localized: "That didn't work just now. Please try again.")
        }
    }
}

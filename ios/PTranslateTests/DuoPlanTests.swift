import Foundation
import Testing
@testable import PTranslate

/// The Duo plan's second place: over the wire, and what each answer changes (ADR 0043).
@MainActor
struct DuoPlanTests {
    private let server = StubServer()
    private let client: BillingClient

    init() {
        client = BillingClient(rest: Rest(baseURL: server.baseURL, session: server.session, token: { "tok" }, sessionEnded: {}))
    }

    private final class Count { var changes = 0 }
    private let count = Count()
    private func plan() -> DuoPlan { DuoPlan(client: client) { [count] in count.changes += 1 } }

    private let rosa = #"{"id":"u-2","display_name":"Rosa","handle":"rosa.m"}"#
    private let none = #"{"joined":false,"pays_too":false,"invitations":[]}"#

    @Test func aGuestIsReadWithoutThePayersRenewal() async throws {
        server.enqueue(.json(status: 200, body: #"{"required":true,"state":"active","renews":false,"plan":"duo","guest":true}"#))
        let standing = try await client.standing()
        #expect(standing.plan == .duo && standing.guest && standing.canSend && standing.startsAgain == nil)

        // A plan from a newer server, or none from an older one, is no reason to fail.
        server.enqueue(.json(status: 200, body: #"{"required":true,"state":"active","renews":true,"plan":"team"}"#))
        let newer = try await client.standing()
        #expect(newer.plan == nil && !newer.guest && newer.canSend)
    }

    @Test func invitingSendsTheIDAsTheServerKeepsIt() async {
        let plan = plan()
        #expect(await plan.invite("@a") == false)
        #expect(plan.problem != nil && server.requests.isEmpty, "an ID that breaks the rules is not sent")

        server.enqueue(.json(status: 201, body: #"{"role":"payer","with":\#(rosa),"joined":false,"pays_too":false,"invitations":[]}"#))
        #expect(await plan.invite(" @Rosa.M "))
        #expect(plan.duo == Duo(role: .payer, with: .init(id: "u-2", displayName: "Rosa", handle: "rosa.m")))
        #expect(plan.problem == nil && count.changes == 1)
        #expect(server.requests.first?.path == "/v1/me/duo/seat")
    }

    @Test func acceptingAndLeaving() async {
        let plan = plan()
        server.enqueue(.json(status: 200, body: #"{"joined":false,"pays_too":false,"invitations":[{"id":"i-1","from":\#(rosa),"invited_at":"2026-12-29T09:00:00Z"}]}"#))
        await plan.refresh()
        let invitation = plan.duo!.invitations[0]
        #expect(invitation.from.shownName == "Rosa" && plan.duo?.role == nil)

        server.enqueue(.json(status: 200, body: #"{"role":"member","with":\#(rosa),"joined":true,"pays_too":true,"invitations":[]}"#))
        await plan.accept(invitation)
        #expect(plan.duo?.role == .member && plan.duo?.paysToo == true && count.changes == 1)

        server.enqueue(.json(status: 200, body: none))
        await plan.leave()
        #expect(plan.duo == Duo() && count.changes == 2)
        #expect(server.requests.map(\.path) == ["/v1/me/duo", "/v1/me/duo/invitations/i-1/accept", "/v1/me/duo/seat"])
        #expect(server.requests.map(\.method) == ["GET", "POST", "DELETE"])
    }

    @Test func aRefusalSaysWhyAndReadsWhereThingsStand() async {
        let plan = plan()
        server.enqueue(.json(status: 409, body: #"{"error":{"code":"seat_changed","message":"no"}}"#))
        server.enqueue(.json(status: 200, body: #"{"role":"payer","joined":false,"pays_too":false,"invitations":[]}"#))
        #expect(await plan.invite("rosa.m") == false)
        #expect(plan.problem == "The second person can change once a month. Try again after your plan renews.")
        #expect(plan.duo?.role == .payer && count.changes == 0)
    }
}

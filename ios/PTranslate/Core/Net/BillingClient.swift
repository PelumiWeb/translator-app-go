import Foundation

/// Where the user stands with the subscription, as the server works it out from Apple's signed records (ADR 0034).
struct Standing: Decodable, Equatable, Sendable {
    enum State: String, Decodable, Sendable {
        /// Never subscribed, and the free week is over.
        case none
        /// In the free week, which the server gives with nothing bought (ADR 0044).
        case trial
        case active
        /// A payment failed and Apple is retrying: still allowed to send meanwhile.
        case grace
        /// Ended, cancelled or refunded.
        case expired

        /// A state from a newer server reads as not subscribed: the paywall, not a crash.
        init(from decoder: any Decoder) throws {
            self = State(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .none
        }
    }

    enum Plan: String, Decodable, Sendable {
        case solo
        /// For two people, who share what it includes (ADR 0043).
        case duo
    }

    /// How much of their limits the user has used: over the free trial, the month, or the last 24 hours.
    struct Usage: Decodable, Equatable, Sendable {
        enum Period: String, Decodable, Sendable {
            /// Counted from the free trial's start; Face to face's speech in the user's voice counts with voice notes.
            case trial
            /// Counted from the subscription's last renewal, Face to face with it (ADR 0041).
            case month
            /// The last 24 hours, voice notes alone, on a server that needs no subscription.
            case day
        }

        /// What was sent, beside what may be. A limit of 0 means there is none of that kind.
        struct Amount: Decodable, Equatable, Sendable {
            let voiceMS: Int
            let voiceMSLimit: Int
            let texts: Int
            let textsLimit: Int

            enum CodingKeys: String, CodingKey {
                case texts
                case voiceMS = "voice_ms"
                case voiceMSLimit = "voice_ms_limit"
                case textsLimit = "texts_limit"
            }
        }

        let period: Period
        let amount: Amount
        /// A subscriber's last 24 hours, which have a limit of their own within the month.
        let day: Amount?

        init(period: Period, amount: Amount, day: Amount? = nil) {
            self.period = period
            self.amount = amount
            self.day = day
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            period = try container.decode(Period.self, forKey: .period)
            amount = try Amount(from: decoder) // beside the period, not inside it
            day = try container.decodeIfPresent(Amount.self, forKey: .day)
        }

        enum CodingKeys: String, CodingKey {
            case period, day
        }
    }

    /// False while the server lets everyone send: then there is no paywall.
    let required: Bool
    let state: State
    /// When the trial, the period or the grace period ends.
    let until: Date?
    let renews: Bool
    /// Nil when the user may not send at all, when there are no limits, and from a server that does not say.
    let usage: Usage?
    /// Nil in the free week, when the user may not send, and from a server that does not say.
    let plan: Plan?
    /// Someone else pays for the plan: when it renews is then left out.
    let guest: Bool

    init(required: Bool, state: State, until: Date? = nil, renews: Bool = false, usage: Usage? = nil, plan: Plan? = nil, guest: Bool = false) {
        self.required = required
        self.state = state
        self.until = until
        self.renews = renews
        self.usage = usage
        self.plan = plan
        self.guest = guest
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        required = try container.decodeIfPresent(Bool.self, forKey: .required) ?? false
        state = try container.decodeIfPresent(State.self, forKey: .state) ?? .none
        until = try container.decodeIfPresent(Date.self, forKey: .until)
        renews = try container.decodeIfPresent(Bool.self, forKey: .renews) ?? false
        // A period from a newer server leaves the usage out rather than failing the whole answer.
        usage = try? container.decodeIfPresent(Usage.self, forKey: .usage)
        plan = try? container.decodeIfPresent(Plan.self, forKey: .plan)
        guest = try container.decodeIfPresent(Bool.self, forKey: .guest) ?? false
    }

    enum CodingKeys: String, CodingKey {
        case required, state, until, renews, usage, plan, guest
    }

    /// There is a subscription that works now: paid for, in the grace period, or in a free trial of Apple's, which has
    /// a plan where the free week has none.
    var subscribed: Bool { state == .active || state == .grace || (state == .trial && plan != nil) }

    /// With nothing bought yet, and not needing to: what is used counts against the free week.
    var inFreeWeek: Bool { required && state == .trial && plan == nil }

    /// The free week's minutes in the user's voice are used up. Messages may be left.
    var freeVoiceUsedUp: Bool {
        guard inFreeWeek, let amount = usage?.amount, amount.voiceMSLimit > 0 else { return false }
        return amount.voiceMS >= amount.voiceMSLimit
    }

    /// The free week's messages are used up. Minutes may be left.
    var freeTextsUsedUp: Bool {
        guard inFreeWeek, let amount = usage?.amount, amount.textsLimit > 0 else { return false }
        return amount.texts >= amount.textsLimit
    }

    /// When the month's amount starts again from nothing: at the renewal. Nil when there is none to come.
    var startsAgain: Date? { state == .active && renews ? until : nil }

    /// Whether the user may send: always, while the server does not require a subscription.
    var canSend: Bool { !required || subscribed || state == .trial }

    /// Nothing more can be sent without a plan: neither the free week nor a subscription is left to send on.
    var locked: Bool { !canSend || (freeVoiceUsedUp && freeTextsUsedUp) }

    /// The free week was had, and some or all of it is used up: why the paywall is showing.
    var freeWeekUsedUp: Bool { required && ((state == .none) || freeVoiceUsedUp || freeTextsUsedUp) }
}

/// The backend's view of the subscription: where the user stands, and the purchases this phone passes on.
final class BillingClient: Sendable {
    private let rest: Rest

    init(rest: Rest) {
        self.rest = rest
    }

    func standing() async throws -> Standing {
        try await rest.get("/v1/me/subscription")
    }

    /// Hands the server a transaction StoreKit gave this phone, as Apple signed it, and its renewal information when
    /// there is some. The server checks Apple's signature itself. Throws with code "subscription_in_use" when the
    /// subscription belongs to another Shinar account, "not_your_purchase" when it was bought for one.
    func sendPurchase(signedTransaction: String, signedRenewalInfo: String?) async throws -> Standing {
        var body = ["signed_transaction": signedTransaction]
        if let signedRenewalInfo { body["signed_renewal_info"] = signedRenewalInfo }
        return try await rest.send("POST", "/v1/me/subscription/apple", json: body)
    }

    // The Duo plan's second place. Each answers with where the user then stands.

    func duo() async throws -> Duo {
        try await rest.get("/v1/me/duo")
    }

    /// Throws with code "duo_required", "user_not_found", "cannot_invite_self", "seat_taken" or "seat_changed".
    func inviteToDuo(handle: String) async throws -> Duo {
        try await rest.send("POST", "/v1/me/duo/seat", json: ["handle": handle])
    }

    /// Throws with code "invitation_not_found", "own_duo", "in_another_duo" or "seat_changed".
    func acceptDuo(invitationID: String) async throws -> Duo {
        try rest.decode(try await rest.send(await rest.request("/v1/me/duo/invitations/\(invitationID)/accept", method: "POST")))
    }

    func declineDuo(invitationID: String) async throws -> Duo {
        try rest.decode(try await rest.send(await rest.request("/v1/me/duo/invitations/\(invitationID)", method: "DELETE")))
    }

    func leaveDuo() async throws -> Duo {
        try rest.decode(try await rest.send(await rest.request("/v1/me/duo/seat", method: "DELETE")))
    }
}

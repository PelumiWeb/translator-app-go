import Foundation
import StoreKit
import Testing
@testable import PTranslate

/// The subscription: the server's view of it over the wire, how the app reads it, and the plan as StoreKit sells it
/// (ADR 0034).
struct BillingTests {
    private let server = StubServer()
    private let client: BillingClient

    init() {
        client = BillingClient(rest: Rest(baseURL: server.baseURL, session: server.session, token: { "tok" }, sessionEnded: {}))
    }

    @Test func whereTheUserStandsIsReadWithWhatTheyHaveUsed() async throws {
        server.enqueue(.json(status: 200, body: """
            {"required":true,"state":"trial","until":"2026-11-30T09:00:00Z","renews":false,
             "usage":{"period":"trial","voice_ms":200000,"voice_ms_limit":600000,"texts":12,"texts_limit":50}}
            """))

        let standing = try await client.standing()

        #expect(standing.required && standing.state == .trial && !standing.renews)
        #expect(standing.until == Date(timeIntervalSince1970: 1_796_029_200))
        #expect(standing.usage == Standing.Usage(period: .trial, amount: .init(voiceMS: 200_000, voiceMSLimit: 600_000, texts: 12, textsLimit: 50)))
        #expect(standing.inFreeWeek && !standing.subscribed && standing.canSend && !standing.locked)
        #expect(server.requests.first?.path == "/v1/me/subscription")
    }

    @Test func usageOfAKindFromANewerServerIsLeftOutRatherThanFailingTheAnswer() async throws {
        server.enqueue(.json(status: 200, body: """
            {"required":true,"state":"active","usage":{"period":"year","voice_ms":1,"voice_ms_limit":2,"texts":0,"texts_limit":0}}
            """))
        let standing = try await client.standing()
        #expect(standing.state == .active && standing.usage == nil)
    }

    @Test func aSubscribersMonthAndDayAreRead() async throws {
        server.enqueue(.json(status: 200, body: """
            {"required":true,"state":"active","until":"2026-11-30T09:00:00Z","renews":true,
             "usage":{"period":"month","voice_ms":1200000,"voice_ms_limit":3600000,"texts":80,"texts_limit":500,
                      "day":{"voice_ms":60000,"voice_ms_limit":300000,"texts":4,"texts_limit":50}}}
            """))

        let standing = try await client.standing()

        #expect(standing.usage == Standing.Usage(
            period: .month,
            amount: .init(voiceMS: 1_200_000, voiceMSLimit: 3_600_000, texts: 80, textsLimit: 500),
            day: .init(voiceMS: 60_000, voiceMSLimit: 300_000, texts: 4, textsLimit: 50)
        ))
        #expect(standing.startsAgain == Date(timeIntervalSince1970: 1_796_029_200))
    }

    @Test func theMonthStartsAgainOnlyAtARenewal() {
        let until = Date(timeIntervalSince1970: 1_796_029_200)
        #expect(Standing(required: true, state: .active, until: until, renews: false).startsAgain == nil)
        #expect(Standing(required: true, state: .grace, until: until, renews: true).startsAgain == nil)
    }

    @Test func whatIsUsedInWords() {
        let locale = Locale(identifier: "en_US")
        let trial = usageLines(.init(voiceMS: 200_500, voiceMSLimit: 600_000, texts: 12, textsLimit: 50), faceToFace: true, locale: locale)
        #expect(trial == [
            UsageLine(title: "Voice notes and Face to face", value: "3 min, 20 sec of 10 min", spoken: "3 minutes, 20 seconds of 10 minutes", fraction: 200_500.0 / 600_000),
            UsageLine(title: "Messages", value: "12 of 50", spoken: "12 of 50", fraction: 12.0 / 50),
        ])
        // Over the day, voice notes alone; nothing used yet; and a limit that is not there is not shown.
        let day = usageLines(.init(voiceMS: 0, voiceMSLimit: 600_000, texts: 3, textsLimit: 0), faceToFace: false, locale: locale)
        #expect(day == [UsageLine(title: "Voice notes", value: "0 min of 10 min", spoken: "0 minutes of 10 minutes", fraction: 0)])
        // The last piece of speech can go a little past: the words stop at the limit.
        let past = usageLines(.init(voiceMS: 610_000, voiceMSLimit: 600_000, texts: 0, textsLimit: 0), faceToFace: true, locale: locale)
        #expect(past.first?.value == "10 min of 10 min")
    }

    @Test(arguments: [(0.0, 0), (0.01, 1), (0.34, 3), (0.96, 9), (1.0, 10), (1.2, 10)])
    @MainActor func bricksLitForWhatIsUsed(fraction: Double, lit: Int) {
        #expect(UsageBricks.lit(fraction) == lit)
    }

    @Test func aStateFromANewerServerReadsAsNotSubscribed() async throws {
        server.enqueue(.json(status: 200, body: #"{"required":true,"state":"paused"}"#))
        let standing = try await client.standing()
        #expect(standing.state == .none && !standing.canSend)
    }

    @Test func aPurchaseIsHandedOverAsAppleSignedIt() async throws {
        server.enqueue(.json(status: 200, body: #"{"required":false,"state":"trial","renews":true}"#))
        server.enqueue(.json(status: 200, body: #"{"required":false,"state":"active","renews":true}"#))

        _ = try await client.sendPurchase(signedTransaction: "tx.jws", signedRenewalInfo: "renewal.jws")
        _ = try await client.sendPurchase(signedTransaction: "tx2.jws", signedRenewalInfo: nil)

        let first = try #require(server.requests.first)
        #expect(first.method == "POST" && first.path == "/v1/me/subscription/apple")
        #expect(try JSONSerialization.jsonObject(with: first.body) as? [String: String]
            == ["signed_transaction": "tx.jws", "signed_renewal_info": "renewal.jws"])
        #expect(try JSONSerialization.jsonObject(with: try #require(server.requests.last).body) as? [String: String]
            == ["signed_transaction": "tx2.jws"])
    }

    @Test func aSubscriptionOfAnotherAccountIsRefusedWithItsCode() async throws {
        server.enqueue(.json(status: 409, body: #"{"error":{"code":"subscription_in_use","message":"no"}}"#))
        await #expect {
            _ = try await client.sendPurchase(signedTransaction: "tx.jws", signedRenewalInfo: nil)
        } throws: { error in
            (error as? BackendError)?.code == "subscription_in_use"
        }
    }

    @Test(arguments: [
        (Standing(required: true, state: .none), false),
        (Standing(required: true, state: .expired), false),
        (Standing(required: true, state: .trial), true),
        (Standing(required: true, state: .active), true),
        (Standing(required: true, state: .grace), true),
        (Standing(required: false, state: .none), true), // the server lets everyone send
    ])
    func whoMaySend(standing: Standing, canSend: Bool) {
        #expect(standing.canSend == canSend)
    }

    @Test func theFreeWeekRunsOutOneKindAtATime() {
        func freeWeek(voiceMS: Int, texts: Int) -> Standing {
            Standing(required: true, state: .trial, usage: .init(
                period: .trial, amount: .init(voiceMS: voiceMS, voiceMSLimit: 600_000, texts: texts, textsLimit: 50)
            ))
        }
        let fresh = freeWeek(voiceMS: 599_000, texts: 49)
        #expect(!fresh.locked && !fresh.freeVoiceUsedUp && !fresh.freeTextsUsedUp && !fresh.freeWeekUsedUp)
        // The minutes are gone, and messages can still be sent.
        let voice = freeWeek(voiceMS: 600_000, texts: 10)
        #expect(voice.freeVoiceUsedUp && !voice.locked && voice.freeWeekUsedUp)
        let texts = freeWeek(voiceMS: 0, texts: 50)
        #expect(texts.freeTextsUsedUp && !texts.locked && texts.freeWeekUsedUp)
        #expect(freeWeek(voiceMS: 601_000, texts: 50).locked)
        // The week is over; and someone whose subscription ended is not told of a free week.
        #expect(Standing(required: true, state: .none).locked && Standing(required: true, state: .none).freeWeekUsedUp)
        #expect(Standing(required: true, state: .expired).locked && !Standing(required: true, state: .expired).freeWeekUsedUp)
    }

    @Test func aFreeTrialOfApplesIsASubscriptionAndTheFreeWeekIsNot() {
        let apples = Standing(required: true, state: .trial, renews: true, plan: .solo)
        #expect(apples.subscribed && !apples.inFreeWeek)
        let ours = Standing(required: true, state: .trial)
        #expect(!ours.subscribed && ours.inFreeWeek)
        // While the server lets everyone send, nothing is locked.
        #expect(!Standing(required: false, state: .none).locked && !Standing(required: false, state: .none).freeWeekUsedUp)
    }

    @Test func thePlanInOneLine() throws {
        let locale = Locale(identifier: "en_GB")
        let until = Date(timeIntervalSince1970: 1_796_029_200) // 30 November 2026
        #expect(planLine(Standing(required: true, state: .none), locale: locale) == "Not subscribed")
        #expect(planLine(Standing(required: true, state: .trial, until: until), locale: locale) == "Free week · until 30 Nov")
        #expect(planLine(Standing(required: true, state: .active, until: until, renews: true), locale: locale) == "Subscribed · renews 30 Nov")
        #expect(planLine(Standing(required: true, state: .active, until: until, renews: false), locale: locale) == "Subscribed · ends 30 Nov")
        #expect(planLine(Standing(required: true, state: .grace), locale: locale) == "Payment failed · Apple is retrying")
        #expect(planLine(Standing(required: true, state: .expired), locale: locale) == "Ended")
        #expect(planLine(Standing(required: true, state: .active, plan: .duo, guest: true), locale: locale) == "Shared with you")
    }

    @Test func aRefusalForWantOfASubscriptionSaysSo() {
        #expect(RoomViewModel.refusal("subscription_required") == "Subscribe to send. Your note is kept here to send then.")
        #expect(RoomViewModel.refusal("monthly_limit_reached") == "You've sent as much as this month includes. You can send more when your subscription renews.")
        #expect(RoomViewModel.refusal("trial_limit_reached") == "You've sent as much as your free week includes. Subscribe to keep sending.")
    }

    @Test(arguments: [
        (nil, .started),
        (.unchecked, .problem(.unchecked)),
        (.inUse, .problem(.inUse)),
    ] as [(Subscriptions.Problem?, Subscriptions.Outcome)])
    func whatAPurchaseCameTo(problem: Subscriptions.Problem?, outcome: Subscriptions.Outcome) {
        #expect(Subscriptions.Outcome.afterPurchase(problem: problem) == outcome)
    }

    @Test func theAlertAfterThePaywallSaysWhatCameOfIt() {
        #expect(Subscriptions.Outcome.started.title == "You're subscribed")
        #expect(Subscriptions.Outcome.pending.title == "Waiting for approval")
        #expect(Subscriptions.Outcome.failed.title == "That didn't go through")
        #expect(Subscriptions.Outcome.failed.message.contains("nothing was charged"))
        #expect(Subscriptions.Outcome.problem(.unchecked).message == Subscriptions.Problem.unchecked.words)
    }

    /// The StoreKit configuration file sells what App Store Connect sells: two monthly plans in one group, Duo above Solo,
    /// neither with a free trial of Apple's, since the free week is the server's (ADR 0044). Read
    /// as a file, not sold through an SKTestSession: on the iOS 26.4 simulator the session fails to save its
    /// configuration, and StoreKit then answers from App Store Connect instead.
    @Test @MainActor func thePlansAreAMonthPaidFromTheStart() throws {
        let file = try #require(Bundle(for: TestBundleMarker.self).url(forResource: "Shinar", withExtension: "storekit"))
        let configuration = try JSONDecoder().decode(StoreKitConfiguration.self, from: Data(contentsOf: file))

        // One group, so that a person has one of them at a time; level 1 is the higher.
        #expect(configuration.subscriptionGroups.count == 1)
        let plans = configuration.subscriptionGroups.flatMap(\.subscriptions)
        #expect(plans.map(\.productID) == [Subscriptions.soloID, Subscriptions.duoID])
        #expect(plans.map(\.displayPrice) == ["4.99", "8.99"])
        #expect(plans.map(\.groupNumber) == [2, 1])
        // The second place is the server's to give: Family Sharing would give Apple's family the plan as well.
        #expect(plans.allSatisfy { !$0.familyShareable })
        for plan in plans {
            #expect(plan.recurringSubscriptionPeriod == "P1M")
            #expect(plan.introductoryOffer == nil)
        }
    }
}

/// The parts of Xcode's StoreKit configuration file that say what is sold.
private struct StoreKitConfiguration: Decodable {
    let subscriptionGroups: [Group]

    struct Group: Decodable {
        let subscriptions: [Plan]
    }

    struct Plan: Decodable {
        let productID: String
        let displayPrice: String
        let groupNumber: Int
        let familyShareable: Bool
        let recurringSubscriptionPeriod: String
        let introductoryOffer: Offer?
    }

    struct Offer: Decodable {
        let paymentMode: String
    }
}

/// Finds the test bundle, where the StoreKit configuration file is.
private final class TestBundleMarker {}

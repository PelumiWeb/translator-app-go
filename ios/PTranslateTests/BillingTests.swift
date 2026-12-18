import Foundation
import StoreKit
import StoreKitTest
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
            {"required":true,"state":"trial","until":"2026-11-30T09:00:00Z","renews":true,
             "usage":{"period":"trial","voice_ms":200000,"voice_ms_limit":600000,"texts":12,"texts_limit":50}}
            """))

        let standing = try await client.standing()

        #expect(standing.required && standing.state == .trial && standing.renews)
        #expect(standing.until == Date(timeIntervalSince1970: 1_796_029_200))
        #expect(standing.usage == Standing.Usage(period: .trial, voiceMS: 200_000, voiceMSLimit: 600_000, texts: 12, textsLimit: 50))
        #expect(standing.subscribed && standing.canSend)
        #expect(server.requests.first?.path == "/v1/me/subscription")
    }

    @Test func usageOfAKindFromANewerServerIsLeftOutRatherThanFailingTheAnswer() async throws {
        server.enqueue(.json(status: 200, body: """
            {"required":true,"state":"active","usage":{"period":"month","voice_ms":1,"voice_ms_limit":2,"texts":0,"texts_limit":0}}
            """))
        let standing = try await client.standing()
        #expect(standing.state == .active && standing.usage == nil)
    }

    @Test func whatIsUsedInWords() {
        let locale = Locale(identifier: "en_US")
        let trial = usageLines(Standing.Usage(period: .trial, voiceMS: 200_500, voiceMSLimit: 600_000, texts: 12, textsLimit: 50), locale: locale)
        #expect(trial == [
            UsageLine(title: "Voice notes and Face to face", value: "3 min, 20 sec of 10 min", spoken: "3 minutes, 20 seconds of 10 minutes", fraction: 200_500.0 / 600_000),
            UsageLine(title: "Messages", value: "12 of 50", spoken: "12 of 50", fraction: 12.0 / 50),
        ])
        // Over the day, voice notes alone; nothing used yet; and a limit that is not there is not shown.
        let day = usageLines(Standing.Usage(period: .day, voiceMS: 0, voiceMSLimit: 600_000, texts: 3, textsLimit: 0), locale: locale)
        #expect(day == [UsageLine(title: "Voice notes", value: "0 min of 10 min", spoken: "0 minutes of 10 minutes", fraction: 0)])
        // The last piece of speech can go a little past: the words stop at the limit.
        let past = usageLines(Standing.Usage(period: .trial, voiceMS: 610_000, voiceMSLimit: 600_000, texts: 0, textsLimit: 0), locale: locale)
        #expect(past.first?.value == "10 min of 10 min")
    }

    @Test(arguments: [(0.0, 0), (0.01, 1), (0.34, 3), (0.96, 9), (1.0, 10), (1.2, 10)])
    func bricksLitForWhatIsUsed(fraction: Double, lit: Int) {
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

    @Test func thePlanInOneLine() throws {
        let locale = Locale(identifier: "en_GB")
        let until = Date(timeIntervalSince1970: 1_796_029_200) // 30 November 2026
        #expect(planLine(Standing(required: true, state: .none), locale: locale) == "Not subscribed")
        #expect(planLine(Standing(required: true, state: .trial, until: until, renews: true), locale: locale) == "Free week · until 30 Nov")
        #expect(planLine(Standing(required: true, state: .active, until: until, renews: true), locale: locale) == "Subscribed · renews 30 Nov")
        #expect(planLine(Standing(required: true, state: .active, until: until, renews: false), locale: locale) == "Subscribed · ends 30 Nov")
        #expect(planLine(Standing(required: true, state: .grace), locale: locale) == "Payment failed · Apple is retrying")
        #expect(planLine(Standing(required: true, state: .expired), locale: locale) == "Ended")
    }

    @Test func aRefusalForWantOfASubscriptionSaysSo() {
        #expect(RoomViewModel.refusal("subscription_required") == "Start your free week, or subscribe, to send. Your note is kept here to send then.")
        #expect(RoomViewModel.refusal("trial_limit_reached") == "You've sent as much as the free week allows. Your subscription starts when the week ends.")
    }

    @Test(arguments: [
        (nil, Standing(required: true, state: .trial), Subscriptions.Outcome.started(trial: true)),
        (nil, Standing(required: true, state: .active), .started(trial: false)),
        (Subscriptions.Problem.unchecked, Standing(required: true, state: .none), .problem(.unchecked)),
        (Subscriptions.Problem.inUse, nil, .problem(.inUse)),
    ] as [(Subscriptions.Problem?, Standing?, Subscriptions.Outcome)])
    func whatAPurchaseCameTo(problem: Subscriptions.Problem?, standing: Standing?, outcome: Subscriptions.Outcome) {
        #expect(Subscriptions.Outcome.afterPurchase(problem: problem, standing: standing) == outcome)
    }

    @Test func theAlertAfterThePaywallSaysWhatCameOfIt() {
        #expect(Subscriptions.Outcome.started(trial: true).title == "Your free week has started")
        #expect(Subscriptions.Outcome.started(trial: false).title == "You're subscribed")
        #expect(Subscriptions.Outcome.pending.title == "Waiting for approval")
        #expect(Subscriptions.Outcome.failed.title == "That didn't go through")
        #expect(Subscriptions.Outcome.failed.message.contains("nothing was charged"))
        #expect(Subscriptions.Outcome.problem(.unchecked).message == Subscriptions.Problem.unchecked.words)
    }

    /// The StoreKit configuration file sells what App Store Connect sells: one monthly plan, its first week free.
    @Test @MainActor func thePlanIsAMonthWithAFreeWeek() async throws {
        let file = try #require(Bundle(for: TestBundleMarker.self).url(forResource: "Shinar", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: file)
        session.disableDialogs = true
        defer { session.resetToDefaultState() }

        let products = try await Product.products(for: [Subscriptions.productID])

        let plan = try #require(products.first)
        let subscription = try #require(plan.subscription)
        #expect(plan.displayPrice.contains("4.99"))
        #expect(subscription.subscriptionPeriod == .monthly)
        let offer = try #require(subscription.introductoryOffer)
        #expect(offer.paymentMode == .freeTrial)
        // StoreKit may write the week as 7 days.
        let week = (offer.period.unit == .week && offer.period.value == 1) || (offer.period.unit == .day && offer.period.value == 7)
        #expect(week, "the free trial is \(offer.period)")
    }
}

/// Finds the test bundle, where the StoreKit configuration file is.
private final class TestBundleMarker {}

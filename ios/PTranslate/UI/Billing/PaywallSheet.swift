import StoreKit
import SwiftUI

/// The paywall: Apple's own subscription view for the two plans, which shows each one's price, the free week and how it
/// renews in the person's currency, with Restore and the terms, as App Review asks (Guideline 3.1.2). Shinar's words
/// go above it. Not designed yet: built from Glaze's type and colours.
struct PaywallSheet: View {
    let subscriptions: Subscriptions

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SubscriptionStoreView(productIDs: [Subscriptions.soloID, Subscriptions.duoID]) {
            PaywallHeader(problem: subscriptions.problem)
        }
        .subscriptionStoreControlStyle(.buttons)
        .storeButton(.visible, for: .restorePurchases)
        .storeButton(.visible, for: .policies)
        // The close button: "Not now". Reading and hearing what one is sent needs no subscription.
        .storeButton(.visible, for: .cancellation)
        .subscriptionStorePolicyDestination(url: Brand.website.appending(path: "terms"), for: .termsOfService)
        .subscriptionStorePolicyDestination(url: Brand.website.appending(path: "privacy"), for: .privacyPolicy)
        .inAppPurchaseOptions { [subscriptions] _ in subscriptions.purchaseOptions }
        .onInAppPurchaseCompletion { _, result in
            switch result {
            case .success(let purchase): await subscriptions.purchased(purchase)
            case .failure: subscriptions.purchaseFailed()
            }
            // Closed once something came of it, good or bad; the screen underneath says which. Backing out of
            // Apple's sheet leaves no outcome, and the paywall open.
            if subscriptions.outcome != nil { dismiss() }
        }
        .onChange(of: subscriptions.standing?.subscribed) { _, subscribed in
            // Restored, or bought on another device meanwhile.
            if subscribed == true { dismiss() }
        }
        .containerBackground(Palette.ground, for: .subscriptionStore)
        .tint(Palette.glaze)
    }
}

private struct PaywallHeader: View {
    let problem: Subscriptions.Problem?

    var body: some View {
        VStack(spacing: 14) {
            Text(Brand.name).textRole(.name).foregroundStyle(Palette.ink)
            Text("Be heard in your own voice").textRole(.bodyStrong).foregroundStyle(Palette.link)
            VStack(spacing: 8) {
                Text("Send voice notes and messages to anyone. They hear them in their language, in your voice.")
                // The cap is the server's (TRIAL_VOICE_MINUTES and TRIAL_TEXT_MESSAGES); change the two together.
                Text("Your free week includes 10 minutes in your voice, for voice notes and Face to face, and 50 messages.")
                // What a month includes is the server's too (SOLO_, DUO_ and PLAN_DAILY_ settings, ADRs 0041 and 0043).
                Text("After it, Solo includes 60 minutes and 500 messages a month, for one person.")
                Text("Duo is for two people. They share the free week, then 120 minutes and 1,000 messages a month.")
                Text("On both plans, each person can send up to 5 minutes and 50 messages a day.")
                Text("Reading and hearing what you're sent is always free.")
            }
            .textRole(.body).foregroundStyle(Palette.ink2)
            .multilineTextAlignment(.center)
            if let problem {
                Notice(text: problem.words)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 32)
    }
}

extension Subscriptions.Problem {
    var words: String {
        switch self {
        case .inUse: String(localized: "This Apple account's subscription belongs to another \(Brand.name) account. Sign in to that one, or use another Apple account.")
        case .notYours: String(localized: "That purchase was made for another \(Brand.name) account.")
        case .unchecked: String(localized: "Your purchase couldn't be checked with Apple just now. It will be tried again.")
        case .offline: String(localized: "No connection. Your purchase is safe, and will reach \(Brand.name) when you're back online.")
        }
    }
}

extension View {
    /// The paywall as a sheet, and once it closes after a purchase, an alert saying what came of it.
    func paywall(isPresented: Binding<Bool>, subscriptions: Subscriptions) -> some View {
        modifier(PaywallPresentation(isPresented: isPresented, subscriptions: subscriptions))
    }
}

private struct PaywallPresentation: ViewModifier {
    @Binding var isPresented: Bool
    let subscriptions: Subscriptions
    @State private var outcome: Subscriptions.Outcome?

    func body(content: Content) -> some View {
        content
            // The alert waits for the sheet to be gone: SwiftUI shows one presentation at a time.
            .sheet(isPresented: $isPresented, onDismiss: { outcome = subscriptions.takeOutcome() }) {
                PaywallSheet(subscriptions: subscriptions)
            }
            .alert(outcome?.title ?? "", isPresented: Binding { outcome != nil } set: { if !$0 { outcome = nil } }, presenting: outcome) { _ in
                Button("OK", role: .cancel) {}
            } message: { outcome in
                Text(outcome.message)
            }
    }
}

extension Subscriptions.Outcome {
    var title: String {
        switch self {
        case .started(let trial): trial ? String(localized: "Your free week has started") : String(localized: "You're subscribed")
        case .pending: String(localized: "Waiting for approval")
        case .problem, .failed: String(localized: "That didn't go through")
        }
    }

    var message: String {
        switch self {
        case .started(let trial):
            trial
                ? String(localized: "Send voice notes and messages in your voice. Unless you cancel, it becomes the monthly subscription when the week ends.")
                : String(localized: "Thank you. Send voice notes and messages in your voice, to anyone.")
        case .pending: String(localized: "Your purchase is waiting for someone to approve it. It starts as soon as they do.")
        case .problem(let problem): problem.words
        case .failed: String(localized: "The purchase couldn't be completed, and nothing was charged. Please try again.")
        }
    }
}

/// The interpreter, for someone with no subscription: what it does, and the way in.
struct LockedInterpreter: View {
    let onSeePlan: () -> Void

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "bubble.left.and.bubble.right.fill")
                .font(.system(size: 30)).foregroundStyle(Palette.gold)
                .frame(width: 72, height: 72)
                .background(Palette.glaze, in: RoundedRectangle(cornerRadius: 20))
                .accessibilityHidden(true)
            Text("Face to face").textRole(.name).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            Text("Two people, one phone, each speaking their own language. It comes with your free week, and with the subscription after it.")
                .textRole(.body).foregroundStyle(Palette.ink2).multilineTextAlignment(.center)
            Button("Start your free week", action: onSeePlan).buttonStyle(PrimaryButtonStyle())
            Spacer()
        }
        .padding(.horizontal, 32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.ground)
    }
}

extension Standing.Plan {
    var words: String {
        switch self {
        case .solo: String(localized: "Solo · for one")
        case .duo: String(localized: "Duo · for two")
        }
    }
}

/// The plan, as Profile shows it in one line.
func planLine(_ standing: Standing, now: Date = .now, locale: Locale = .current) -> String {
    let day = { (date: Date) in date.formatted(Date.FormatStyle(locale: locale).day().month(.abbreviated)) }
    if standing.guest { return String(localized: "Shared with you") }
    switch standing.state {
    case .none: return String(localized: "Not subscribed")
    case .trial: return standing.until.map { String(localized: "Free week · until \(day($0))") } ?? String(localized: "Free week")
    case .active:
        guard let until = standing.until else { return String(localized: "Subscribed") }
        return standing.renews ? String(localized: "Subscribed · renews \(day(until))") : String(localized: "Subscribed · ends \(day(until))")
    case .grace: return String(localized: "Payment failed · Apple is retrying")
    case .expired: return String(localized: "Ended")
    }
}

import StoreKit
import SwiftUI

/// The Duo plan's two people (ADR 0043): inviting someone by their ID, who shares the plan, and ending it. Not designed
/// yet: built from Glaze's cards, fields and buttons.
struct DuoScreen: View {
    let plan: DuoPlan
    @State private var typed = ""
    @State private var ending = false
    @State private var managing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let duo = plan.duo {
                    switch duo.role {
                    case .payer?:
                        if let person = duo.with { shared(with: person, duo) } else { inviting }
                    case .member?:
                        if let person = duo.with { shared(with: person, duo) }
                    case nil: EmptyView()
                    }
                }
                if let problem = plan.problem {
                    Notice(text: problem)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 18)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Palette.ground)
        .foregroundStyle(Palette.ink)
        .disabled(plan.busy)
        .navigationTitle("Your Duo plan")
        .navigationBarTitleDisplayMode(.inline)
        .task { await plan.refresh() }
        .manageSubscriptionsSheet(isPresented: $managing)
        .onChange(of: managing) { _, open in
            if !open { Task { await plan.refresh() } }
        }
    }

    @ViewBuilder
    private var inviting: some View {
        Text("Share your plan with one person. You both send on it, and share what each month includes. They don't see what you pay.")
            .textRole(.body).foregroundStyle(Palette.ink2)
        VStack(alignment: .leading, spacing: 12) {
            Text("Their ID").textRole(.section).accessibilityAddTraits(.isHeader)
            GlazeTextField(label: "Their ID", text: $typed, placeholder: "their.id", prefix: "@") {
                if plan.busy { ProgressView().tint(Palette.ink2) }
            }
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .keyboardType(.asciiCapable)
            Button("Invite") {
                Task { if await plan.invite(typed) { typed = "" } }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(typed.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    @ViewBuilder
    private func shared(with person: Duo.Person, _ duo: Duo) -> some View {
        let member = duo.role == .member
        HStack(spacing: 14) {
            AvatarTile(name: person.shownName, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Group {
                    if member {
                        Text("\(person.shownName) shares this plan with you")
                    } else if duo.joined {
                        Text("You share this plan with \(person.shownName)")
                    } else {
                        Text("Waiting for \(person.shownName) to accept")
                    }
                }
                .textRole(.bodyStrong)
                Text(verbatim: "@\(person.handle)").textRole(.caption).foregroundStyle(Palette.ink2)
            }
        }
        .accessibilityElement(children: .combine)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
        if member, duo.paysToo {
            Notice(text: String(localized: "Your own subscription still renews, so you're paying twice. Cancel it under Manage subscription: this plan covers you."))
            Button("Manage subscription") { managing = true }.buttonStyle(SecondaryButtonStyle())
        }
        if !member, !duo.joined {
            Text("They'll find your invitation in their You tab.").textRole(.body).foregroundStyle(Palette.ink2)
            Button("Withdraw the invitation") { Task { await plan.leave() } }.buttonStyle(SecondaryButtonStyle())
        } else {
            Button(member ? "Leave this plan" : "Remove from the plan") { ending = true }
                .buttonStyle(DangerButtonStyle())
                .alert(member ? Text("Leave \(person.shownName)'s plan?") : Text("Remove \(person.shownName) from your plan?"), isPresented: $ending) {
                    Button(member ? "Leave this plan" : "Remove from the plan", role: .destructive) { Task { await plan.leave() } }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text(
                        member
                            ? "You keep your account and messages, and can still read and hear. To send, you'll need a plan of your own."
                            : "They keep their account and messages, and can still read and hear. What they used still counts this month. The second person can change once a month."
                    )
                }
        }
    }
}

/// Someone's invitation to share their Duo plan, on Profile until it is answered.
struct DuoInvitationCard: View {
    let invitation: Duo.Invitation
    /// The user has a subscription of their own that will renew.
    let paysAlready: Bool
    let plan: DuoPlan

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                AvatarTile(name: invitation.from.shownName, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(invitation.from.shownName) invites you to share a Duo plan").textRole(.bodyStrong).foregroundStyle(Palette.ink)
                    Text(verbatim: "@\(invitation.from.handle)").textRole(.caption).foregroundStyle(Palette.ink2)
                }
            }
            .accessibilityElement(children: .combine)
            Text("You'd both send on it, and share what each month includes.").textRole(.body).foregroundStyle(Palette.ink2)
            if paysAlready {
                Notice(text: String(localized: "You already pay for a plan. If you accept, cancel yours under Manage subscription, or you'll pay twice."))
            }
            Button("Accept") { Task { await plan.accept(invitation) } }.buttonStyle(PrimaryButtonStyle())
            Button("Decline") { Task { await plan.decline(invitation) } }.buttonStyle(SecondaryButtonStyle())
        }
        .disabled(plan.busy)
        .padding(16)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20))
    }
}

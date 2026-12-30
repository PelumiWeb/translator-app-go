import SwiftUI

/// Chats: the people the user talks with, under the glaze slab. `addHandle` is an ID from an invitation or a QR code
/// (`handle(fromCode:)`) to look up in the "Add someone" sheet straight away.
struct RoomsScreen: View {
    let viewModel: RoomsViewModel
    @Binding var addHandle: String?
    let onOpenRoom: (Room) -> Void

    @State private var adding = false

    var body: some View {
        @Bindable var viewModel = viewModel
        VStack(spacing: 0) {
            HeaderSlab(spacing: 14, bottom: 22) {
                HStack(spacing: 12) {
                    Text("Chats").textRole(.title).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button { adding = true } label: {
                        Image(systemName: "person.badge.plus")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(Palette.onGold)
                            .frame(width: 44, height: 44)
                            .background(Palette.gold, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add someone")
                }
                if !viewModel.rooms.isEmpty {
                    SlabSearchField(prompt: "Search people", text: $viewModel.query)
                }
            }
            Group {
                if !viewModel.loading && viewModel.rooms.isEmpty {
                    EmptyRooms(me: viewModel.me, onAdd: { adding = true })
                } else {
                    list
                }
            }
            .frame(maxHeight: .infinity)
            // Above what is on the screen, not over it.
            .safeAreaInset(edge: .top, spacing: 0) {
                if !viewModel.connected {
                    Toast(text: "Connection lost. Reconnecting…").padding(.vertical, 8)
                }
            }
        }
        .background(Palette.ground)
        .navigationTitle("Chats")
        .toolbar(.hidden, for: .navigationBar)
        .task { await viewModel.follow() }
        .sheet(isPresented: $adding, onDismiss: viewModel.sheetClosed) {
            if let me = viewModel.me {
                AddSomeoneSheet(viewModel: viewModel, me: me, onClose: { adding = false })
                    .presentationDragIndicator(.visible)
            }
        }
        .onChange(of: addHandle, initial: true) { _, handle in
            guard let handle else { return }
            adding = true
            viewModel.lookupChanged(handle)
            addHandle = nil
        }
        .onChange(of: viewModel.opened) { _, room in
            guard let room else { return }
            adding = false
            onOpenRoom(room)
            viewModel.opened = nil
        }
    }

    private var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 2) {
                if let problem = viewModel.problem {
                    Notice(text: problem).padding(12)
                }
                ForEach(viewModel.shown) { room in
                    Button { onOpenRoom(room) } label: {
                        ChatRow(room: room, myLanguage: viewModel.me?.language)
                    }
                    .buttonStyle(RowButtonStyle())
                }
                if viewModel.query.isEmpty {
                    Button { adding = true } label: { AddRow() }
                        .buttonStyle(RowButtonStyle())
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 10)
        }
        .scrollDismissesKeyboard(.immediately)
        .refreshable { await viewModel.load() }
    }
}

/// A row pressed: the surface a little stronger.
private struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? Palette.surfaceStrong : .clear, in: RoundedRectangle(cornerRadius: 16))
    }
}

/// A conversation in the list: who, when, and a line of the last message in the user's language. Unread ones sit on
/// a surface, with the time in glaze and a gold brick. At the accessibility text sizes the parts stack, as iOS lists do,
/// so names and messages are not cut to a few letters.
private struct ChatRow: View {
    let room: Room
    let myLanguage: String?

    @Environment(\.dynamicTypeSize) private var typeSize

    private var name: String { room.other?.shownName ?? String(localized: "Deleted account") }
    private var unread: Bool { room.unread > 0 }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        AvatarTile(name: name, size: 52)
                        Spacer()
                        if unread { dot }
                    }
                    title.lineLimit(3)
                    time
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        voice
                        preview.lineLimit(3)
                    }
                }
            } else {
                HStack(spacing: 14) {
                    AvatarTile(name: name, size: 52)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            title.lineLimit(1)
                            Spacer(minLength: 8)
                            time
                        }
                        HStack(spacing: 8) {
                            voice
                            preview.lineLimit(1)
                            Spacer(minLength: 0)
                            if unread { dot }
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(unread ? Palette.surface : .clear, in: RoundedRectangle(cornerRadius: 16))
        .contentShape(Rectangle())
    }

    private var title: some View {
        Text(verbatim: name).textRole(.bodyStrong).foregroundStyle(Palette.ink)
    }

    private var time: some View {
        Text(verbatim: roomTime(room.lastMessage?.createdAt ?? room.createdAt))
            .textRole(unread ? .captionStrong : .caption)
            .foregroundStyle(unread ? Palette.link : Palette.ink2)
    }

    /// A voice note's length beside a play glyph.
    @ViewBuilder
    private var voice: some View {
        if let last = room.lastMessage, !last.isText {
            HStack(spacing: 4) {
                Image(systemName: "play.fill").font(.system(size: 10))
                Text(verbatim: clock(last.duration))
            }
            .textRole(unread ? .captionStrong : .caption)
            .foregroundStyle(unread ? Palette.ink : Palette.ink2)
            .monospacedDigit()
        }
    }

    private var preview: some View {
        Text(verbatim: room.lastMessage?.preview(myLanguage: myLanguage) ?? String(localized: "No messages yet"))
            .textRole(.preview)
            .foregroundStyle(Palette.ink2)
    }

    private var dot: some View {
        BrickDot().accessibilityLabel("\(room.unread) new")
    }
}

/// The last row: adding someone, by their ID.
private struct AddRow: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "plus")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: 52, height: 52)
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.gold, lineWidth: 2))
            VStack(alignment: .leading, spacing: 2) {
                Text("Add someone with their ID").textRole(.bodyStrong).foregroundStyle(Palette.link)
                Text("People find you only by your ID").textRole(.caption).foregroundStyle(Palette.ink2)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .contentShape(Rectangle())
    }
}

private struct EmptyRooms: View {
    let me: Profile?
    let onAdd: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                TwoVoices().frame(width: 150).padding(.top, 40)
                Text("No one here yet.").textRole(.section).foregroundStyle(Palette.ink).padding(.top, 28)
                Text("Add someone by their ID or QR code. You'll hear them in \(me?.lang?.localName ?? "your language"), in their own voice.")
                    .textRole(.body).foregroundStyle(Palette.ink2)
                    .multilineTextAlignment(.center)
                    .padding(.top, 10).padding(.bottom, 24)
                Button("Add someone", action: onAdd).buttonStyle(PrimaryButtonStyle())
                // The invitation is written in the other person's language, chosen at the top of Add someone.
                Button("Send an invite", action: onAdd)
                    .buttonStyle(SecondaryButtonStyle())
                    .padding(.top, 12)
            }
            .padding(.horizontal, 24)
        }
    }
}

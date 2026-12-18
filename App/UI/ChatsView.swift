import PhotosUI
import SwiftUI

/// "Use my last screenshot" and "Choose…": both put screenshots in the waiting list for `key`.
struct ShotButtons: View {
    let key: String
    @EnvironmentObject var store: Store
    @State var picked: [PhotosPickerItem] = []
    @State var looking = false

    var body: some View {
        HStack(spacing: 10) {
            Button {
                looking = true
                Task { @MainActor in
                    let shots = await Shots.recent()
                    looking = false
                    if shots.isEmpty, Shots.refused {
                        store.errors[key] = "Talker is not allowed to see your photos, so it cannot find the last screenshot. Allow it in Settings > Apps > Talker > Photos, or use Choose…, which needs no permission."
                    } else if shots.isEmpty {
                        store.errors[key] = "No screenshot from the last 15 minutes. Take one in the dating app, or choose from Photos."
                    } else {
                        store.errors[key] = nil
                        store.attach(key, shots)
                        Haptic.tap()
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    if looking { ProgressView().tint(.white) } else { Image(systemName: "camera.viewfinder") }
                    Text("Last screenshot").lineLimit(1).minimumScaleFactor(0.8)
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.raised))
            }
            .buttonStyle(.plain)

            PhotosPicker(selection: $picked, maxSelectionCount: 4, matching: .images) {
                HStack(spacing: 6) {
                    Image(systemName: "photo.on.rectangle.angled")
                    Text("Choose…").lineLimit(1)
                }
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.raised))
            }
            .buttonStyle(.plain)
        }
        .onChange(of: picked) { items in
            guard !items.isEmpty else { return }
            Task { @MainActor in
                var shots: [Data] = []
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self), let jpeg = Shots.jpeg(data: data) {
                        shots.append(jpeg)
                    }
                }
                store.errors[key] = nil
                store.attach(key, shots)
                picked = []
            }
        }
    }
}

/// The screenshots waiting to be read, with a remove button on each.
struct ShotStrip: View {
    let key: String
    @EnvironmentObject var store: Store

    var body: some View {
        let shots = store.attached[key] ?? []
        if !shots.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(shots.enumerated()), id: \.offset) { i, data in
                        ZStack(alignment: .topTrailing) {
                            if let img = UIImage(data: data) {
                                Image(uiImage: img).resizable().scaledToFill()
                                    .frame(width: 64, height: 110)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
                            }
                            Button { store.detach(key, at: i) } label: {
                                Image(systemName: "xmark.circle.fill").font(.system(size: 20))
                                    .foregroundStyle(.white, Color.black.opacity(0.7))
                            }
                            .buttonStyle(.plain)
                            .offset(x: 6, y: -6)
                        }
                    }
                }
                .padding(.top, 8)
                .padding(.trailing, 8)
            }
        }
    }
}

struct ChatsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router

    var body: some View {
        NavigationStack(path: $router.chatPath) {
            ScrollView {
                VStack(spacing: 16) {
                    if !store.hasKey || store.state.me.filled < 3 { SetupCard() }
                    InboxCard()
                    RestartCard()
                    MatchList()
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Talker")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { router.showNewMatch = true } label: {
                        Image(systemName: "plus.circle.fill").font(.system(size: 22)).foregroundStyle(Theme.grad)
                    }
                }
            }
            .navigationDestination(for: String.self) { id in
                if id == Router.situations { SituationsView() } else { MatchView(id: id) }
            }
        }
        .sheet(isPresented: $router.showNewMatch) { NewMatchSheet() }
    }
}

/// What makes the lines his: a few facts about him, and the key that lets Claude write for her exact words.
struct SetupCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router

    private func row(_ done: Bool, _ title: String, _ note: String) -> some View {
        Button { router.tab = .me } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20)).foregroundColor(done ? Theme.mint : Theme.faint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 16, weight: .semibold)).foregroundColor(.white)
                    Text(note).font(.footnote).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundColor(Theme.faint)
            }
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Make it sound like you").font(.system(size: 18, weight: .bold, design: .rounded))
            row(store.state.me.filled >= 3, "Tell Talker about you",
                "Your interests and stories. Lines are built only from what is true about you.")
            row(store.hasKey, "Add your Claude key",
                "With it, lines are written for her exact words and screenshots are read for you. Without it you get the built-in library.")
        }
        .card()
    }
}

/// Screenshots with no match chosen: Claude reads who it is and writes the lines.
struct InboxCard: View {
    @EnvironmentObject var store: Store

    var body: some View {
        let key = Store.inbox
        let count = (store.attached[key] ?? []).count
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles.rectangle.stack.fill").font(.system(size: 20)).foregroundStyle(Theme.grad)
                Text("From a screenshot").font(.system(size: 18, weight: .bold, design: .rounded))
            }
            Text("Screenshot her profile or your chat, come back here, and get your lines. Talker works out who it is.")
                .font(.subheadline).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
            if let since = store.busy[key] {
                ThinkingCard(since: since, task: .inbox, shots: count)
            } else {
                ShotButtons(key: key)
                ShotStrip(key: key)
                if count > 0 {
                    GradientButton(title: "Read \(count == 1 ? "it" : "them") and write my lines", icon: "wand.and.stars") { store.readInbox() }
                }
            }
            if let error = store.errors[key] { ErrorBanner(text: error) }
        }
        .card()
    }
}

/// The way into "Restart a chat".
struct RestartCard: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router

    var body: some View {
        Button { router.openSituations() } label: {
            HStack(spacing: 12) {
                Image(systemName: "lightbulb.circle.fill").font(.system(size: 30)).foregroundStyle(Theme.grad)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Situations").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundColor(.white)
                    Text("Describe what's going on: a first call tonight, a date, a chat that went quiet. Get a full conversation flow, or the best way back in.")
                        .font(.subheadline).foregroundColor(Theme.dim).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if store.busy[Store.situation] != nil {
                    ProgressView().tint(Theme.ember)
                } else {
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundColor(Theme.faint)
                }
            }
            .card()
        }
        .buttonStyle(.plain)
    }
}

struct MatchList: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var deleting: Match?

    var body: some View {
        let matches = store.sortedMatches
        VStack(spacing: 12) {
            if matches.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "bubble.left.and.bubble.right").font(.system(size: 34)).foregroundColor(Theme.faint)
                    Text("No chats yet").font(.headline)
                    Text("Add someone you matched with, and Talker writes your opener and keeps the conversation going.")
                        .font(.subheadline).foregroundColor(Theme.dim).multilineTextAlignment(.center)
                    GradientButton(title: "Add a match", icon: "plus") { router.showNewMatch = true }
                        .padding(.top, 4)
                }
                .padding(.vertical, 10)
                .card(20)
            } else {
                SectionTitle(text: "Your chats", note: "\(matches.count)")
                ForEach(matches) { m in
                    NavigationLink(value: m.id) { MatchRow(match: m) }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) { deleting = m } label: { Label("Delete", systemImage: "trash") }
                        }
                }
            }
        }
        .confirmationDialog("Delete this chat?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Delete \(deleting?.displayName ?? "")", role: .destructive) {
                if let d = deleting { store.delete(d.id) }
                deleting = nil
            }
        } message: {
            Text("Her profile notes, the chat log and the lines written for it are removed from this iPhone.")
        }
    }
}

struct Avatar: View {
    let name: String
    var size: CGFloat = 46

    var body: some View {
        Text(String(name.trimmed.first.map { String($0) } ?? "?").uppercased())
            .font(.system(size: size * 0.44, weight: .bold, design: .rounded))
            .foregroundColor(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(Theme.grad))
    }
}

struct MatchRow: View {
    let match: Match
    @EnvironmentObject var store: Store

    private var preview: String {
        if let last = match.messages.last { return (last.mine ? "You: " : "") + last.text }
        if !match.profile.trimmed.isEmpty { return "No messages yet. Tap for an opener." }
        return "Add her profile or a screenshot to begin."
    }

    var body: some View {
        HStack(spacing: 12) {
            Avatar(name: match.displayName)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(match.displayName).font(.system(size: 17, weight: .semibold)).foregroundColor(.white).lineLimit(1)
                    Chip(text: match.app)
                    if let read = match.replies?.read {
                        Image(systemName: Theme.temp(read.temp).icon).font(.system(size: 12)).foregroundColor(Theme.temp(read.temp).color)
                    }
                    Spacer(minLength: 0)
                }
                Text(preview).font(.subheadline).foregroundColor(match.sheSpokeLast ? .white.opacity(0.9) : Theme.dim).lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            if store.busy[match.id] != nil {
                ProgressView().tint(Theme.ember)
            } else if match.sheSpokeLast {
                Circle().fill(Theme.ember).frame(width: 9, height: 9)
            }
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundColor(Theme.faint)
        }
        .card(14)
    }
}

struct NewMatchSheet: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var app = "Hinge"
    @State private var profile = ""
    static let key = "new"

    private var hasSomething: Bool { !profile.trimmed.isEmpty || !(store.attached[Self.key] ?? []).isEmpty }

    private func save() {
        let id = store.addMatch(name: name, app: app, profile: profile)
        if let shots = store.attached[Self.key] {
            store.attached[Self.key] = nil
            store.attach(id, shots)
        }
        let go = hasSomething || !(store.attached[id] ?? []).isEmpty
        dismiss()
        router.openMatch(id)
        if go { store.coach(.opener, for: id) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("WHO").font(.system(size: 11, weight: .bold)).foregroundColor(Theme.faint).tracking(0.5)
                        TextField("Her first name", text: $name)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .font(.system(size: 18, weight: .medium))
                        Picker("App", selection: $app) {
                            ForEach(Match.apps, id: \.self) { Text($0).tag($0) }
                        }
                        .pickerStyle(.segmented)
                    }
                    .card()

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("HER PROFILE").font(.system(size: 11, weight: .bold)).foregroundColor(Theme.faint).tracking(0.5)
                            Spacer()
                            PasteButton(payloadType: String.self) { strings in
                                let text = strings.joined(separator: "\n")
                                DispatchQueue.main.async { profile = profile.trimmed.isEmpty ? text : profile + "\n" + text }
                            }
                            .labelStyle(.titleAndIcon)
                            .buttonBorderShape(.capsule)
                            .tint(Theme.raised)
                        }
                        TextField("Her prompts and answers, what her photos show, anything that stood out. A few lines is enough.",
                                  text: $profile, axis: .vertical)
                            .lineLimit(4...12)
                            .font(.system(size: 16))
                        Text("Or attach screenshots of her profile and Talker reads them (needs your Claude key).")
                            .font(.footnote).foregroundColor(Theme.faint)
                        ShotButtons(key: Self.key)
                        ShotStrip(key: Self.key)
                        if let error = store.errors[Self.key] { ErrorBanner(text: error) }
                    }
                    .card()

                    GradientButton(title: hasSomething ? "Save and write my opener" : "Save", icon: hasSomething ? "wand.and.stars" : "checkmark") { save() }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("New match")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        store.attached[Self.key] = nil
                        store.errors[Self.key] = nil
                        dismiss()
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

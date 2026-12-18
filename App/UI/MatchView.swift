import SwiftUI

/// One match: what is known about her, the chat so far, and the lines written for it.
struct MatchView: View {
    let id: String
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var confirmDelete = false

    var body: some View {
        Group {
            if let match = store.match(id) {
                content(match)
            } else {
                Text("This chat was deleted.").foregroundColor(Theme.dim)
                    .frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.bg)
            }
        }
        .background(Theme.bg.ignoresSafeArea())
    }

    private func content(_ match: Match) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 14) {
                    ProfileCard(match: match) { editing = true }.id("top")
                    ChatCard(match: match).id("chat")
                    QuietBanner(match: match)
                    ScreenshotRow(match: match)
                    if let since = store.busy[id] {
                        ThinkingCard(since: since, task: store.busyTask[id] ?? .reply, shots: (store.attached[id] ?? []).count).id("thinking")
                    }
                    if let error = store.errors[id] { ErrorBanner(text: error) }
                    if let replies = match.replies { RepliesSection(match: match, coach: replies).id("replies") }
                    if let screenplay = match.screenplay { ScreenplaySection(match: match, coach: screenplay).id("screenplay") }
                    Color.clear.frame(height: 8).id("bottom")
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: match.replies?.at) { _ in
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("replies", anchor: .top) }
            }
            .onChange(of: match.screenplay?.at) { _ in
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("screenplay", anchor: .top) }
            }
            .onChange(of: store.busy[id]) { since in
                if since != nil { withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("thinking", anchor: .center) } }
            }
            .onChange(of: router.scrollTarget) { target in
                if let t = target { proxy.scrollTo(t, anchor: .top) }
            }
        }
        .safeAreaInset(edge: .bottom) { ActionBar(match: match) }
        .navigationTitle(match.displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Menu {
                    Button { editing = true } label: { Label("Edit what you know", systemImage: "pencil") }
                    Button { router.openSituations(for: id, mode: .flow) } label: { Label("Plan a call or date", systemImage: "phone") }
                    Button { router.openSituations(for: id, mode: .situation) } label: { Label("Restart this chat", systemImage: "arrow.counterclockwise") }
                    if DatingApp.url(for: match.app) != nil {
                        Button { DatingApp.open(match.app) } label: { Label("Open \(match.app)", systemImage: "arrow.up.forward.app") }
                    }
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Delete chat", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle").foregroundColor(.white)
                }
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { hideKeyboard() }
            }
        }
        .sheet(isPresented: $editing) { EditMatchSheet(id: id) }
        .confirmationDialog("Delete this chat?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete \(match.displayName)", role: .destructive) {
                dismiss()
                store.delete(id)
            }
        } message: {
            Text("Her profile notes, the chat log and the lines written for it are removed from this iPhone.")
        }
    }
}

struct ProfileCard: View {
    let match: Match
    let onEdit: () -> Void
    @State var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Avatar(name: match.displayName, size: 44)
                VStack(alignment: .leading, spacing: 3) {
                    Text(match.displayName).font(.system(size: 20, weight: .bold, design: .rounded))
                    HStack(spacing: 6) {
                        Chip(text: match.app)
                        if !match.messages.isEmpty { Chip(text: "\(match.messages.count) messages") }
                    }
                }
                Spacer()
                Button(action: onEdit) {
                    Image(systemName: "pencil").font(.system(size: 15, weight: .bold)).foregroundColor(.white)
                        .frame(width: 34, height: 34).background(Circle().fill(Theme.raised))
                }
                .buttonStyle(.plain)
            }
            if match.profile.trimmed.isEmpty && match.facts.isEmpty {
                Button(action: onEdit) {
                    Text("Add what her profile says, or attach a screenshot below. The more Talker knows, the more the lines are about her.")
                        .font(.subheadline).foregroundColor(Theme.dim).multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
            } else {
                if !match.profile.trimmed.isEmpty {
                    Text(match.profile.trimmed)
                        .font(.subheadline).foregroundColor(.white.opacity(0.85))
                        .lineLimit(open ? nil : 3)
                        .fixedSize(horizontal: false, vertical: true)
                        .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { open.toggle() } }
                }
                if !match.facts.isEmpty {
                    Flow(spacing: 6) {
                        ForEach(Array((open ? match.facts : Array(match.facts.suffix(6))).enumerated()), id: \.offset) { _, fact in
                            Chip(text: fact, color: Theme.gold)
                        }
                    }
                }
            }
        }
        .card()
    }
}

struct Bubble: View {
    let msg: Msg

    var body: some View {
        HStack {
            if msg.mine { Spacer(minLength: 48) }
            Text(msg.text)
                .font(.system(size: 16))
                .foregroundColor(.white)
                .padding(.horizontal, 13)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(msg.mine ? AnyShapeStyle(Theme.grad) : AnyShapeStyle(Theme.raised)))
                .fixedSize(horizontal: false, vertical: true)
            if !msg.mine { Spacer(minLength: 48) }
        }
    }
}

/// The chat log and the box that adds to it.
struct ChatCard: View {
    let match: Match
    @EnvironmentObject var store: Store
    @State var all = false
    @State var draft = ""
    @State var mine = false

    private func add() {
        store.addMessage(match.id, mine: mine, text: draft)
        draft = ""
        Haptic.tap()
    }

    var body: some View {
        let shown = all ? match.messages : Array(match.messages.suffix(6))
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("THE CHAT").font(.system(size: 11, weight: .bold)).foregroundColor(Theme.faint).tracking(0.5)
                Spacer()
                if match.messages.count > 6 {
                    Button(all ? "Show less" : "Show all \(match.messages.count)") { withAnimation(.easeOut(duration: 0.2)) { all.toggle() } }
                        .font(.footnote.weight(.semibold)).foregroundColor(Theme.sky)
                }
            }
            if match.messages.isEmpty {
                Text("Nothing yet. Add what she wrote (or your first message), or attach a screenshot of the chat.")
                    .font(.subheadline).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(shown) { m in
                Bubble(msg: m)
                    .contextMenu {
                        Button { store.copy(m.text) } label: { Label("Copy", systemImage: "doc.on.doc") }
                        Button(role: .destructive) { store.removeMessage(match.id, message: m.id) } label: { Label("Remove", systemImage: "trash") }
                    }
            }
            HStack(spacing: 8) {
                Picker("Who", selection: $mine) {
                    Text("She said").tag(false)
                    Text("I said").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 190)
                Spacer()
                PasteButton(payloadType: String.self) { strings in
                    let text = strings.joined(separator: "\n")
                    DispatchQueue.main.async { draft = text }
                }
                .labelStyle(.titleAndIcon)
                .buttonBorderShape(.capsule)
                .tint(Theme.raised)
            }
            .padding(.top, 4)
            HStack(alignment: .bottom, spacing: 8) {
                TextField(mine ? "What you sent" : "What she wrote", text: $draft, axis: .vertical)
                    .lineLimit(1...5)
                    .font(.system(size: 16))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.raised))
                Button(action: add) {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 32))
                        .foregroundStyle(draft.trimmed.isEmpty ? AnyShapeStyle(Theme.faint) : AnyShapeStyle(Theme.grad))
                }
                .buttonStyle(.plain)
                .disabled(draft.trimmed.isEmpty)
            }
        }
        .card()
    }
}

/// Shown when nothing new has been logged for a few days: a way into "Restart a chat" for this match.
struct QuietBanner: View {
    let match: Match
    @EnvironmentObject var router: Router

    var body: some View {
        if let last = match.messages.last {
            let days = Int(Date().timeIntervalSince(last.at) / 86_400)
            if days >= 3 {
                Button { router.openSituations(for: match.id, mode: .situation) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "arrow.counterclockwise.circle.fill").font(.system(size: 22)).foregroundStyle(Theme.grad)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Quiet for \(days) days").font(.system(size: 15, weight: .semibold)).foregroundColor(.white)
                            Text("Describe what happened and get the best way back in.").font(.footnote).foregroundColor(Theme.dim)
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundColor(Theme.faint)
                    }
                    .card(14)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Attach screenshots to this match; without a key, read their text on the phone instead.
struct ScreenshotRow: View {
    let match: Match
    @EnvironmentObject var store: Store
    @State var reading = false
    @State var found: FoundText?

    struct FoundText: Identifiable {
        let id = newID()
        var text: String
    }

    var body: some View {
        let shots = store.attached[match.id] ?? []
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("SCREENSHOTS").font(.system(size: 11, weight: .bold)).foregroundColor(Theme.faint).tracking(0.5)
                Spacer()
                if !shots.isEmpty { Text("\(shots.count) ready to be read").font(.footnote).foregroundColor(Theme.mint) }
            }
            ShotButtons(key: match.id)
            ShotStrip(key: match.id)
            if !shots.isEmpty {
                if store.hasKey {
                    Text("They go to Claude with your next tap below, and the messages in them join the chat.")
                        .font(.footnote).foregroundColor(Theme.faint).fixedSize(horizontal: false, vertical: true)
                } else {
                    QuietButton(title: reading ? "Reading…" : "Read the text on this iPhone", icon: "text.viewfinder") {
                        guard !reading else { return }
                        reading = true
                        Task { @MainActor in
                            var parts: [String] = []
                            for shot in shots { parts.append(await Shots.text(in: shot)) }
                            reading = false
                            found = FoundText(text: parts.joined(separator: "\n\n").trimmed)
                        }
                    }
                }
            }
        }
        .card()
        .sheet(item: $found) { f in
            FoundTextSheet(matchID: match.id, text: f.text)
        }
    }
}

/// Text read from a screenshot on the phone: tidy it, then keep it as her message or as profile notes.
struct FoundTextSheet: View {
    let matchID: String
    @State var text: String
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("This is the text found in the screenshot. Cut it down to what she wrote, then choose where it goes.")
                    .font(.subheadline).foregroundColor(Theme.dim)
                TextEditor(text: $text)
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
                HStack(spacing: 10) {
                    QuietButton(title: "Her profile", icon: "person.text.rectangle") {
                        store.update(matchID) { m in m.profile = m.profile.trimmed.isEmpty ? text.trimmed : m.profile + "\n" + text.trimmed }
                        store.attached[matchID] = nil
                        dismiss()
                    }
                    GradientButton(title: "Her message", icon: "bubble.left.fill") {
                        store.addMessage(matchID, mine: false, text: text)
                        store.attached[matchID] = nil
                        dismiss()
                    }
                }
            }
            .padding(16)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Text found")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarLeading) { Button("Cancel") { dismiss() } } }
        }
        .preferredColorScheme(.dark)
    }
}

struct OfflineNote: View {
    @EnvironmentObject var router: Router

    var body: some View {
        Button { router.tab = .me } label: {
            HStack(spacing: 8) {
                Image(systemName: "books.vertical.fill").foregroundColor(Theme.gold)
                Text("From the built-in library. Add your Claude key in Me for lines written for her exact words.")
                    .font(.footnote).foregroundColor(Theme.dim).multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 4)
        }
        .buttonStyle(.plain)
    }
}

struct RepliesSection: View {
    let match: Match
    let coach: Coach
    @EnvironmentObject var store: Store

    private var title: String {
        coach.kind == CoachTask.opener.rawValue || match.messages.isEmpty ? "Your opener" : "Say this"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: title, note: coach.at.formatted(date: .omitted, time: .shortened))
            if coach.offline { OfflineNote() }
            if let read = coach.read, !read.note.isEmpty { ReadCard(read: read) }
            ForEach(coach.replies) { reply in
                ReplyCard(reply: reply, onCopy: { store.copy(reply.text, app: match.app) }, onSent: { store.sent(reply.text, in: match.id) })
            }
            if !coach.nextMove.isEmpty { NextMoveCard(text: coach.nextMove) }
            if !coach.avoid.isEmpty { NextMoveCard(text: coach.avoid, label: "AVOID", icon: "hand.raised.fill", color: Theme.gold) }
            if !coach.beats.isEmpty {
                Text("THEN, WHERE IT CAN GO").font(.system(size: 11, weight: .bold)).foregroundColor(Theme.faint).tracking(0.5)
                    .padding(.top, 4)
                ForEach(coach.beats) { beat in
                    BeatCard(beat: beat, onCopy: { store.copy($0, app: match.app) }, onSent: { store.sent(beat.say, in: match.id) })
                }
            }
            SourcesView(sources: coach.sources)
            if coach.cost > 0 {
                Text(String(format: "About $%.3f for this answer", coach.cost)).font(.caption2).foregroundColor(Theme.faint)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}

struct ScreenplaySection: View {
    let match: Match
    let coach: Coach
    @EnvironmentObject var store: Store

    /// Acts in the order they first appear, each with its beats and their numbers in the whole screenplay.
    private var acts: [(name: String, beats: [(n: Int, beat: Beat)])] {
        var out: [(name: String, beats: [(n: Int, beat: Beat)])] = []
        for (i, beat) in coach.beats.enumerated() {
            let name = beat.act.trimmed.isEmpty ? "Next" : beat.act.trimmed
            if let last = out.indices.last, out[last].name.caseInsensitiveCompare(name) == .orderedSame {
                out[last].beats.append((i + 1, beat))
            } else {
                out.append((name, [(i + 1, beat)]))
            }
        }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "Screenplay", note: "\(coach.beats.count) beats")
            if coach.offline { OfflineNote() }
            if let read = coach.read, !read.note.isEmpty, !coach.offline { ReadCard(read: read) }
            ForEach(Array(acts.enumerated()), id: \.offset) { index, act in
                HStack(spacing: 8) {
                    Text("ACT \(index + 1)").font(.system(size: 11, weight: .heavy)).foregroundColor(.black)
                        .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(Theme.gold))
                    Text(act.name).font(.system(size: 17, weight: .bold, design: .rounded))
                    Rectangle().fill(Theme.line).frame(height: 1)
                }
                .padding(.top, 6)
                ForEach(act.beats, id: \.beat.id) { item in
                    BeatCard(beat: item.beat, number: item.n, onCopy: { store.copy($0, app: match.app) },
                             onSent: { store.sent(item.beat.say, in: match.id) })
                }
            }
            if !coach.nextMove.isEmpty { NextMoveCard(text: coach.nextMove) }
            SourcesView(sources: coach.sources)
            if store.busy[match.id] == nil {
                QuietButton(title: "More threads, keep it going", icon: "infinity", color: Theme.ember) { store.coach(.more, for: match.id) }
            }
            if coach.cost > 0 {
                Text(String(format: "About $%.3f for this screenplay", coach.cost)).font(.caption2).foregroundColor(Theme.faint)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}

/// The buttons that are always in reach at the bottom.
struct ActionBar: View {
    let match: Match
    @EnvironmentObject var store: Store

    private var primary: (title: String, task: CoachTask) {
        if match.messages.isEmpty { return ("Write my opener", .opener) }
        return (match.sheSpokeLast ? "What do I say?" : "What next?", .reply)
    }

    var body: some View {
        let busy = store.busy[match.id] != nil
        HStack(spacing: 10) {
            GradientButton(title: primary.title, icon: "wand.and.stars", busy: busy) { store.coach(primary.task, for: match.id) }
            Button { store.coach(.screenplay, for: match.id) } label: {
                VStack(spacing: 2) {
                    Image(systemName: "theatermasks.fill").font(.system(size: 17))
                    Text("Screenplay").font(.system(size: 11, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(width: 86, height: 50)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.raised))
            }
            .buttonStyle(.plain)
            .disabled(busy)
            .opacity(busy ? 0.5 : 1)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Color.black.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
    }
}

struct EditMatchSheet: View {
    let id: String
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State var name = ""
    @State var app = "Hinge"
    @State var profile = ""
    @State var facts = ""
    @State var loaded = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 10) {
                        TextField("Her first name", text: $name)
                            .textInputAutocapitalization(.words).autocorrectionDisabled()
                            .font(.system(size: 18, weight: .medium))
                        Picker("App", selection: $app) { ForEach(Match.apps, id: \.self) { Text($0).tag($0) } }
                            .pickerStyle(.segmented)
                    }
                    .card()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("HER PROFILE").font(.system(size: 11, weight: .bold)).foregroundColor(Theme.faint).tracking(0.5)
                        TextField("Prompts and answers, what her photos show, anything that stood out.", text: $profile, axis: .vertical)
                            .lineLimit(4...16).font(.system(size: 16))
                    }
                    .card()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("WHAT YOU KNOW ABOUT HER").font(.system(size: 11, weight: .bold)).foregroundColor(Theme.faint).tracking(0.5)
                        TextField("One thing per line: her dog's name, the dish she defended, where she grew up.", text: $facts, axis: .vertical)
                            .lineLimit(3...14).font(.system(size: 16))
                        Text("Talker adds to this as you chat. These become callbacks, which is what makes a conversation memorable.")
                            .font(.footnote).foregroundColor(Theme.faint)
                    }
                    .card()
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("What you know")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        store.update(id, touch: false) { m in
                            m.name = name.trimmed
                            m.app = app
                            m.profile = profile.trimmed
                            m.facts = facts.split(separator: "\n").map { String($0).trimmed }.filter { !$0.isEmpty }
                        }
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                guard !loaded, let m = store.match(id) else { return }
                loaded = true
                name = m.name
                app = m.app
                profile = m.profile
                facts = m.facts.joined(separator: "\n")
            }
        }
        .preferredColorScheme(.dark)
    }
}

import SwiftUI

/// "Restart a chat": he describes what happened, and gets the best way back into the conversation and how to
/// keep it going. Works for a saved chat (its notes and messages go along) or from the description alone.
struct SituationsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var text = ""
    @State private var matchID: String?
    @State private var deleting: Situation?

    /// A first sentence for the common cases; he finishes it in his own words.
    static let starters: [(label: String, text: String)] = [
        ("I went quiet", "We were chatting well, then I got busy and didn't reply for about a week. The last thing she said was "),
        ("She went quiet", "We had a good chat going and then she stopped replying a few days ago. My last message was "),
        ("It fizzled out", "The chat went flat. It was all 'how was your day' and it slowly stopped. "),
        ("After a date", "We met once and I thought it went well. Since then it has been quiet. "),
        ("She cancelled", "We had a plan to meet and she cancelled. She said "),
        ("I said something wrong", "I said something that I think landed badly: "),
        ("Old match", "We matched a long time ago and never really talked. Her profile says "),
        ("I asked her out", "I asked her out and didn't get a clear answer. She said "),
    ]

    private var current: Situation? { router.situationShown.flatMap { store.situation($0) } }
    private var chosen: Match? { matchID.flatMap { store.match($0) } }
    private var busy: Bool { store.busy[Store.situation] != nil }

    private func ask() {
        guard let id = store.restart(text, matchID: matchID) else { return }
        router.situationShown = id
        text = ""
        hideKeyboard()
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    composer.id("top")
                    if let since = store.busy[Store.situation] {
                        ThinkingCard(since: since, task: .situation, shots: (store.attached[Store.situation] ?? []).count).id("thinking")
                    }
                    if let error = store.errors[Store.situation] { ErrorBanner(text: error) }
                    if let s = current, let coach = s.coach {
                        SituationResult(situation: s, coach: coach).id("result")
                    }
                    earlier.id("earlier")
                    Color.clear.frame(height: 8).id("bottom")
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 20)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: current?.coach?.at) { at in
                if at != nil { withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("result", anchor: .top) } }
            }
            .onChange(of: router.scrollTarget) { target in
                if let t = target { proxy.scrollTo(t, anchor: .top) }
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle("Restart a chat")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { hideKeyboard() }
            }
        }
        .onAppear {
            if let m = router.situationMatch {
                matchID = m
                router.situationMatch = nil
                router.situationShown = nil
            }
        }
        .confirmationDialog("Remove this situation?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible) {
            Button("Remove", role: .destructive) {
                if let d = deleting {
                    if router.situationShown == d.id { router.situationShown = nil }
                    store.deleteSituation(d.id)
                }
                deleting = nil
            }
        }
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("What happened?").font(.system(size: 20, weight: .bold, design: .rounded))
            Text("Say it the way you would tell a friend: how it was going, who went quiet, how long ago, and the last thing that was said.")
                .font(.subheadline).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
            TextField("We were talking every day about her trek, then I got busy and didn't reply for ten days…", text: $text, axis: .vertical)
                .lineLimit(4...12)
                .font(.system(size: 16))
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.raised))
            if text.trimmed.isEmpty {
                Flow(spacing: 8) {
                    ForEach(Self.starters, id: \.label) { starter in
                        Button {
                            text = starter.text
                            Haptic.tap()
                        } label: {
                            Text(starter.label).font(.system(size: 14, weight: .semibold)).foregroundColor(.white)
                                .padding(.horizontal, 12).padding(.vertical, 7)
                                .background(Capsule().fill(Theme.raised))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            HStack {
                Text("About").font(.system(size: 15, weight: .semibold))
                Spacer()
                Menu {
                    Button { matchID = nil } label: { Text("No saved chat") }
                    ForEach(store.sortedMatches) { m in
                        Button { matchID = m.id } label: { Text("\(m.displayName) · \(m.app)") }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(chosen?.displayName ?? "No saved chat").lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 11, weight: .bold))
                    }
                    .font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.ember)
                }
            }
            if chosen != nil {
                Text("Her profile notes and the chat you logged go along, so the lines can call back to what you talked about.")
                    .font(.footnote).foregroundColor(Theme.faint).fixedSize(horizontal: false, vertical: true)
            }
            if store.hasKey {
                Text("Optional: add a screenshot of where the chat stopped.").font(.footnote).foregroundColor(Theme.faint)
                ShotButtons(key: Store.situation)
                ShotStrip(key: Store.situation)
            }
            GradientButton(title: "How do I restart?", icon: "arrow.counterclockwise", busy: busy) { ask() }
                .opacity(text.trimmed.isEmpty ? 0.5 : 1)
                .disabled(text.trimmed.isEmpty)
        }
        .card()
    }

    @ViewBuilder
    private var earlier: some View {
        let others = store.state.situations.filter { $0.id != router.situationShown && $0.coach != nil }
        if !others.isEmpty {
            SectionTitle(text: "Earlier", note: "\(others.count)")
            ForEach(others) { s in
                Button { router.situationShown = s.id } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "arrow.counterclockwise").font(.system(size: 14, weight: .bold)).foregroundColor(Theme.ember)
                            .frame(width: 30, height: 30).background(Circle().fill(Theme.ember.opacity(0.14)))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(s.title).font(.system(size: 15)).foregroundColor(.white).lineLimit(2).multilineTextAlignment(.leading)
                            HStack(spacing: 6) {
                                if let m = s.matchID.flatMap({ store.match($0) }) { Chip(text: m.displayName, color: Theme.gold) }
                                Text(s.at.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundColor(Theme.faint)
                            }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundColor(Theme.faint)
                    }
                    .card(14)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button(role: .destructive) { deleting = s } label: { Label("Remove", systemImage: "trash") }
                }
            }
        }
    }
}

/// The answer to one situation: where things stand, the approach, messages to restart with, and what to say next.
struct SituationResult: View {
    let situation: Situation
    let coach: Coach
    @EnvironmentObject var store: Store

    private var match: Match? { situation.matchID.flatMap { store.match($0) } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Group {
                SectionTitle(text: "The way back in", note: coach.at.formatted(date: .omitted, time: .shortened))
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "quote.opening").font(.system(size: 12)).foregroundColor(Theme.faint)
                    Text(situation.text).font(.footnote).foregroundColor(Theme.dim).lineLimit(4)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 4)
                if let m = match { Chip(text: "About \(m.displayName)", color: Theme.gold) }
                if coach.offline { OfflineNote() }
            }
            if let read = coach.read, !read.note.isEmpty { ReadCard(read: read) }
            if !coach.nextMove.isEmpty { NextMoveCard(text: coach.nextMove, label: "THE APPROACH", icon: "map.fill") }
            if !coach.replies.isEmpty {
                Text(coach.replies.count == 1 ? "SEND THIS" : "SEND ONE OF THESE").font(.system(size: 11, weight: .bold))
                    .foregroundColor(Theme.faint).tracking(0.5).padding(.top, 4)
                ForEach(coach.replies) { reply in
                    ReplyCard(reply: reply, onCopy: { store.copy(reply.text, app: match?.app) },
                              onSent: { store.sent(reply.text, inSituation: situation.id) })
                }
            }
            if !coach.avoid.isEmpty { NextMoveCard(text: coach.avoid, label: "AVOID", icon: "hand.raised.fill", color: Theme.gold) }
            if !coach.beats.isEmpty {
                Text("THEN KEEP IT GOING").font(.system(size: 11, weight: .bold)).foregroundColor(Theme.faint).tracking(0.5)
                    .padding(.top, 4)
                ForEach(Array(coach.beats.enumerated()), id: \.element.id) { index, beat in
                    BeatCard(beat: beat, number: index + 1, onCopy: { store.copy($0, app: match?.app) },
                             onSent: { store.sent(beat.say, inSituation: situation.id) })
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

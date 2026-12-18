import SwiftUI
import UIKit

/// "Situations": he describes what is going on and gets a way through it. Two kinds:
/// - Restart a chat: a conversation that stopped or went wrong, and the best way back in.
/// - Plan a talk: a call or a date that is coming up, as a detailed flow for half an hour or more.
/// Works for a saved chat (its notes and messages go along) or from the description alone.
struct SituationsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var text = ""
    @State private var matchID: String?
    @State private var minutes = 30
    @State private var deleting: Situation?

    typealias Starter = (label: String, text: String)

    /// A first sentence for the common cases; he finishes it in his own words.
    static let restartStarters: [Starter] = [
        ("I went quiet", "We were chatting well, then I got busy and didn't reply for about a week. The last thing she said was "),
        ("She went quiet", "We had a good chat going and then she stopped replying a few days ago. My last message was "),
        ("It fizzled out", "The chat went flat. It was all 'how was your day' and it slowly stopped. "),
        ("After a date", "We met once and I thought it went well. Since then it has been quiet. "),
        ("She cancelled", "We had a plan to meet and she cancelled. She said "),
        ("I said something wrong", "I said something that I think landed badly: "),
        ("Old match", "We matched a long time ago and never really talked. Her profile says "),
        ("I asked her out", "I asked her out and didn't get a clear answer. She said "),
    ]

    static let flowStarters: [Starter] = [
        ("She gave me her number", "We matched and chatted for three days on Hinge. Today she gave me her number and asked if we could talk. We have mostly talked about "),
        ("First call tonight", "We are having our first phone call tonight after chatting for a while. So far we have talked about "),
        ("Video call", "We agreed to do a video call. We have been chatting for "),
        ("First date", "We are meeting for the first time, for coffee. From the chat I know that she "),
        ("Second date", "The first date went well and we are meeting again. Last time we talked about "),
        ("Meeting after a long chat", "We have been texting for weeks and are finally meeting. The chat has been mostly about "),
    ]

    private var isFlow: Bool { router.situationMode == CoachTask.flow.rawValue }
    private var current: Situation? { router.situationShown.flatMap { store.situation($0) } }
    private var chosen: Match? { matchID.flatMap { store.match($0) } }
    private var busy: Bool { store.busy[Store.situation] != nil }

    private func ask() {
        guard let id = store.restart(text, matchID: matchID, kind: isFlow ? .flow : .situation, minutes: minutes) else { return }
        router.situationShown = id
        text = ""
        hideKeyboard()
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Picker("Kind", selection: $router.situationMode) {
                        Text("Restart a chat").tag(CoachTask.situation.rawValue)
                        Text("Plan a call or date").tag(CoachTask.flow.rawValue)
                    }
                    .pickerStyle(.segmented)
                    .id("top")
                    composer
                    if let since = store.busy[Store.situation] {
                        ThinkingCard(since: since, task: store.busyTask[Store.situation] ?? .situation,
                                     shots: (store.attached[Store.situation] ?? []).count).id("thinking")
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
        .navigationTitle("Situations")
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
        .onChange(of: router.situationMode) { _ in text = "" }
        .fullScreenCover(isPresented: Binding(get: { router.cueCards != nil }, set: { if !$0 { router.cueCards = nil } })) {
            if let s = router.cueCards.flatMap({ store.situation($0) }), let coach = s.coach {
                CueCardsView(coach: coach, minutes: s.minutes)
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
            Text(isFlow ? "What's coming up?" : "What happened?").font(.system(size: 20, weight: .bold, design: .rounded))
            Text(isFlow
                 ? "Describe it the way you would tell a friend: how you got here, what you have talked about so far, and what is planned. You get a flow for the whole conversation."
                 : "Say it the way you would tell a friend: how it was going, who went quiet, how long ago, and the last thing that was said.")
                .font(.subheadline).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
            TextField(isFlow
                      ? "We chatted for three days on Hinge, then she gave me her number and asked if we could talk today…"
                      : "We were talking every day about her trek, then I got busy and didn't reply for ten days…",
                      text: $text, axis: .vertical)
                .lineLimit(4...12)
                .font(.system(size: 16))
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.raised))
            if text.trimmed.isEmpty {
                Flow(spacing: 8) {
                    ForEach(isFlow ? Self.flowStarters : Self.restartStarters, id: \.label) { starter in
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
            if isFlow {
                HStack {
                    Text("Long enough for").font(.system(size: 15, weight: .semibold))
                    Spacer()
                    Picker("Minutes", selection: $minutes) {
                        ForEach([15, 30, 45, 60], id: \.self) { Text("\($0) min").tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 230)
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
                Text(isFlow
                     ? "Her profile notes and the chat you logged go along, so the flow can pick up what you two already talked about."
                     : "Her profile notes and the chat you logged go along, so the lines can call back to what you talked about.")
                    .font(.footnote).foregroundColor(Theme.faint).fixedSize(horizontal: false, vertical: true)
            }
            if store.hasKey {
                Text(isFlow ? "Optional: add screenshots of the chat so far." : "Optional: add a screenshot of where the chat stopped.")
                    .font(.footnote).foregroundColor(Theme.faint)
                ShotButtons(key: Store.situation)
                ShotStrip(key: Store.situation)
            }
            GradientButton(title: isFlow ? "Write my conversation flow" : "How do I restart?",
                           icon: isFlow ? "text.line.first.and.arrowtriangle.forward" : "arrow.counterclockwise", busy: busy) { ask() }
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
                Button {
                    router.situationMode = s.kind
                    router.situationShown = s.id
                } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: s.isFlow ? "phone.fill" : "arrow.counterclockwise").font(.system(size: 14, weight: .bold))
                            .foregroundColor(Theme.ember)
                            .frame(width: 30, height: 30).background(Circle().fill(Theme.ember.opacity(0.14)))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(s.title).font(.system(size: 15)).foregroundColor(.white).lineLimit(2).multilineTextAlignment(.leading)
                            HStack(spacing: 6) {
                                if s.isFlow { Chip(text: "\(s.minutes) min flow", color: Theme.sky) }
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

/// Beats grouped under their act names, in the order the acts first appear, numbered through the whole list.
struct ActList: View {
    let beats: [Beat]
    var label = "ACT"
    let onCopy: (String) -> Void
    var onSent: ((Beat) -> Void)?

    static func groups(_ beats: [Beat]) -> [(name: String, beats: [(n: Int, beat: Beat)])] {
        var out: [(name: String, beats: [(n: Int, beat: Beat)])] = []
        for (i, beat) in beats.enumerated() {
            let name = beat.act.trimmed.isEmpty ? "Next" : beat.act.trimmed
            if let last = out.indices.last, out[last].name.caseInsensitiveCompare(name) == .orderedSame {
                out[last].beats.append((i + 1, beat))
            } else {
                out.append((name, [(i + 1, beat)]))
            }
        }
        return out
    }

    /// "Warm-up · 0 to 3 min" -> ("Warm-up", "0 to 3 min")
    static func split(_ act: String) -> (name: String, time: String) {
        let parts = act.components(separatedBy: " · ")
        return parts.count > 1 ? (parts[0], parts.dropFirst().joined(separator: " · ")) : (act, "")
    }

    var body: some View {
        ForEach(Array(Self.groups(beats).enumerated()), id: \.offset) { index, act in
            let title = Self.split(act.name)
            HStack(spacing: 8) {
                Text("\(label) \(index + 1)").font(.system(size: 11, weight: .heavy)).foregroundColor(.black)
                    .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(Theme.gold))
                Text(title.name).font(.system(size: 17, weight: .bold, design: .rounded)).lineLimit(2)
                Rectangle().fill(Theme.line).frame(height: 1)
                if !title.time.isEmpty {
                    Text(title.time).font(.system(size: 12, weight: .semibold)).foregroundColor(Theme.sky).fixedSize()
                }
            }
            .padding(.top, 6)
            ForEach(act.beats, id: \.beat.id) { item in
                BeatCard(beat: item.beat, number: item.n, onCopy: onCopy, onSent: onSent.map { sent in { sent(item.beat) } })
            }
        }
    }
}

/// The answer to one situation: where things stand, the approach, what to send, and what to say next.
struct SituationResult: View {
    let situation: Situation
    let coach: Coach
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router

    private var match: Match? { situation.matchID.flatMap { store.match($0) } }
    private var isFlow: Bool { situation.isFlow }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Group {
                SectionTitle(text: isFlow ? "Your conversation flow" : "The way back in",
                             note: isFlow ? "about \(situation.minutes) min" : coach.at.formatted(date: .omitted, time: .shortened))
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
            if !coach.nextMove.isEmpty {
                NextMoveCard(text: coach.nextMove, label: isFlow ? "HOW TO START" : "THE APPROACH", icon: isFlow ? "play.fill" : "map.fill")
            }
            if !coach.replies.isEmpty {
                Text(isFlow ? "SEND BEFOREHAND" : (coach.replies.count == 1 ? "SEND THIS" : "SEND ONE OF THESE"))
                    .font(.system(size: 11, weight: .bold)).foregroundColor(Theme.faint).tracking(0.5).padding(.top, 4)
                ForEach(coach.replies) { reply in
                    ReplyCard(reply: reply, onCopy: { store.copy(reply.text, app: match?.app) },
                              onSent: { store.sent(reply.text, inSituation: situation.id) })
                }
            }
            if !coach.avoid.isEmpty { NextMoveCard(text: coach.avoid, label: "AVOID", icon: "hand.raised.fill", color: Theme.gold) }
            if !coach.beats.isEmpty {
                if isFlow {
                    GradientButton(title: "Open as cue cards", icon: "rectangle.stack.fill") { router.cueCards = situation.id }
                    Text("One step per screen in large type, for glancing at during the call. The screen stays awake.")
                        .font(.footnote).foregroundColor(Theme.faint).fixedSize(horizontal: false, vertical: true)
                    ActList(beats: coach.beats, label: "PART", onCopy: { store.copy($0) })
                } else {
                    Text("THEN KEEP IT GOING").font(.system(size: 11, weight: .bold)).foregroundColor(Theme.faint).tracking(0.5)
                        .padding(.top, 4)
                    ForEach(Array(coach.beats.enumerated()), id: \.element.id) { index, beat in
                        BeatCard(beat: beat, number: index + 1, onCopy: { store.copy($0, app: match?.app) },
                                 onSent: { store.sent(beat.say, inSituation: situation.id) })
                    }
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

/// The flow one step per page, in large type: made to be glanced at during a call, with the screen kept awake.
struct CueCardsView: View {
    let coach: Coach
    let minutes: Int
    @EnvironmentObject var router: Router
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    var body: some View {
        let beats = coach.beats
        VStack(spacing: 0) {
            HStack {
                Text("\(min(page + 1, max(beats.count, 1))) of \(beats.count)").font(.system(size: 15, weight: .semibold)).foregroundColor(Theme.dim)
                Spacer()
                Text("about \(minutes) min").font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.sky)
                Spacer()
                Button { router.cueCards = nil; dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundColor(.white)
                        .frame(width: 36, height: 36).background(Circle().fill(Theme.raised))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            ProgressView(value: Double(min(page + 1, beats.count)), total: Double(max(beats.count, 1)))
                .tint(Theme.ember)
                .padding(.horizontal, 20)
                .padding(.top, 10)
            TabView(selection: $page) {
                ForEach(Array(beats.enumerated()), id: \.offset) { index, beat in
                    CueCard(beat: beat).tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            HStack(spacing: 12) {
                QuietButton(title: "Back", icon: "chevron.left") { withAnimation { page = max(0, page - 1) } }
                    .opacity(page == 0 ? 0.4 : 1)
                GradientButton(title: page >= beats.count - 1 ? "Done" : "Next", icon: page >= beats.count - 1 ? "checkmark" : "chevron.right") {
                    if page >= beats.count - 1 { router.cueCards = nil; dismiss() } else { withAnimation { page += 1 } }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .background(Theme.bg.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: router.cuePage) { p in
            if let p = p, beats.indices.contains(p) { page = p }
        }
    }
}

struct CueCard: View {
    let beat: Beat

    var body: some View {
        let title = ActList.split(beat.act)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    if !title.name.isEmpty { Chip(text: title.name, color: Theme.gold) }
                    if !title.time.isEmpty { Chip(text: title.time, color: Theme.sky, icon: "clock") }
                }
                if !beat.title.isEmpty {
                    Text(beat.title).font(.system(size: 17, weight: .bold)).foregroundColor(Theme.gold)
                }
                Text(beat.say).font(.system(size: 28, weight: .semibold, design: .rounded)).foregroundColor(.white)
                    .lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                if !beat.why.isEmpty {
                    Text(beat.why).font(.system(size: 15)).foregroundColor(Theme.faint).fixedSize(horizontal: false, vertical: true)
                }
                ForEach(Array(beat.branches.enumerated()), id: \.offset) { _, b in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(b.ifShe.uppercased()).font(.system(size: 12, weight: .bold)).foregroundColor(Theme.sky).tracking(0.4)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(b.then).font(.system(size: 19, weight: .medium)).foregroundColor(.white.opacity(0.95))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.raised))
                }
                if !beat.share.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("YOUR TURN").font(.system(size: 12, weight: .bold)).foregroundColor(Theme.mint).tracking(0.4)
                        Text(beat.share).font(.system(size: 18, weight: .medium)).foregroundColor(.white.opacity(0.95))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.mint.opacity(0.10)))
                }
            }
            .padding(20)
        }
    }
}

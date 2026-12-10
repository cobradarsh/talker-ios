import SwiftUI

/// The built-in library: works with no network and no key.
struct TopicsView: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var router: Router
    @State private var spin: LibThread?

    private var lib: Library { store.library }
    private var saved: [LibThread] { lib.allThreads.filter { store.state.favourites.contains($0.id) } }

    private func respin() {
        let pool = lib.allThreads.filter { $0.id != spin?.id }
        withAnimation(.easeOut(duration: 0.2)) { spin = pool.randomElement() }
        Haptic.soft()
    }

    var body: some View {
        NavigationStack(path: $router.topicsPath) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        spinCard.id("top")
                        if !saved.isEmpty {
                            SectionTitle(text: "Saved", note: "\(saved.count)")
                            ForEach(saved) { t in thread(t) }
                        }
                        SectionTitle(text: "Topics", note: "\(lib.allThreads.count) threads").id("topics")
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                            ForEach(lib.decks) { deck in
                                NavigationLink(value: "deck:" + deck.id) { DeckTile(deck: deck) }.buttonStyle(.plain)
                            }
                        }
                        SectionTitle(text: "Games", note: "when it needs play").id("games")
                        ForEach(lib.games) { g in
                            NavigationLink(value: "game:" + g.id) { TopicRow(emoji: g.emoji, title: g.title, note: g.how) }.buttonStyle(.plain)
                        }
                        Group {
                        SectionTitle(text: "Stuck?", note: "sticky moments").id("rescues")
                        ForEach(lib.rescues) { r in
                            NavigationLink(value: "rescue:" + r.id) { TopicRow(emoji: "🛟", title: r.title, note: r.advice) }.buttonStyle(.plain)
                        }
                        SectionTitle(text: "Restart a chat", note: "when it stopped").id("restarts")
                        ForEach(lib.restarts) { r in
                            NavigationLink(value: "restart:" + r.id) { TopicRow(emoji: "🔄", title: r.title, note: r.read) }.buttonStyle(.plain)
                        }
                        SectionTitle(text: "Make a plan", note: "from chat to meeting").id("plans")
                        ForEach(lib.plans) { p in
                            NavigationLink(value: "plan:" + p.id) { TopicRow(emoji: "📍", title: p.title, note: p.advice) }.buttonStyle(.plain)
                        }
                        SectionTitle(text: "Easy to talk to").id("tips")
                        ForEach(lib.tips, id: \.self) { tip in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(tip.title).font(.system(size: 16, weight: .bold))
                                Text(tip.text).font(.subheadline).foregroundColor(Theme.dim).fixedSize(horizontal: false, vertical: true)
                            }
                            .card(14)
                        }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
                .onChange(of: router.scrollTarget) { target in
                    if let t = target { proxy.scrollTo(t, anchor: .top) }
                }
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Topics")
            .navigationDestination(for: String.self) { key in TopicDetail(key: key) }
            .onAppear { if spin == nil { spin = lib.allThreads.randomElement() } }
        }
    }

    private func thread(_ t: LibThread) -> some View {
        BeatCard(beat: t.beat(act: ""), onCopy: { store.copy($0) },
                 favourite: store.state.favourites.contains(t.id), onFavourite: { store.toggleFavourite(t.id) })
    }

    private var spinCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "dice.fill").foregroundStyle(Theme.grad)
                Text("Something to say right now").font(.system(size: 18, weight: .bold, design: .rounded))
                Spacer()
            }
            if let t = spin {
                if let deck = lib.deck(of: t.id) { Chip(text: deck.emoji + " " + deck.title) }
                thread(t).id(t.id)
            }
            QuietButton(title: "Another one", icon: "arrow.triangle.2.circlepath", color: Theme.ember) { respin() }
        }
    }
}

struct DeckTile: View {
    let deck: Deck

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(deck.emoji).font(.system(size: 30))
            Text(deck.title).font(.system(size: 16, weight: .bold)).foregroundColor(.white).lineLimit(2)
                .multilineTextAlignment(.leading)
            Text("\(deck.threads.count) threads").font(.caption).foregroundColor(Theme.faint)
        }
        .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        .card(14)
    }
}

struct TopicRow: View {
    let emoji: String
    let title: String
    let note: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(emoji).font(.system(size: 26)).frame(width: 36)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.system(size: 16, weight: .bold)).foregroundColor(.white).multilineTextAlignment(.leading)
                Text(note).font(.footnote).foregroundColor(Theme.dim).lineLimit(2).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundColor(Theme.faint)
        }
        .card(14)
    }
}

/// One deck, game, rescue or plan. The key is "deck:<id>", "game:<id>", "rescue:<id>" or "plan:<id>".
struct TopicDetail: View {
    let key: String
    @EnvironmentObject var store: Store

    private var kind: String { String(key.split(separator: ":").first ?? "") }
    private var ident: String { String(key.split(separator: ":", maxSplits: 1).last ?? "") }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                switch kind {
                case "deck":
                    if let deck = store.library.decks.first(where: { $0.id == ident }) { deckBody(deck) }
                case "restart":
                    if let r = store.library.restarts.first(where: { $0.id == ident }) { restartBody(r) }
                case "game":
                    if let game = store.library.games.first(where: { $0.id == ident }) {
                        advice(game.how)
                        LineList(lines: game.lines) { store.copy($0) }
                    }
                default:
                    if let book = (store.library.rescues + store.library.plans).first(where: { $0.id == ident }) {
                        advice(book.advice)
                        LineList(lines: book.lines) { store.copy($0) }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var title: String {
        let lib = store.library
        switch kind {
        case "deck": return lib.decks.first { $0.id == ident }?.title ?? "Topic"
        case "game": return lib.games.first { $0.id == ident }?.title ?? "Game"
        case "restart": return lib.restarts.first { $0.id == ident }?.title ?? "Restart"
        default: return (lib.rescues + lib.plans).first { $0.id == ident }?.title ?? "Topic"
        }
    }

    private func advice(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lightbulb.fill").foregroundColor(Theme.gold)
            Text(text).font(.subheadline).foregroundColor(.white.opacity(0.9)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .card(14, fill: Theme.gold.opacity(0.10))
    }

    @ViewBuilder
    private func restartBody(_ r: Restart) -> some View {
        ReadCard(read: Reading(temp: r.temp, note: r.read))
        NextMoveCard(text: r.advice, label: "THE APPROACH", icon: "map.fill")
        LineList(lines: r.lines) { store.copy($0) }
        NextMoveCard(text: r.avoid, label: "AVOID", icon: "hand.raised.fill", color: Theme.gold)
        if !r.beats.isEmpty {
            Text("THEN KEEP IT GOING").font(.system(size: 11, weight: .bold)).foregroundColor(Theme.faint).tracking(0.5)
            ForEach(Array(r.beats.enumerated()), id: \.element.id) { index, t in
                BeatCard(beat: t.beat(act: ""), number: index + 1, onCopy: { store.copy($0) })
            }
        }
    }

    @ViewBuilder
    private func deckBody(_ deck: Deck) -> some View {
        advice(deck.blurb)
        ForEach(deck.threads) { t in
            BeatCard(beat: t.beat(act: ""), onCopy: { store.copy($0) },
                     favourite: store.state.favourites.contains(t.id), onFavourite: { store.toggleFavourite(t.id) })
        }
    }
}

import Foundation

/// The built-in library: topics with scripted threads, games, openers, rescues and plans. Works with no network.
struct LibThread: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var say: String
    var why: String
    var branches: [Branch]
    var share: String

    func beat(act: String) -> Beat {
        Beat(id: id, act: act, title: title, say: say, why: why, branches: branches, share: share)
    }
}

struct Deck: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var emoji: String
    var blurb: String
    var keywords: [String]
    var threads: [LibThread]
}

struct Game: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var emoji: String
    var how: String
    var lines: [String]
}

struct OpenerCue: Codable, Identifiable, Equatable {
    var id: String
    var cue: String
    var keywords: [String]
    var lines: [String]
}

/// A sticky situation (or a step towards meeting) with advice and lines.
struct Playbook: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var advice: String
    var lines: [String]
}

/// A way back into a conversation that has stopped, for one kind of situation.
struct Restart: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var keywords: [String]
    /// How open the door probably still is: "warm", "neutral" or "cool".
    var temp: String
    var read: String
    var advice: String
    var avoid: String
    var lines: [String]
    /// What to say once she answers.
    var beats: [LibThread]
}

/// One stretch of a live conversation: its share of the time, lines of its own, and how many topic threads to add.
struct FlowPhase: Codable, Equatable {
    var name: String
    /// Part of the whole conversation, 0 to 1 (the shares of a flow add up to 1).
    var share: Double
    var beats: [LibThread]
    /// Topic threads to add from the decks, for a 30-minute conversation.
    var threads: Int
    /// Which decks those come from: "light", "deep", "whatif", or "" for none.
    var decks: String
    var game: Bool
}

/// A script for a conversation in real time (a call, a first date): what to send before, how to open, the phases,
/// and questions to keep in the pocket for a pause.
struct FlowPlan: Codable, Identifiable, Equatable {
    var id: String
    var title: String
    var keywords: [String]
    var mindset: String
    var open: String
    var avoid: String
    var before: [String]
    var phases: [FlowPhase]
    var quiet: LibThread
}

struct Tip: Codable, Equatable, Hashable {
    var title: String
    var text: String
}

struct Library: Codable, Equatable {
    var version = 1
    var decks: [Deck] = []
    var games: [Game] = []
    var openers: [OpenerCue] = []
    var rescues: [Playbook] = []
    var plans: [Playbook] = []
    var restarts: [Restart] = []
    var flows: [FlowPlan] = []
    var followups: [String] = []
    var tips: [Tip] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = c.val(.version, 1)
        decks = c.val(.decks, [])
        games = c.val(.games, [])
        openers = c.val(.openers, [])
        rescues = c.val(.rescues, [])
        plans = c.val(.plans, [])
        restarts = c.val(.restarts, [])
        flows = c.val(.flows, [])
        followups = c.val(.followups, [])
        tips = c.val(.tips, [])
    }

    static func load(from url: URL) -> Library {
        guard let data = try? Data(contentsOf: url), let lib = try? JSONDecoder().decode(Library.self, from: data) else {
            return Library()
        }
        return lib
    }

    var allThreads: [LibThread] { decks.flatMap { $0.threads } }

    func deck(of threadID: String) -> Deck? { decks.first { d in d.threads.contains { $0.id == threadID } } }

    /// Problems in the file, for the tests: every line must be sendable as it is.
    func problems() -> [String] {
        var out: [String] = []
        var ids = Set<String>()
        func seen(_ id: String) { if !ids.insert(id).inserted { out.append("duplicate id \(id)") } }
        func line(_ s: String, _ at: String) {
            if s.trimmed.isEmpty { out.append("empty line in \(at)") }
            if s.count > 220 { out.append("line too long in \(at): \(s.prefix(40))…") }
            if s.contains("\n") { out.append("line break in \(at)") }
        }
        for d in decks {
            seen(d.id)
            if d.threads.count < 4 { out.append("deck \(d.id) has only \(d.threads.count) threads") }
            for t in d.threads {
                seen(t.id)
                line(t.say, t.id); line(t.title, t.id); line(t.why, t.id)
                if t.branches.count < 2 { out.append("\(t.id) needs two branches") }
                for b in t.branches { line(b.ifShe, t.id); line(b.then, t.id) }
            }
        }
        for g in games { seen(g.id); g.lines.forEach { line($0, g.id) }; if g.lines.count < 3 { out.append("game \(g.id) is short") } }
        for o in openers { seen(o.id); o.lines.forEach { line($0, o.id) }; if o.lines.count < 3 { out.append("opener \(o.id) is short") } }
        for r in rescues + plans { seen(r.id); r.lines.forEach { line($0, r.id) }; if r.lines.count < 3 { out.append("\(r.id) is short") } }
        for r in restarts {
            seen(r.id)
            r.lines.forEach { line($0, r.id) }
            if r.lines.count < 3 { out.append("restart \(r.id) is short") }
            if !["warm", "neutral", "cool"].contains(r.temp) { out.append("restart \(r.id) has no temperature") }
            if r.read.trimmed.isEmpty || r.advice.trimmed.isEmpty || r.avoid.trimmed.isEmpty { out.append("restart \(r.id) lacks its notes") }
            for b in r.beats {
                seen(b.id)
                line(b.say, b.id)
                if b.branches.count < 2 { out.append("\(b.id) needs two branches") }
                for br in b.branches { line(br.then, b.id) }
            }
        }
        if !restarts.isEmpty, !restarts.contains(where: { $0.keywords.isEmpty }) { out.append("no general restart") }
        for f in flows {
            seen(f.id)
            f.before.forEach { line($0, f.id) }
            if f.before.count < 2 { out.append("flow \(f.id) needs lines to send before") }
            if f.mindset.trimmed.isEmpty || f.open.trimmed.isEmpty || f.avoid.trimmed.isEmpty { out.append("flow \(f.id) lacks its notes") }
            if abs(f.phases.reduce(0) { $0 + $1.share } - 1) > 0.001 { out.append("flow \(f.id): the phases do not add up to the whole") }
            for b in f.phases.flatMap({ $0.beats }) + [f.quiet] {
                seen(b.id)
                line(b.say, b.id); line(b.title, b.id); line(b.why, b.id)
                if b.branches.count < 2 { out.append("\(b.id) needs two branches") }
                for br in b.branches { line(br.ifShe, b.id); line(br.then, b.id) }
            }
            for p in f.phases where !["", "light", "deep", "whatif"].contains(p.decks) { out.append("flow \(f.id): unknown decks \(p.decks)") }
        }
        if followups.count < 10 { out.append("too few follow-ups") }
        return out
    }
}

/// Finds the library topics that fit what is known about her.
enum Matcher {
    /// Lower case, punctuation to spaces, padded so that " word" finds whole words and their endings.
    static func fold(_ s: String) -> String { " " + Transcript.normalize(s) + " " }

    static func score(_ keywords: [String], in folded: String) -> Int {
        var n = 0
        for k in keywords {
            let key = Transcript.normalize(k)
            guard !key.isEmpty else { continue }
            // Words of up to three letters must match whole ("art" is not "artichoke"); longer ones also match
            // their endings ("trek" finds "trekking").
            let hit = key.count <= 3 ? folded.contains(" " + key + " ") : folded.contains(" " + key)
            if hit { n += key.contains(" ") ? 3 : 2 }
        }
        return n
    }

    /// Decks ordered by how well they fit, best first; decks with no hit keep their library order after those.
    static func rank(_ decks: [Deck], for text: String) -> [(deck: Deck, score: Int)] {
        let folded = fold(text)
        let scored = decks.enumerated().map { (i: $0.offset, deck: $0.element, score: score($0.element.keywords, in: folded)) }
        return scored.sorted { $0.score != $1.score ? $0.score > $1.score : $0.i < $1.i }.map { (deck: $0.deck, score: $0.score) }
    }

    /// The restart that fits a described situation best; the general one (no keywords) when nothing matches.
    static func restart(_ restarts: [Restart], for text: String) -> Restart? {
        let folded = fold(text)
        var best: (restart: Restart, score: Int)?
        for r in restarts {
            let s = score(r.keywords, in: folded)
            if s > 0, s > (best?.score ?? 0) { best = (r, s) }
        }
        return best?.restart ?? restarts.first { $0.keywords.isEmpty } ?? restarts.last
    }

    /// The flow for the kind of live conversation he describes; the first one (a call) when nothing says otherwise.
    static func flow(_ flows: [FlowPlan], for text: String) -> FlowPlan? {
        let folded = fold(text)
        var best: (flow: FlowPlan, score: Int)?
        for f in flows {
            let s = score(f.keywords, in: folded)
            if s > 0, s > (best?.score ?? 0) { best = (f, s) }
        }
        return best?.flow ?? flows.first
    }

    static func cues(_ openers: [OpenerCue], for text: String) -> [OpenerCue] {
        let folded = fold(text)
        return openers.map { (cue: $0, score: score($0.keywords, in: folded)) }.filter { $0.score > 0 }
            .sorted { $0.score > $1.score }.map { $0.cue }
    }
}

/// The coach without the network: picks from the library what fits her profile and the chat so far.
/// Lines are general ones (with [slots] to fill in), not written for her message.
enum OfflineCoach {
    static func pick<T, G: RandomNumberGenerator>(_ items: [T], _ n: Int, using rng: inout G) -> [T] {
        Array(items.shuffled(using: &rng).prefix(n))
    }

    /// Threads that fit her, best decks first, skipping ones already used; topped up from the other decks.
    static func threads<G: RandomNumberGenerator>(_ lib: Library, for match: Match, count: Int, skip: Set<String>,
                                                  from deckIDs: Set<String>? = nil, using rng: inout G) -> [LibThread] {
        let ranked = Matcher.rank(lib.decks.filter { deckIDs?.contains($0.id) ?? true }, for: match.haystack)
        let hits = ranked.filter { $0.score > 0 }.map { $0.deck }
        let rest = ranked.filter { $0.score == 0 }.map { $0.deck }.shuffled(using: &rng)
        var out: [LibThread] = []
        // One thread from each deck in turn (the fitting decks first), so that the plan covers several topics.
        for _ in 0..<8 where out.count < count {
            var added = false
            for d in hits + rest where out.count < count {
                let taken = Set(out.map { $0.id })
                let free = d.threads.filter { !skip.contains($0.id) && !taken.contains($0.id) }
                if let t = free.shuffled(using: &rng).first {
                    out.append(t)
                    added = true
                }
            }
            if !added { break }
        }
        return out
    }

    static func usedIDs(_ match: Match) -> Set<String> {
        Set((match.screenplay?.beats ?? []).map { $0.id } + (match.replies?.beats ?? []).map { $0.id })
    }

    static func fill(_ line: String, name: String) -> String {
        let n = name.trimmed
        return n.isEmpty ? line.replacingOccurrences(of: "Hi [name]. ", with: "Hi! ").replacingOccurrences(of: "Hey [name]. ", with: "Hey! ")
                             .replacingOccurrences(of: ", [name].", with: ".")
                         : line.replacingOccurrences(of: "[name]", with: n)
    }

    static func opener<G: RandomNumberGenerator>(_ lib: Library, match: Match, using rng: inout G) -> Coach {
        var c = Coach()
        c.kind = CoachTask.opener.rawValue
        c.offline = true
        let cues = Matcher.cues(lib.openers, for: match.profile)
        var lines: [(String, String)] = []
        for cue in cues.prefix(3) {
            if let l = cue.lines.shuffled(using: &rng).first { lines.append((l, cue.cue)) }
        }
        let general = lib.openers.filter { $0.keywords.isEmpty }
        let blank = match.profile.trimmed.count < 20
        for cue in general where lines.count < 4 {
            if cue.id == "open-blank" && !blank && !cues.isEmpty { continue }
            if let l = cue.lines.shuffled(using: &rng).first { lines.append((l, cue.cue)) }
        }
        c.replies = lines.map { ReplyOption(tone: "Opener", text: fill($0.0, name: match.name), why: "Fits: \($0.1.lowercased()).") }
        c.beats = threads(lib, for: match, count: 3, skip: usedIDs(match), using: &rng).map { $0.beat(act: "After she replies") }
        c.read = Reading(temp: "neutral", note: "Nothing sent yet. Pick the opener that points at something real in her profile and fill in the [slots].")
        c.nextMove = "Once she answers, reply to what she said, add one thing about yourself, then ask the next question."
        return c
    }

    static func reply<G: RandomNumberGenerator>(_ lib: Library, match: Match, using rng: inout G) -> Coach {
        var c = Coach()
        c.kind = CoachTask.reply.rawValue
        c.offline = true
        let last = match.herLast?.text ?? ""
        let short = Transcript.normalize(last).split(separator: " ").count <= 2 && !last.isEmpty
        var options: [ReplyOption] = []
        // A topic she just brought up comes first.
        let fitting = Matcher.rank(lib.decks, for: last).filter { $0.score > 0 }
        let skip = usedIDs(match)
        for hit in fitting.prefix(2) {
            if let t = hit.deck.threads.filter({ !skip.contains($0.id) }).shuffled(using: &rng).first {
                options.append(ReplyOption(tone: hit.deck.title, text: t.say, why: t.why))
            }
        }
        if short, let r = lib.rescues.first(where: { $0.id == "rescue-one-word" }), let l = r.lines.first {
            options.append(ReplyOption(tone: "Go lighter", text: l, why: r.advice))
        }
        for f in pick(lib.followups, 3 - min(3, options.count) + 1, using: &rng) where options.count < 4 {
            options.append(ReplyOption(tone: "Follow-up", text: f, why: "Works after almost anything she tells you. Then add one thing of your own."))
        }
        c.replies = options
        c.beats = threads(lib, for: match, count: 2, skip: skip, using: &rng).map { $0.beat(act: "Next thread") }
        let temp = short ? "cool" : "neutral"
        c.read = Reading(temp: temp, note: short
            ? "Her last message was very short. Go lighter and easier rather than asking something bigger."
            : "These are general lines from the built-in library. Add your Claude key in Me to get replies written for her exact message.")
        c.nextMove = "Answer what she said, add one thing of your own, then ask."
        return c
    }

    static func screenplay<G: RandomNumberGenerator>(_ lib: Library, match: Match, using rng: inout G) -> Coach {
        var c = Coach()
        c.kind = CoachTask.screenplay.rawValue
        c.offline = true
        let skip = usedIDs(match)
        var beats: [Beat] = []
        if match.messages.isEmpty {
            let o = opener(lib, match: match, using: &rng)
            if let first = o.replies.first {
                beats.append(Beat(act: "Open", title: "The first message", say: first.text, why: first.why,
                                  branches: [Branch(ifShe: "She answers", then: "Reply to what she said, add one thing about yourself, then ask the next question."),
                                             Branch(ifShe: "A short answer", then: lib.followups.shuffled(using: &rng).first ?? "Okay, I need the full story.")]))
            }
        }
        let light: Set<String> = Set(lib.decks.map { $0.id }).subtracting(["deeper"])
        for t in threads(lib, for: match, count: 3, skip: skip, from: light, using: &rng) { beats.append(t.beat(act: "Find the spark")) }
        if let g = lib.games.shuffled(using: &rng).first, let first = g.lines.first {
            let rest = Array(g.lines.dropFirst())
            beats.append(Beat(id: g.id, act: "Play", title: g.title, say: first, why: g.how,
                              branches: rest.prefix(3).enumerated().map { Branch(ifShe: $0.offset == 0 ? "She's in" : "Next round", then: $0.element) }))
        }
        let taken = Set(beats.map { $0.id }).union(skip)
        for t in threads(lib, for: match, count: 2, skip: taken, from: light, using: &rng) { beats.append(t.beat(act: "Get curious")) }
        for t in threads(lib, for: match, count: 1, skip: taken, from: ["deeper"], using: &rng) { beats.append(t.beat(act: "Go deeper")) }
        if let p = lib.plans.first(where: { $0.id == "plan-coffee" }) ?? lib.plans.first, let first = p.lines.shuffled(using: &rng).first {
            let busy = lib.plans.first { $0.id == "plan-busy" }?.lines.first ?? "No problem at all. Tell me when things calm down."
            beats.append(Beat(id: p.id, act: "Make a plan", title: p.title, say: first, why: p.advice,
                              branches: [Branch(ifShe: "She says yes", then: "Great. [Day] at [time], [place]? I'll let you pick if you know somewhere better."),
                                         Branch(ifShe: "She's busy or unsure", then: busy)]))
        }
        c.beats = beats
        c.read = Reading(temp: "neutral", note: "A general arc from the built-in library, chosen to fit what you've noted about her. With a Claude key the screenplay is written around your actual chat.")
        c.nextMove = "Go one beat at a time. Skip any that don't feel like you."
        return c
    }

    static func more<G: RandomNumberGenerator>(_ lib: Library, match: Match, using rng: inout G) -> Coach {
        var c = Coach()
        c.kind = CoachTask.more.rawValue
        c.offline = true
        let skip = usedIDs(match)
        var beats = threads(lib, for: match, count: 4, skip: skip, using: &rng).map { $0.beat(act: "Fresh thread") }
        if let g = lib.games.filter({ !skip.contains($0.id) }).shuffled(using: &rng).first, let first = g.lines.first {
            beats.append(Beat(id: g.id, act: "Play", title: g.title, say: first, why: g.how,
                              branches: g.lines.dropFirst().prefix(3).map { Branch(ifShe: "Next", then: $0) }))
        }
        c.beats = beats
        c.nextMove = "There's always another thread. When the chat is flowing, look at Make a plan in Topics."
        return c
    }

    /// The way back in for a situation he described, from the built-in playbooks.
    static func situation(_ lib: Library, text: String, match: Match) -> Coach {
        var c = Coach()
        c.kind = CoachTask.situation.rawValue
        c.offline = true
        guard let r = Matcher.restart(lib.restarts, for: text) else { return c }
        // Saying which playbook was picked lets him judge whether it fits what he described.
        c.read = Reading(temp: r.temp, note: r.keywords.isEmpty ? r.read : "Closest match: \(r.title.lowercased()). \(r.read)")
        c.replies = r.lines.enumerated().map { ReplyOption(tone: "Option \($0.offset + 1)", text: fill($0.element, name: match.name), why: "") }
        c.beats = r.beats.map { $0.beat(act: "Once she answers") }
        c.nextMove = r.advice
        c.avoid = r.avoid
        return c
    }

    /// "0 to 3 min", from where a phase starts and how much of the conversation it takes.
    static func span(from start: Double, share: Double, minutes: Int) -> String {
        let a = Int((start * Double(minutes)).rounded()), b = Int(((start + share) * Double(minutes)).rounded())
        return "\(a) to \(max(b, a + 1)) min"
    }

    /// A script for a live conversation of about `minutes`, from the built-in flows and the topic decks that fit her.
    static func flow<G: RandomNumberGenerator>(_ lib: Library, text: String, match: Match, minutes: Int, using rng: inout G) -> Coach {
        var c = Coach()
        c.kind = CoachTask.flow.rawValue
        c.offline = true
        guard let plan = Matcher.flow(lib.flows, for: text) else { return c }
        c.read = Reading(temp: "warm", note: plan.mindset)
        c.nextMove = plan.open
        c.avoid = plan.avoid
        c.replies = plan.before.map { ReplyOption(tone: "Before", text: fill($0, name: match.name), why: "") }
        let scale = Double(max(10, minutes)) / 30
        var taken = Set<String>()
        var beats: [Beat] = []
        var start = 0.0
        func named(_ t: LibThread, _ act: String) -> Beat {
            var b = t.beat(act: act)
            b.say = fill(b.say, name: match.name)
            b.branches = b.branches.map { Branch(ifShe: $0.ifShe, then: fill($0.then, name: match.name)) }
            return b
        }
        for phase in plan.phases {
            let act = "\(phase.name) · \(span(from: start, share: phase.share, minutes: minutes))"
            start += phase.share
            for t in phase.beats { beats.append(named(t, act)) }
            if phase.threads > 0 {
                let ids: Set<String>
                switch phase.decks {
                case "deep": ids = ["deeper", "feel"]
                case "whatif": ids = ["whatif", "opinions", "guess"]
                default: ids = Set(lib.decks.map { $0.id }).subtracting(["deeper", "feel"])
                }
                let n = max(1, Int((Double(phase.threads) * scale).rounded()))
                for t in threads(lib, for: match, count: n, skip: taken, from: ids, using: &rng) {
                    taken.insert(t.id)
                    beats.append(named(t, act))
                }
            }
        }
        beats.append(named(plan.quiet, "If it goes quiet · any time"))
        c.beats = beats
        return c
    }

    static func answer<G: RandomNumberGenerator>(_ task: CoachTask, lib: Library, match: Match, situation text: String = "",
                                                 minutes: Int = 30, using rng: inout G) -> Coach {
        switch task {
        case .flow: return flow(lib, text: text, match: match, minutes: minutes, using: &rng)
        case .situation: return situation(lib, text: text, match: match)
        case .opener, .inbox: return opener(lib, match: match, using: &rng)
        case .reply: return match.messages.isEmpty ? opener(lib, match: match, using: &rng) : reply(lib, match: match, using: &rng)
        case .screenplay: return screenplay(lib, match: match, using: &rng)
        case .more: return more(lib, match: match, using: &rng)
        }
    }
}

/// A repeatable random source for the tests.
struct SeededRandom: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        state = state &+ 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

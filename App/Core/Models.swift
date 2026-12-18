import Foundation

extension KeyedDecodingContainer {
    /// A value, or the fallback when the key is missing or holds something else. Saved files from an older or newer
    /// version of the app must still open.
    func val<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        (try? decodeIfPresent(T.self, forKey: key)) ?? fallback
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

func newID() -> String { UUID().uuidString }

/// What the user says about himself. Lines are only ever built from this, never invented.
struct Me: Codable, Equatable {
    var name = ""
    var age = ""
    var city = ""
    var work = ""
    var interests = ""
    var stories = ""
    var style = "Warm"
    var lookingFor = ""
    var avoid = ""

    static let styles = ["Warm", "Playful", "Dry wit", "Nerdy", "Chill"]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = c.val(.name, "")
        age = c.val(.age, "")
        city = c.val(.city, "")
        work = c.val(.work, "")
        interests = c.val(.interests, "")
        stories = c.val(.stories, "")
        style = c.val(.style, "Warm")
        lookingFor = c.val(.lookingFor, "")
        avoid = c.val(.avoid, "")
    }

    var isEmpty: Bool {
        [name, age, city, work, interests, stories, lookingFor].allSatisfy { $0.trimmed.isEmpty }
    }

    /// How many of the fields that shape the writing are filled in (out of 6).
    var filled: Int {
        [name, city, work, interests, stories, lookingFor].filter { !$0.trimmed.isEmpty }.count
    }

    /// The lines sent to the writer.
    func brief() -> String {
        var out: [String] = []
        func add(_ label: String, _ value: String) {
            let v = value.trimmed
            if !v.isEmpty { out.append("\(label): \(v)") }
        }
        add("Name", name)
        add("Age", age)
        add("City", city)
        add("Work", work)
        add("Interests", interests)
        add("Stories and things he can talk about", stories)
        add("How he likes to sound", style)
        add("What he is looking for", lookingFor)
        add("Topics he would rather avoid", avoid)
        return out.joined(separator: "\n")
    }
}

struct Msg: Codable, Identifiable, Equatable {
    var id: String = newID()
    var mine: Bool
    var text: String
    var at: Date = Date()
}

/// "If she says this, say that."
struct Branch: Codable, Equatable, Hashable {
    var ifShe: String
    var then: String

    enum CodingKeys: String, CodingKey {
        case ifShe = "if"
        case then
    }
}

/// One step of a screenplay, or one thread of the built-in library: a line to send and where it can go.
struct Beat: Codable, Identifiable, Equatable {
    var id: String = newID()
    var act = ""
    var title = ""
    var say = ""
    var why = ""
    var branches: [Branch] = []
    /// Library threads: what he might offer about himself.
    var share = ""
    var used = false

    init(id: String = newID(), act: String = "", title: String = "", say: String, why: String = "",
         branches: [Branch] = [], share: String = "", used: Bool = false) {
        self.id = id
        self.act = act
        self.title = title
        self.say = say
        self.why = why
        self.branches = branches
        self.share = share
        self.used = used
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.val(.id, newID())
        act = c.val(.act, "")
        title = c.val(.title, "")
        say = c.val(.say, "")
        why = c.val(.why, "")
        branches = c.val(.branches, [])
        share = c.val(.share, "")
        used = c.val(.used, false)
    }
}

struct ReplyOption: Codable, Identifiable, Equatable {
    var id: String = newID()
    var tone = ""
    var text = ""
    var why = ""
    var used = false

    init(id: String = newID(), tone: String = "", text: String, why: String = "", used: Bool = false) {
        self.id = id
        self.tone = tone
        self.text = text
        self.why = why
        self.used = used
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.val(.id, newID())
        tone = c.val(.tone, "")
        text = c.val(.text, "")
        why = c.val(.why, "")
        used = c.val(.used, false)
    }
}

struct Source: Codable, Equatable, Hashable {
    var title: String
    var url: String
}

/// How the conversation is going: "warm", "neutral" or "cool", and a sentence or two.
struct Reading: Codable, Equatable {
    var temp: String
    var note: String
}

/// One answer from the coach, kept with the match.
struct Coach: Codable, Equatable {
    var kind = "reply"
    var read: Reading?
    var replies: [ReplyOption] = []
    var beats: [Beat] = []
    var nextMove = ""
    /// What not to do here.
    var avoid = ""
    var sources: [Source] = []
    var at = Date()
    var offline = false
    var cost = 0.0

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = c.val(.kind, "reply")
        read = try? c.decodeIfPresent(Reading.self, forKey: .read)
        replies = c.val(.replies, [])
        beats = c.val(.beats, [])
        nextMove = c.val(.nextMove, "")
        avoid = c.val(.avoid, "")
        sources = c.val(.sources, [])
        at = c.val(.at, Date())
        offline = c.val(.offline, false)
        cost = c.val(.cost, 0.0)
    }
}

struct Match: Codable, Identifiable, Equatable {
    var id: String = newID()
    var name = ""
    var app = "Hinge"
    /// What her profile says, in the user's or the reader's words.
    var profile = ""
    /// Things learnt along the way, for callbacks.
    var facts: [String] = []
    var messages: [Msg] = []
    /// The latest "what do I say" answer.
    var replies: Coach?
    /// The screenplay; "more threads" adds beats to it.
    var screenplay: Coach?
    var created = Date()
    var updated = Date()

    static let apps = ["Hinge", "Bumble", "Tinder", "Other"]

    init(name: String = "", app: String = "Hinge", profile: String = "") {
        self.name = name
        self.app = app
        self.profile = profile
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.val(.id, newID())
        name = c.val(.name, "")
        app = c.val(.app, "Hinge")
        profile = c.val(.profile, "")
        facts = c.val(.facts, [])
        messages = c.val(.messages, [])
        replies = try? c.decodeIfPresent(Coach.self, forKey: .replies)
        screenplay = try? c.decodeIfPresent(Coach.self, forKey: .screenplay)
        created = c.val(.created, Date())
        updated = c.val(.updated, Date())
    }

    var displayName: String { name.trimmed.isEmpty ? "New match" : name.trimmed }
    var herLast: Msg? { messages.last { !$0.mine } }
    var sheSpokeLast: Bool { messages.last.map { !$0.mine } ?? false }

    /// Everything known about her as one text, for matching library topics.
    var haystack: String {
        ([profile] + facts + messages.suffix(12).filter { !$0.mine }.map { $0.text }).joined(separator: "\n")
    }

    /// Lines of his that are already in the chat or were marked as used.
    var usedLines: [String] {
        var out = messages.filter { $0.mine }.map { $0.text }
        out += (replies?.replies ?? []).filter { $0.used }.map { $0.text }
        out += (screenplay?.beats ?? []).filter { $0.used }.map { $0.say }
        return out
    }
}

/// "Here is what happened": a situation he described, and the way back into the conversation written for it.
struct Situation: Codable, Identifiable, Equatable {
    var id: String = newID()
    var text = ""
    /// The saved chat it is about, if he chose one.
    var matchID: String?
    var coach: Coach?
    var at = Date()
    /// "situation" (a chat to restart) or "flow" (a live conversation to script).
    var kind = CoachTask.situation.rawValue
    /// For a flow: how long the conversation should be able to run.
    var minutes = 30

    init(text: String, matchID: String? = nil, kind: CoachTask = .situation, minutes: Int = 30) {
        self.text = text
        self.matchID = matchID
        self.kind = kind.rawValue
        self.minutes = minutes
    }

    var isFlow: Bool { kind == CoachTask.flow.rawValue }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.val(.id, newID())
        text = c.val(.text, "")
        matchID = try? c.decodeIfPresent(String.self, forKey: .matchID)
        coach = try? c.decodeIfPresent(Coach.self, forKey: .coach)
        at = c.val(.at, Date())
        kind = c.val(.kind, CoachTask.situation.rawValue)
        minutes = c.val(.minutes, 30)
    }

    /// The first line of what he wrote, for lists.
    var title: String {
        let first = text.trimmed.split(separator: "\n").first.map(String.init) ?? ""
        return first.isEmpty ? "A situation" : first
    }
}

struct AppState: Codable, Equatable {
    var version = 1
    var me = Me()
    var matches: [Match] = []
    /// Ids of library threads marked as favourites.
    var favourites: [String] = []
    /// Situations he described, newest first.
    var situations: [Situation] = []
    /// Estimated spend on the Claude API, by month ("2026-11").
    var spend: [String: Double] = [:]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = c.val(.version, 1)
        me = c.val(.me, Me())
        matches = c.val(.matches, [])
        favourites = c.val(.favourites, [])
        situations = c.val(.situations, [])
        spend = c.val(.spend, [:])
    }
}

/// What the coach is asked to do.
enum CoachTask: String {
    case opener, reply, screenplay, more, inbox, situation, flow

    /// Tasks that start from a situation he describes (not from a chat he logged).
    var isSituation: Bool { self == .situation || self == .flow }

    var label: String {
        switch self {
        case .opener: return "opener"
        case .reply: return "reply"
        case .screenplay: return "screenplay"
        case .more: return "more threads"
        case .inbox: return "screenshot"
        case .situation: return "restart"
        case .flow: return "conversation flow"
        }
    }
}

/// Fits messages read from a screenshot into the chat already logged. A screenshot shows a window of the chat that
/// may overlap what is there, and a line he sent may differ a little from the suggestion he copied.
enum Transcript {
    static func normalize(_ s: String) -> String {
        let lowered = s.lowercased().replacingOccurrences(of: "’", with: "'")
        var out = ""
        var lastSpace = true
        for ch in lowered.unicodeScalars {
            if CharacterSet.alphanumerics.contains(ch) {
                out.unicodeScalars.append(ch)
                lastSpace = false
            } else if !lastSpace {
                out.append(" ")
                lastSpace = true
            }
        }
        return out.trimmed
    }

    static func similar(_ a: String, _ b: String) -> Bool {
        let x = normalize(a), y = normalize(b)
        if x == y { return true }
        if x.isEmpty || y.isEmpty { return false }
        let short = x.count < y.count ? x : y, long = x.count < y.count ? y : x
        if short.count >= 14, long.contains(short) { return true }       // a bubble cut off by the screenshot's edge
        let wx = Set(x.split(separator: " ")), wy = Set(y.split(separator: " "))
        guard wx.count >= 4, wy.count >= 4 else { return false }
        let both = wx.intersection(wy).count
        return Double(both) / Double(wx.union(wy).count) >= 0.75
    }

    static func merge(_ existing: [Msg], with incoming: [(mine: Bool, text: String)], now: Date = Date()) -> [Msg] {
        let fresh = incoming.filter { !$0.text.trimmed.isEmpty }
        guard !fresh.isEmpty else { return existing }
        var out = existing
        // Where each read message already sits in the log (looking only forwards, so the order is kept).
        var found: [Int?] = Array(repeating: nil, count: fresh.count)
        var from = max(0, out.count - 80)
        for (k, m) in fresh.enumerated() {
            guard from < out.count else { break }
            if let i = out[from...].firstIndex(where: { similar($0.text, m.text) }) {
                found[k] = i
                from = i + 1
            }
        }
        // Backwards, so that a new message lands just before the next one that was already there.
        var insertAt = out.count
        for k in stride(from: fresh.count - 1, through: 0, by: -1) {
            let m = fresh[k]
            if let i = found[k] {
                out[i].text = m.text.trimmed          // the screenshot shows what was really sent
                insertAt = i
            } else {
                let at = insertAt < out.count ? out[insertAt].at.addingTimeInterval(-1) : now
                out.insert(Msg(mine: m.mine, text: m.text.trimmed, at: at), at: insertAt)
            }
        }
        return out
    }
}

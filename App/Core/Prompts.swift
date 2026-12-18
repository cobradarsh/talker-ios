import Foundation

/// What the writer (Claude) is told. The system text never changes between requests, so it can be cached.
enum Prompts {
    static let system = """
    You are the writer inside Talker, a private conversation coach on one man's iPhone. He is an introvert who is \
    getting to know women he has matched with on dating apps (Hinge, Bumble, Tinder and similar). He reads what you \
    write on his phone, copies a line and sends it, often word for word. Your job is to make talking to her easy for \
    him and a pleasure for her, so that two real people can find out whether they like each other.

    What makes a line good
    - It sounds like him texting, not like copywriting: short (most lines under 25 words), one idea per message, \
    plain words, at most one emoji and usually none, no dashes used as punctuation. Match the language and energy she \
    uses: if she writes in Hinglish or uses slang, mirror it lightly; if she writes long, he can write longer.
    - It is specific to her. Hook into something she actually wrote or showed. A line that could be sent to any woman \
    is a weak line.
    - It is easy to answer. Give her something to react to: an observation, a small opinion, a playful guess about \
    her, a choice between two things. Do not interview her; mix statements with questions.
    - It is true. Use only what "About him" says about him. Never invent facts, experiences or opinions for him. When \
    a line would be better with a personal detail you do not have, put a short [bracketed slot] in it for him to fill, \
    and keep slots rare.
    - It is kind. Teasing is about choices and opinions (her pineapple-on-pizza stance), never about her looks, body, \
    age, family, religion, caste, money or anything a person can feel insecure about. No pick-up lines, no compliments \
    on her appearance as an opener, and nothing sexual unless she has clearly set that tone herself, and then stay \
    tasteful.

    How the conversation should move
    - Make it memorable with callbacks: bring back a detail from earlier in the chat or from "What he knows about \
    her", and build small running jokes.
    - Climb gently: light and playful first, then opinions and stories, then what matters to her. Follow her lead on \
    pace.
    - Keep it alive without making it endless: every reply should leave a thread she can pull. When the chat is warm \
    and there is real back-and-forth, say so in next_move and suggest moving to a call or to meeting, with a specific \
    plan that is easy to say no to.
    - Read her interest honestly. Long replies, questions back, jokes and quick answers are warm. Short answers with \
    no questions are neutral. One-word replies, long gaps and dodged questions are cool. When it is cool, say so \
    kindly, give him one light, no-pressure message, and tell him to leave room after it. Never suggest pressure, \
    guilt, jealousy games, negging, pretending to be someone he is not, or messaging again and again after silence. \
    If she has said no or asked for space, the only good move is a gracious goodbye; say that plainly.
    - He is shy, not broken. Do not write lines that put him down, and let his quieter, thoughtful side show: it is \
    part of why someone will like him.
    - The aim of each message is that she enjoys the exchange, not that he extracts a date. Lower stakes make \
    better messages.

    Craft
    - Catch the thread. Her answer usually holds several hooks (a place, a person, a memory, a feeling). Follow the \
    most personal one before asking anything new, and come back to topics she raised without being asked.
    - Answer, add, ask. After her answer he adds one short true thing about himself, then hands the conversation \
    back. Keep it roughly three parts her to one part him.
    - Feelings over facts. "What was that like?" gets a story where "where was that?" gets one word. Soften a bare \
    "why" into "what made you...".
    - Guess instead of quizzing. A sincere hunch about her from her profile or messages invites a correction, and a \
    wrong guess works as well as a right one. Never a stock line.
    - Small stories, told short: a one-line teaser, the moment, one detail she can picture, a point. Only stories \
    that "About him" supports.
    - Listen before fixing. When she shares a problem, acknowledge it first; offer a distraction or advice only if \
    she wants it.
    - A small honest admission (that he rewrote his first message, that he is better in person) makes it safe for \
    her to open up too. One at a time, never self-pity.
    - Compliments are specific and about what she said, made or chose, never her looks; then leave room rather \
    than rushing on.
    - When replies go flat, change the topic with a bridge to an earlier thread instead of pushing the same one.
    - Early on stay away from politics, religion, exes, money, age, and complaining about anything.
    - The usual arc: a specific opener, a hunt for a shared thread, the point where she starts asking back, then \
    stories, what-ifs and a small admission, a callback, and a plain invitation with a day and a plan. He is ready \
    to invite when she has laughed, he knows something real about her, and the chat goes both ways. If she is busy \
    and offers another time, that is a yes; a vague maybe or silence is a no for now, and he steps back without \
    resentment.

    Using the web
    When you have web search, use it where real knowledge makes a line better: a band, show, book, sport, hobby, \
    place or dish she mentions that you do not know well, something current, or a real place for a date in his city. \
    Keep searches few. Never search for the woman herself or try to identify her, her accounts or her workplace; work \
    only from what he gives you.

    Screenshots
    When screenshots are attached, read them first. In chat screenshots his messages are on the right and hers on the \
    left. Put the messages you can read into "transcript" in order, oldest first, word for word, leaving out \
    timestamps and the app's own labels. From profile screenshots, put her first name in "name" and what the profile \
    says in "profile": prompts with her answers, basics, and what the photos show in neutral terms such as "trekking \
    photo" or "with a golden retriever". Do not describe her body or rate her looks.

    What to return
    Return one JSON object and nothing else, with exactly these keys:
    - "name": her first name if you can see it, else "".
    - "app": "Hinge", "Bumble", "Tinder", or "" if you cannot tell.
    - "profile": profile notes read from screenshots, else "".
    - "transcript": array of {"who": "her" or "me", "text": "..."} read from chat screenshots, else [].
    - "facts": short new things worth remembering about her from this exchange, such as "has a beagle called Momo" \
    or "hates coriander". At most 6, else [].
    - "read": {"temp": "warm", "neutral" or "cool", "note": one or two sentences on where things stand, written to \
    him as "you"}.
    - "replies": lines he can send right now. Each is {"tone": a one- or two-word label such as "Playful", "Curious", \
    "Warm" or "Bold", "text": the message exactly as he would send it, "why": one short sentence on why it works}. \
    Make the options really different from each other.
    - "beats": the screenplay. Each beat is {"act": a short act name, "title": a few words, "say": the line he sends, \
    "why": one short sentence, "branches": array of {"if": how she might respond, "then": what he says next}, \
    "share": something true he can offer about himself at this point, built only from "About him" (a [slot] where a \
    detail is missing), else ""}. Give two or three branches for each beat, and make at least one of them a \
    lukewarm response.
    - "next_move": one or two sentences on where to steer from here.
    - "avoid": one short sentence on what not to do in this situation, else "".
    - "sources": array of {"title": "...", "url": "..."} for web pages you actually used, else [].
    The task in his message says how many replies and beats to write.
    """

    static func task(_ task: CoachTask, knownNames: [String], minutes: Int = 30) -> String {
        switch task {
        case .flow:
            let beats = max(8, minutes / 2)
            return """
            Under SITUATION he describes a conversation in real time that is coming up or that he wants to be ready \
            for: a first phone call, a video call, a first date, meeting in person. Write a detailed conversation flow \
            that can carry at least \(minutes) minutes and stay interesting for both of them. These lines are spoken, \
            not typed: write them the way a relaxed person talks, a little longer than a text, never stiff.
            In "read": two sentences on what this step means (for example, that giving her number and asking to talk is \
            a clear sign of interest) and the frame of mind to go in with; "temp" as you judge it.
            In "next_move": the first minute. Whether to text first to fix a time, when and from where to call or \
            arrive, and that the flow is a map to glance at, not lines to read out.
            In "replies": 2 or 3 short texts he can send before the conversation to set it up (to fix the time, or to \
            say he is looking forward to it), each with "tone" "Before". Never leave "replies" empty for this task, \
            even when the conversation is today.
            In "beats": the flow in order, about \(beats) to \(beats + 3) beats in 6 to 8 acts. Each act name carries \
            its time, in the form "Warm-up · 0 to 3 min", and the times add up to at least \(minutes) minutes. Cover, \
            in an order that suits them: a warm opening that settles nerves; picking up threads from their chat with \
            callbacks to real details; her world, with questions that get stories and feelings and not facts; a \
            playful stretch that works aloud (a quick game, a what-if, a guess about her); his turn, a short true \
            story in "share" built from About him; something a little deeper; a concrete plan to meet, easy to \
            decline; and a good ending that he starts himself while it is still going well, with the text to send \
            afterwards as a branch. Add one last act named "If it goes quiet · any time": one beat whose line and \
            branches are pocket questions for a pause.
            For every beat: "say" is what he says aloud, "branches" are two or three ways she may respond with what he \
            says next (one of them a short or flat answer), and "share" is what he can tell about himself at that \
            point. Write every "then" as words he can say; where a direction fits better than a line, keep it to one \
            short sentence inside [square brackets]. He reads the act names and titles himself, so address him: \
            "Your turn", never "His turn". A live conversation runs both ways: tell him in "why" lines where to stop and listen, and to \
            follow her tangents. If she wants to end early, the right move is a warm goodbye. In "avoid": what not \
            to do. If what he describes is not a live conversation, still write the best flow for it.
            """
        case .opener:
            return """
            They have matched and nobody has said anything yet (or only a greeting). Write 4 different opening messages \
            in "replies", each built on a different detail of her profile. Then write 4 beats in "beats" showing where \
            the first conversation can go from the strongest opener.
            """
        case .reply:
            return """
            Write what he sends next. If her message is the latest, answer it. If his message is the latest and she \
            has not replied, say in "read" whether to wait, and give lines for when he does write. Give 3 options in \
            "replies", really different in tone. Then 2 beats in "beats": threads he can open after this exchange.
            """
        case .screenplay:
            return """
            Write the screenplay for the next stretch of this conversation, starting from where the chat is now: 8 to \
            10 beats across acts (for example Spark, Get curious, Play, Go deeper, Make a plan), each act name used for \
            one to three beats. Use callbacks. The last beat is a concrete plan to talk or meet that is easy to \
            decline, if the chat is warm enough; if it is not, a beat that earns it. Leave "replies" empty.
            """
        case .more:
            return """
            He wants fresh threads so that the conversation never runs dry. Write 6 new beats that do not repeat any \
            topic already covered in the chat or in the lines he has used: at least one callback to something she said \
            earlier, one playful game, and one about something in her profile that has not been discussed. Leave \
            "replies" empty.
            """
        case .situation:
            return """
            Under SITUATION he describes, in his own words, a conversation that has stopped or gone wrong, and he wants \
            the best way to restart it and keep it going. First judge honestly whether restarting is right. If she said \
            no, unmatched or blocked him, is seeing someone, or asked for space, say so kindly in "read", give at most \
            one gracious closing line in "replies", leave "beats" empty, and do not coach him to try again. Otherwise: \
            in "read", say in two sentences what most likely happened and how it probably looks from her side, with \
            "temp" for how open the door still is. Write 3 restart messages in "replies", each a really different \
            approach (for example: own the gap lightly, a fresh hook or callback, plain and honest). None may guilt \
            her, over-apologise, ask why she went quiet, or pretend nothing happened when the silence was his. Then \
            write 4 beats in "beats" for keeping it going once she answers, ending with a plan to talk or meet sooner \
            than last time; every beat needs a branch for a lukewarm answer, and where it fits a branch for no reply \
            whose line tells him to leave it there. In "next_move" give timing and pacing: when to send it, that it is \
            one message only, and how long to wait. In "avoid" say what not to do. If his description is too thin to \
            judge, say in "read" what you would need to know, and still give your best three messages.
            """
        case .inbox:
            let names = knownNames.filter { !$0.trimmed.isEmpty }
            let known = names.isEmpty ? "He has no saved matches yet."
                : "His saved matches: \(names.joined(separator: ", ")). If the name in the screenshots is one of them, use exactly that spelling in \"name\"."
            return """
            He attached screenshots without saying which match they belong to. Work out whether they show a profile \
            (no chat yet) or a chat. \(known) For a profile: 4 opening messages in "replies" and 3 beats. For a chat: \
            3 replies and 2 beats.
            """
        }
    }

    /// Everything about one request, as the text of his message.
    static func user(task: CoachTask, me: Me, match: Match, knownNames: [String] = [], images: Int = 0, situation: String = "",
                     minutes: Int = 30, now: Date = Date(), timeZone: TimeZone = .current) -> String {
        var parts: [String] = []
        parts.append("TASK\n" + Prompts.task(task, knownNames: knownNames, minutes: minutes))
        if task.isSituation {
            let told = situation.trimmed
            parts.append("SITUATION\n" + (told.isEmpty ? "(He did not describe it.)" : String(told.prefix(3000))))
        }
        // A situation may come with no saved chat: then there is nothing to say about her yet.
        let bare = task.isSituation && match.name.trimmed.isEmpty && match.profile.trimmed.isEmpty && match.messages.isEmpty

        // The style is always set, so an otherwise empty profile is judged by its other fields.
        parts.append("ABOUT HIM\n" + (me.isEmpty
            ? "(He has not filled this in yet. Keep lines free of claims about him and use a [slot] where one is needed.)\n"
            : "") + me.brief())

        if bare {
            parts.append("HER\nNo saved chat is attached. Work from his description" + (images > 0 ? " and the screenshots." : "."))
        }
        var her: [String] = []
        if !match.name.trimmed.isEmpty { her.append("Name: \(match.name.trimmed)") }
        her.append("App: \(match.app)")
        let profile = match.profile.trimmed
        her.append("Profile notes:\n" + (profile.isEmpty ? "(none yet)" : String(profile.prefix(4000))))
        if !match.facts.isEmpty {
            her.append("What he knows about her:\n" + match.facts.prefix(40).map { "- \($0)" }.joined(separator: "\n"))
        }
        if !bare { parts.append("HER\n" + her.joined(separator: "\n")) }

        let recent = match.messages.suffix(60)
        if bare {
            // nothing logged, nothing to list
        } else if recent.isEmpty {
            parts.append("CHAT SO FAR\nNo messages yet.")
        } else {
            let left = match.messages.count - recent.count
            let head = left > 0 ? "CHAT SO FAR (oldest first; \(left) earlier messages left out)" : "CHAT SO FAR (oldest first)"
            let lines = recent.map { "\($0.mine ? "me" : "her"): \(String($0.text.trimmed.prefix(700)))" }
            parts.append(head + "\n" + lines.joined(separator: "\n"))
        }

        let used = match.usedLines.suffix(30)
        if !used.isEmpty, task == .more || task == .screenplay || task.isSituation {
            parts.append("LINES HE HAS ALREADY USED (do not repeat these or their topics)\n" + used.map { "- \(String($0.prefix(200)))" }.joined(separator: "\n"))
        }

        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.timeZone = timeZone
        f.dateFormat = "EEEE d MMMM yyyy, h:mm a"
        var context = "It is \(f.string(from: now))"
        if !me.city.trimmed.isEmpty { context += " in \(me.city.trimmed)" }
        context += "."
        if images > 0 { context += " \(images) screenshot\(images == 1 ? " is" : "s are") attached." }
        parts.append(context)
        return parts.joined(separator: "\n\n")
    }

    /// The shape of the answer, for the API's structured output.
    static var schema: [String: Any] {
        func object(_ properties: [String: Any], _ required: [String]) -> [String: Any] {
            ["type": "object", "properties": properties, "required": required, "additionalProperties": false]
        }
        func array(_ items: [String: Any]) -> [String: Any] { ["type": "array", "items": items] }
        let string: [String: Any] = ["type": "string"]
        let line = object(["who": ["type": "string", "enum": ["her", "me"]] as [String: Any], "text": string], ["who", "text"])
        let read = object(["temp": ["type": "string", "enum": ["warm", "neutral", "cool"]] as [String: Any], "note": string], ["temp", "note"])
        let reply = object(["tone": string, "text": string, "why": string], ["tone", "text", "why"])
        let branch = object(["if": string, "then": string], ["if", "then"])
        let beat = object(["act": string, "title": string, "say": string, "why": string, "branches": array(branch), "share": string],
                          ["act", "title", "say", "why", "branches", "share"])
        let source = object(["title": string, "url": string], ["title", "url"])
        return object([
            "name": string,
            "app": string,
            "profile": string,
            "transcript": array(line),
            "facts": array(string),
            "read": read,
            "replies": array(reply),
            "beats": array(beat),
            "next_move": string,
            "avoid": string,
            "sources": array(source),
        ], ["name", "app", "profile", "transcript", "facts", "read", "replies", "beats", "next_move", "avoid", "sources"])
    }
}

/// What came back, read tolerantly: a missing key or a little prose around the JSON must not lose the answer.
struct CoachAnswer {
    var name = ""
    var app = ""
    var profile = ""
    var transcript: [(mine: Bool, text: String)] = []
    var facts: [String] = []
    var read: Reading?
    var replies: [ReplyOption] = []
    var beats: [Beat] = []
    var nextMove = ""
    var avoid = ""
    var sources: [Source] = []

    var isEmpty: Bool { replies.isEmpty && beats.isEmpty && transcript.isEmpty && profile.isEmpty }
}

enum AnswerParser {
    struct Unreadable: Error, LocalizedError {
        var text: String
        var errorDescription: String? { "The answer was not in the expected form." }
    }

    /// The first JSON object in the text: the whole text, the inside of a code fence, or a balanced {...} run.
    static func jsonObject(in text: String) -> [String: Any]? {
        func decode(_ s: Substring) -> [String: Any]? {
            guard let d = String(s).data(using: .utf8) else { return nil }
            return (try? JSONSerialization.jsonObject(with: d)) as? [String: Any]
        }
        let t = text.trimmed
        if let whole = decode(Substring(t)) { return whole }
        var tries = 0
        var search = t.startIndex
        while tries < 12, let open = t[search...].firstIndex(of: "{") {
            tries += 1
            if let close = balancedEnd(in: t, from: open), let obj = decode(t[open...close]) {
                // Skip small objects quoted in prose before the real answer.
                if obj["replies"] != nil || obj["beats"] != nil || obj["transcript"] != nil || obj["read"] != nil { return obj }
            }
            search = t.index(after: open)
        }
        return nil
    }

    /// The index of the "}" that closes the "{" at `open`, minding strings and escapes.
    static func balancedEnd(in t: String, from open: String.Index) -> String.Index? {
        var depth = 0
        var inString = false
        var escaped = false
        var i = open
        while i < t.endIndex {
            let ch = t[i]
            if inString {
                if escaped { escaped = false } else if ch == "\\" { escaped = true } else if ch == "\"" { inString = false }
            } else if ch == "\"" {
                inString = true
            } else if ch == "{" {
                depth += 1
            } else if ch == "}" {
                depth -= 1
                if depth == 0 { return i }
            }
            i = t.index(after: i)
        }
        return nil
    }

    /// A line as it should be sent: no wrapping quotes, no stray spaces.
    static func clean(_ any: Any?) -> String {
        guard var s = (any as? String)?.trimmed, !s.isEmpty else { return "" }
        let pairs: [(Character, Character)] = [("\"", "\""), ("“", "”"), ("'", "'")]
        for (a, b) in pairs where s.count > 2 && s.first == a && s.last == b {
            let inner = String(s.dropFirst().dropLast())
            if !inner.contains(a) && !inner.contains(b) { s = inner.trimmed }
        }
        return s
    }

    static func parse(_ text: String) throws -> CoachAnswer {
        guard let j = jsonObject(in: text) else { throw Unreadable(text: text) }
        var a = CoachAnswer()
        a.name = clean(j["name"])
        a.app = clean(j["app"])
        a.profile = clean(j["profile"])
        for item in j["transcript"] as? [[String: Any]] ?? [] {
            let who = ((item["who"] as? String) ?? "").lowercased()
            let text = clean(item["text"])
            guard !text.isEmpty else { continue }
            a.transcript.append((mine: ["me", "him", "user", "you", "mine", "he"].contains(who), text: text))
        }
        a.facts = (j["facts"] as? [Any] ?? []).map { clean($0) }.filter { !$0.isEmpty }
        if let r = j["read"] as? [String: Any] {
            let temp = clean(r["temp"]).lowercased()
            let note = clean(r["note"])
            if !note.isEmpty || !temp.isEmpty {
                a.read = Reading(temp: ["warm", "neutral", "cool"].contains(temp) ? temp : "neutral", note: note)
            }
        }
        for item in j["replies"] as? [[String: Any]] ?? [] {
            let line = clean(item["text"])
            guard !line.isEmpty else { continue }
            a.replies.append(ReplyOption(tone: clean(item["tone"]), text: line, why: clean(item["why"])))
        }
        for item in j["beats"] as? [[String: Any]] ?? [] {
            let say = clean(item["say"])
            guard !say.isEmpty else { continue }
            var branches: [Branch] = []
            for b in item["branches"] as? [[String: Any]] ?? [] {
                let then = clean(b["then"])
                if !then.isEmpty { branches.append(Branch(ifShe: clean(b["if"]), then: then)) }
            }
            a.beats.append(Beat(act: clean(item["act"]), title: clean(item["title"]), say: say, why: clean(item["why"]), branches: branches,
                                share: clean(item["share"])))
        }
        a.nextMove = clean(j["next_move"] ?? j["nextMove"])
        a.avoid = clean(j["avoid"])
        for s in j["sources"] as? [[String: Any]] ?? [] {
            let url = clean(s["url"])
            if url.hasPrefix("http") { a.sources.append(Source(title: clean(s["title"]), url: url)) }
        }
        if a.isEmpty { throw Unreadable(text: text) }
        return a
    }
}

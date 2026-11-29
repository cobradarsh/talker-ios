import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Checks of the app's Foundation-only core. Run by tests/run.sh:
//   coretests <library.json> [http://127.0.0.1:<port> of tests/mock_api.py]

var checks = 0
var failures = 0

func check(_ ok: Bool, _ what: String, line: UInt = #line) {
    checks += 1
    if !ok {
        failures += 1
        print("FAIL (line \(line)): \(what)")
    }
}

func sampleMatch() -> Match {
    var m = Match(name: "Ananya", app: "Hinge", profile: "My simple pleasures: filter coffee, Sunday crosswords, my beagle Momo. Trekking in Spiti.")
    m.facts = ["Has a beagle called Momo"]
    m.messages = [
        Msg(mine: true, text: "I need to know everything about Momo."),
        Msg(mine: false, text: "Haha he's 4 and named after my favourite food"),
    ]
    return m
}

func testModels() {
    // A file from an older or newer version (missing and unknown keys) still opens.
    let old = #"{"matches":[{"name":"Riya","messages":[{"id":"1","mine":false,"text":"hey","at":0}],"future":1}],"me":{"name":"A","extra":true}}"#
    let state = try? JSONDecoder().decode(AppState.self, from: Data(old.utf8))
    check(state != nil, "tolerant decode")
    check(state?.matches.first?.name == "Riya" && state?.matches.first?.app == "Hinge", "defaults filled in")
    check(state?.matches.first?.messages.count == 1, "messages kept")
    check(state?.me.style == "Warm", "me defaults")

    var s = AppState()
    s.me.name = "Arjun"
    var m = sampleMatch()
    var c = Coach()
    c.replies = [ReplyOption(tone: "Playful", text: "hi", why: "because")]
    c.beats = [Beat(act: "Spark", title: "t", say: "s", why: "w", branches: [Branch(ifShe: "yes", then: "great")])]
    c.read = Reading(temp: "warm", note: "n")
    m.replies = c
    s.matches = [m]
    let data = try? JSONEncoder().encode(s)
    let back = data.flatMap { try? JSONDecoder().decode(AppState.self, from: $0) }
    check(back == s, "state round trip")
    let json = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
    check(json.contains("\"if\":\"yes\""), "branches are saved with the key \"if\"")

    check(m.sheSpokeLast, "she spoke last")
    check(m.herLast?.text.contains("favourite food") == true, "her last message")
    check(Me().isEmpty && Me().brief().contains("How he likes to sound"), "empty profile still states the style")
    check(m.usedLines == ["I need to know everything about Momo."], "used lines are his messages")
}

func testTranscript() {
    let n = Transcript.normalize("  Haha, he's 4 — named after my FAVOURITE food!! ")
    check(n == "haha he s 4 named after my favourite food", "normalize: \(n)")
    check(Transcript.similar("Did Momo pick you?", "did momo pick you"), "same text, different punctuation")
    check(!Transcript.similar("haha", "hahaha"), "short messages must be equal")
    check(Transcript.similar("I plan trips with a spreadsheet. Colour-coded. Is this where it ends", "I plan trips with a spreadsheet. Colour-coded. Is this where it ends for us?"), "a bubble cut off")
    check(!Transcript.similar("What's your comfort show?", "What's your comfort food?"), "different questions stay different")

    let t0 = Date(timeIntervalSince1970: 1000)
    let existing = [
        Msg(id: "a", mine: true, text: "First one", at: t0),
        Msg(id: "b", mine: false, text: "Second one here", at: t0.addingTimeInterval(10)),
        Msg(id: "c", mine: true, text: "Third message from me", at: t0.addingTimeInterval(20)),
    ]
    // A screenshot that overlaps the end and adds two new messages.
    var merged = Transcript.merge(existing, with: [(false, "Second one here"), (true, "Third message, from me!"), (false, "A new reply"), (true, "And mine")])
    check(merged.map { $0.id }.prefix(3) == ["a", "b", "c"], "existing messages stay")
    check(merged.count == 5, "two new messages added, got \(merged.count)")
    check(merged[2].text == "Third message, from me!", "the screenshot's wording wins")
    check(merged[3].text == "A new reply" && !merged[3].mine && merged[4].mine, "new ones in order with sides")
    // The same screenshot again changes nothing.
    let again = Transcript.merge(merged, with: [(false, "Second one here"), (true, "Third message, from me!"), (false, "A new reply"), (true, "And mine")])
    check(again.map { $0.text } == merged.map { $0.text }, "reading the same screenshot twice adds nothing")
    // An older message that was never logged lands before the one that follows it.
    merged = Transcript.merge(existing, with: [(false, "Something earlier that was missing"), (false, "Second one here")])
    check(merged.map { $0.text } == ["First one", "Something earlier that was missing", "Second one here", "Third message from me"], "older message placed in order: \(merged.map { $0.text })")
    check(merged[1].at < merged[2].at, "its time is before the next one")
    check(Transcript.merge(existing, with: [(true, "   ")]).count == 3, "blank lines ignored")
    check(Transcript.merge([], with: [(false, "hi"), (true, "hey")]).map { $0.mine } == [false, true], "empty log")
}

func testLibrary(_ lib: Library) {
    check(lib.decks.count >= 12, "decks: \(lib.decks.count)")
    check(lib.allThreads.count >= 70, "threads: \(lib.allThreads.count)")
    let problems = lib.problems()
    check(problems.isEmpty, "library problems: \(problems.prefix(5))")
    check(lib.deck(of: "food-chai-coffee")?.id == "food", "deck of a thread")

    let ranked = Matcher.rank(lib.decks, for: "Loves trekking in Himachal, her beagle Momo and filter coffee")
    let top = ranked.prefix(4).map { $0.deck.id }
    check(top.contains("travel") && top.contains("animals") && top.contains("food"), "ranking finds travel, animals, food: \(top)")
    check(ranked.first.map { $0.score > 0 } == true, "best deck has a score")
    check(Matcher.rank(lib.decks, for: "").allSatisfy { $0.score == 0 }, "nothing matches nothing")
    // Whole-word matching for short keywords: "party" is not "art", "learn" is not "lab".
    let folded = Matcher.fold("I love a good party and I learn fast")
    check(Matcher.score(["art"], in: folded) == 0, "art is not in party")
    check(Matcher.score(["trek"], in: Matcher.fold("went trekking")) > 0, "trek finds trekking")
    check(Matcher.score(["road trip"], in: Matcher.fold("A long road-trip, please")) == 3, "phrases match across punctuation")
    let cues = Matcher.cues(lib.openers, for: "Photos: with a golden retriever puppy; reading a novel")
    check(cues.first?.id == "open-pet" || cues.first?.id == "open-books", "opener cues: \(cues.map { $0.id })")
    check(Matcher.cues(lib.openers, for: "").isEmpty, "no cue for an empty profile")
}

func testOffline(_ lib: Library) {
    var rng = SeededRandom(7)
    var m = sampleMatch()
    m.messages = []
    let opener = OfflineCoach.answer(.opener, lib: lib, match: m, using: &rng)
    check(opener.offline && opener.kind == "opener", "opener kind")
    check(opener.replies.count >= 3 && opener.replies.count <= 4, "opener count: \(opener.replies.count)")
    check(opener.replies.allSatisfy { !$0.text.contains("[name]") }, "her name is filled in")
    check(opener.replies.contains { $0.why.lowercased().contains("dog") || $0.why.lowercased().contains("travel") || $0.why.lowercased().contains("food") }, "an opener fits her profile: \(opener.replies.map { $0.why })")
    check(opener.beats.count == 3, "opener beats")

    var blank = Match(name: "", app: "Bumble", profile: "")
    let blankOpener = OfflineCoach.answer(.opener, lib: lib, match: blank, using: &rng)
    check(blankOpener.replies.count >= 2, "an empty profile still gets openers")
    check(blankOpener.replies.allSatisfy { !$0.text.contains("[name]") }, "no [name] left when the name is unknown: \(blankOpener.replies.map { $0.text })")

    m = sampleMatch()
    m.messages.append(Msg(mine: false, text: "I just got back from a trek in Kasol, the food there was amazing"))
    let reply = OfflineCoach.answer(.reply, lib: lib, match: m, using: &rng)
    check(reply.replies.count >= 3 && reply.replies.count <= 4, "reply count: \(reply.replies.count)")
    check(reply.replies.prefix(2).contains { $0.tone.contains("Trips") || $0.tone.contains("Food") || $0.tone.contains("Outdoors") }, "reply picks her topic: \(reply.replies.map { $0.tone })")
    check(Set(reply.replies.map { $0.text }).count == reply.replies.count, "no repeated reply")

    m.messages.append(Msg(mine: true, text: "Which was the best meal?"))
    m.messages.append(Msg(mine: false, text: "ok"))
    let short = OfflineCoach.answer(.reply, lib: lib, match: m, using: &rng)
    check(short.read?.temp == "cool", "a one-word answer reads as cool")
    check(short.replies.contains { $0.tone == "Go lighter" }, "and gets a lighter line")

    blank.messages = []
    let first = OfflineCoach.answer(.reply, lib: lib, match: blank, using: &rng)
    check(first.kind == "opener", "asking for a reply with no chat gives openers")

    let play = OfflineCoach.answer(.screenplay, lib: lib, match: sampleMatch(), using: &rng)
    check(play.beats.count >= 7, "screenplay length: \(play.beats.count)")
    check(Set(play.beats.map { $0.id }).count == play.beats.count, "no beat twice in a screenplay")
    check(play.beats.last?.act == "Make a plan", "screenplay ends with a plan")
    check(play.beats.contains { $0.act == "Play" } && play.beats.contains { $0.act == "Go deeper" }, "screenplay has play and depth")
    check(play.beats.allSatisfy { !$0.say.isEmpty && $0.branches.count >= 2 }, "every beat has a line and branches")

    var withPlay = sampleMatch()
    withPlay.screenplay = play
    let more = OfflineCoach.answer(.more, lib: lib, match: withPlay, using: &rng)
    let used = Set(play.beats.map { $0.id })
    check(more.beats.count >= 4, "more threads: \(more.beats.count)")
    check(more.beats.allSatisfy { !used.contains($0.id) }, "more threads never repeat the screenplay")

    // Twenty rounds of "more" keep producing threads until the library is used up, and never repeat one.
    var seen = used
    var rounds = 0
    for _ in 0..<20 {
        let next = OfflineCoach.answer(.more, lib: lib, match: withPlay, using: &rng)
        if next.beats.isEmpty { break }
        check(next.beats.allSatisfy { !seen.contains($0.id) }, "round \(rounds) repeats a thread")
        var s = withPlay.screenplay ?? Coach()
        s.beats += next.beats
        withPlay.screenplay = s
        next.beats.forEach { seen.insert($0.id) }
        rounds += 1
    }
    check(rounds >= 10, "the library lasts many rounds: \(rounds)")

    var a = SeededRandom(42), b = SeededRandom(42)
    check(OfflineCoach.answer(.screenplay, lib: lib, match: sampleMatch(), using: &a).beats.map { $0.id }
        == OfflineCoach.answer(.screenplay, lib: lib, match: sampleMatch(), using: &b).beats.map { $0.id }, "same seed, same screenplay")
}

func testPrompts() {
    var me = Me()
    me.name = "Arjun"
    me.city = "Bengaluru"
    me.interests = "filter coffee, sci-fi"
    let m = sampleMatch()
    let now = Date(timeIntervalSince1970: 1_795_000_000)
    let text = Prompts.user(task: .reply, me: me, match: m, images: 2, now: now, timeZone: TimeZone(identifier: "Asia/Kolkata")!)
    for part in ["TASK", "ABOUT HIM", "Name: Arjun", "HER", "Name: Ananya", "App: Hinge", "beagle Momo", "- Has a beagle called Momo",
                 "CHAT SO FAR (oldest first)", "me: I need to know everything about Momo.", "her: Haha he's 4", "in Bengaluru", "2 screenshots are attached"] {
        check(text.contains(part), "the request has \"\(part)\"")
    }
    check(!text.contains("LINES HE HAS ALREADY USED"), "a reply does not list used lines")
    check(Prompts.user(task: .more, me: me, match: m).contains("LINES HE HAS ALREADY USED"), "more threads lists used lines")
    let empty = Prompts.user(task: .opener, me: Me(), match: Match())
    check(empty.contains("He has not filled this in yet") && empty.contains("No messages yet") && empty.contains("(none yet)"), "empty states are spelled out")
    let inbox = Prompts.task(.inbox, knownNames: ["Ananya", "", "Meera"])
    check(inbox.contains("Ananya, Meera"), "inbox lists saved names")
    check(Prompts.task(.inbox, knownNames: []).contains("no saved matches"), "inbox with no matches")

    var long = Match(name: "L")
    for i in 0..<100 { long.messages.append(Msg(mine: i % 2 == 0, text: "message \(i)")) }
    let lt = Prompts.user(task: .reply, me: me, match: long)
    check(lt.contains("40 earlier messages left out") && lt.contains("message 99") && !lt.contains("message 39\n"), "only the last 60 messages are sent")

    // The schema must be what the API accepts for structured output: every object closed, every key required.
    func closed(_ node: Any) -> Bool {
        guard let d = node as? [String: Any] else { return true }
        if d["type"] as? String == "object" {
            guard d["additionalProperties"] as? Bool == false, let props = d["properties"] as? [String: Any],
                  let req = d["required"] as? [String], Set(req) == Set(props.keys) else { return false }
            return props.values.allSatisfy(closed)
        }
        if let items = d["items"] { return closed(items) }
        return true
    }
    check(closed(Prompts.schema), "schema objects are closed and complete")
    check((try? JSONSerialization.data(withJSONObject: Prompts.schema)) != nil, "schema is JSON")
    for key in ["\"transcript\"", "\"replies\"", "\"beats\"", "\"next_move\"", "\"sources\"", "\"read\"", "\"facts\""] {
        check(Prompts.system.contains(key), "the system text explains \(key)")
    }
    check(Prompts.system.contains("Never search for the woman herself"), "the system text keeps searches off her")
    check(Prompts.system.contains("Catch the thread") && Prompts.system.contains("Feelings over facts"), "the system text carries the craft notes")
    check(empty.contains("How he likes to sound: Warm"), "an empty profile still states the style")
}

func testParser() {
    let clean = #"{"name":"Ananya","app":"Hinge","profile":"","transcript":[{"who":"her","text":"hey"},{"who":"me","text":"hi"}],"facts":["x"],"read":{"temp":"warm","note":"good"},"replies":[{"tone":"Playful","text":"\"Quoted line\"","why":"w"}],"beats":[{"act":"A","title":"T","say":"S","why":"W","branches":[{"if":"i","then":"t"},{"if":"j","then":""}]}],"next_move":"go","sources":[{"title":"t","url":"https://e.com"},{"title":"bad","url":"nope"}]}"#
    let a = try? AnswerParser.parse(clean)
    check(a != nil, "clean JSON parses")
    check(a?.transcript.count == 2 && a?.transcript.first?.mine == false && a?.transcript.last?.mine == true, "transcript sides")
    check(a?.replies.first?.text == "Quoted line", "wrapping quotes are removed: \(a?.replies.first?.text ?? "")")
    check(a?.beats.first?.branches.count == 1, "a branch with no line is dropped")
    check(a?.sources.count == 1, "only real links are kept")
    check(a?.read?.temp == "warm" && a?.nextMove == "go", "read and next move")

    let fenced = "Sure! Here you go: {\"note\": 1}\n```json\n" + clean + "\n```\nHope that helps {really}."
    check((try? AnswerParser.parse(fenced))?.replies.count == 1, "JSON inside prose and a code fence")
    let braces = #"{"replies":[{"tone":"x","text":"use {curly} and a \" quote and a } brace","why":""}]}"#
    check((try? AnswerParser.parse("note: " + braces + " end"))?.replies.first?.text.contains("{curly}") == true, "braces and quotes inside strings")
    let partial = #"{"replies":[{"text":"only text"}],"read":{"temp":"hot","note":"n"}}"#
    let p = try? AnswerParser.parse(partial)
    check(p?.replies.first?.text == "only text" && p?.read?.temp == "neutral" && p?.beats.isEmpty == true, "missing keys and an unknown temperature")
    check((try? AnswerParser.parse("I can't help with that.")) == nil, "prose alone is an error")
    check((try? AnswerParser.parse(#"{"replies":[],"beats":[],"transcript":[],"profile":""}"#)) == nil, "an empty answer is an error")
    check(AnswerParser.clean("  “Hello there”  ") == "Hello there", "curly quotes removed")
    check(AnswerParser.clean("She said \"hi\" to me") == "She said \"hi\" to me", "inner quotes kept")
    check(AnswerParser.clean("\"A\" or \"B\"") == "\"A\" or \"B\"", "two quoted words are not unwrapped")
}

func testClient() {
    check(ClaudeKey.clean("  ANTHROPIC_API_KEY=\"sk-ant-api03-abc_DEF-123456789\"\n") == "sk-ant-api03-abc_DEF-123456789", "key cleaned from a paste")
    check(ClaudeKey.clean("sk-ant-api03-abc\ndef-ghijklmnop") == "sk-ant-api03-abcdef-ghijklmnop", "a key broken over two lines")
    check(ClaudeKey.clean("hello") == nil && ClaudeKey.clean("sk-ant-x") == nil, "not a key")
    check(ClaudeKey.kind("sk-ant-api03-x") == "Anthropic API key" && ClaudeKey.kind("sk-ant-oat01-x").contains("will not work"), "key kinds")

    var cfg = ClaudeConfig(key: "sk-ant-test-0000-ok")
    cfg.city = "Mumbai"
    var client = ClaudeClient(config: cfg)
    var shape = client.firstShape(search: true)
    check(shape == ClaudeClient.Shape(fallbacks: true, format: true, search: .dynamic), "first shape for Opus")
    let body = client.body(system: "S", messages: [["role": "user", "content": "x"]], effort: "low", schema: Prompts.schema, shape: shape, container: nil)
    check(body["model"] as? String == "claude-opus-5-5" && body["max_tokens"] as? Int == 16000, "model and max_tokens")
    check(body["fallbacks"] as? String == "default", "fallbacks default")
    check(body["thinking"] == nil && body["temperature"] == nil, "no thinking or sampling parameters")
    let tool = (body["tools"] as? [[String: Any]])?.first
    check(tool?["type"] as? String == "web_search_20260209" && tool?["max_uses"] as? Int == 4, "web search tool")
    check((tool?["user_location"] as? [String: Any])?["city"] as? String == "Mumbai", "search knows his city")
    let out = body["output_config"] as? [String: Any]
    check(out?["effort"] as? String == "low" && (out?["format"] as? [String: Any])?["type"] as? String == "json_schema", "effort and format")

    cfg.model = "claude-haiku-5-5"
    client = ClaudeClient(config: cfg)
    shape = client.firstShape(search: true)
    check(shape == ClaudeClient.Shape(fallbacks: false, format: true, search: .basic), "Haiku: no fallbacks, basic search")
    cfg.webSearch = false
    check(ClaudeClient(config: cfg).firstShape(search: true).search == .none, "search switched off")

    let full = ClaudeClient.Shape(fallbacks: true, format: true, search: .dynamic)
    check(full.next(after: "fallbacks: Extra inputs are not permitted")?.fallbacks == false, "drop fallbacks")
    check(full.next(after: "Unexpected value(s) `server-side-fallback-2026-07-01` for the `anthropic-beta` header")?.fallbacks == false, "drop the beta")
    let noFb = ClaudeClient.Shape(fallbacks: false, format: true, search: .dynamic)
    check(noFb.next(after: "output_config.format: not supported with citations") == ClaudeClient.Shape(fallbacks: false, format: false, search: .dynamic), "drop format")
    let noFmt = ClaudeClient.Shape(fallbacks: false, format: false, search: .dynamic)
    check(noFmt.next(after: "tools.0.type: web_search_20260209 is not supported")?.search == .basic, "older search")
    check(ClaudeClient.Shape(fallbacks: false, format: false, search: .basic).next(after: "web search is not enabled")?.search == ClaudeClient.Search.none, "no search")
    check(ClaudeClient.Shape(fallbacks: false, format: false, search: .none).next(after: "anything about tools") == nil, "nothing left to drop")
    check(full.next(after: "messages: text content blocks must be non-empty") == nil, "an unrelated 400 is not retried")

    let content: [[String: Any]] = [
        ["type": "text", "text": "I'll look. {\"x\":1}"],
        ["type": "server_tool_use", "id": "1", "name": "web_search"],
        ["type": "web_search_tool_result", "tool_use_id": "1", "content": []],
        ["type": "text", "text": "{\"a\":"], ["type": "text", "text": "1}"],
    ]
    check(ClaudeClient.finalText(content) == "{\"a\":1}", "text after the last tool result, joined")
    check(ClaudeClient.finalText([["type": "thinking", "thinking": ""], ["type": "text", "text": "hi"]]) == "hi", "plain answer")
    check(ClaudeClient.finalText([["type": "text", "text": "before"], ["type": "server_tool_use", "id": "1"]]) == "before", "falls back to earlier text")

    check(abs(ClaudeModel.cost(model: "claude-opus-5-5", input: 1_000_000, output: 100_000, searches: 2) - 6.02) < 0.0001, "Opus cost")
    check(abs(ClaudeModel.cost(model: "claude-haiku-5-5", input: 1_000_000, output: 1_000_000, searches: 0) - 0.6) < 0.0001, "Haiku cost")
    check(ClaudeModel.cost(model: "something-else", input: 1_000_000, output: 0, searches: 0) == 4, "unknown model priced as the default")
    check(Coaching.effort(for: .reply) == "low" && Coaching.effort(for: .screenplay) == "medium", "effort by task")
    let blocks = Coaching.content(text: "T", jpegs: [Data([1, 2, 3])])
    check(blocks.count == 2 && blocks[0]["type"] as? String == "image" && blocks[1]["text"] as? String == "T", "screenshots go before the text")
    check(ClaudeError.http(401, "invalid x-api-key").errorDescription?.contains("did not accept the key") == true, "401 explained")
    check(ClaudeError.http(400, "Your credit balance is too low to access the Anthropic API").errorDescription?.contains("out of credit") == true, "credit explained")
}

func client(_ base: String, _ scenario: String, model: String = ClaudeModel.default, workspace: String = "") -> ClaudeClient {
    var cfg = ClaudeConfig(key: "sk-ant-test-0000-" + scenario)
    cfg.base = base
    cfg.model = model
    cfg.city = "Mumbai"
    cfg.workspace = workspace
    var c = ClaudeClient(config: cfg)
    c.pause = { _ in 0 }
    return c
}

func ask(_ c: ClaudeClient, task: CoachTask = .reply, jpegs: [Data] = []) async -> Result<(answer: CoachAnswer, reply: ClaudeReply), Error> {
    do {
        return .success(try await Coaching.ask(c, task: task, me: Me(), match: sampleMatch(), jpegs: jpegs))
    } catch {
        return .failure(error)
    }
}

func testHTTP(_ base: String) async {
    func ok(_ r: Result<(answer: CoachAnswer, reply: ClaudeReply), Error>, _ what: String, line: UInt = #line) -> (answer: CoachAnswer, reply: ClaudeReply)? {
        switch r {
        case .success(let v):
            check(v.answer.replies.count >= 1, what + ": has replies", line: line)
            return v
        case .failure(let e):
            check(false, what + ": \(e)", line: line)
            return nil
        }
    }

    ClaudeClient.useKeyHeader = false
    if let v = ok(await ask(client(base, "ok")), "plain answer") {
        check(v.answer.name == "Ananya" && v.answer.transcript.count == 2 && v.answer.beats.count == 1, "answer read")
        check(v.answer.replies.count == 3 && v.answer.replies[2].text == "He sounds like great company.", "replies cleaned")
        check(v.reply.input == 1200 && v.reply.output == 500, "token counts: \(v.reply.input)/\(v.reply.output)")
        check(v.reply.cost > 0.014 && v.reply.cost < 0.016, "cost: \(v.reply.cost)")
    }
    check(!ClaudeClient.useKeyHeader, "the Authorization header worked")

    // What the request looked like, as the stand-in server saw it.
    func echo(_ c: ClaudeClient, task: CoachTask = .reply, jpegs: [Data] = []) async -> [String: Any] {
        guard let v = ok(await ask(c, task: task, jpegs: jpegs), "echo"), let d = v.answer.replies.first?.text.data(using: .utf8) else { return [:] }
        return ((try? JSONSerialization.jsonObject(with: d)) as? [String: Any]) ?? [:]
    }
    var seen = await echo(client(base, "echo", workspace: "wrkspc_1"), jpegs: [Data([0xFF, 0xD8, 0xFF]), Data([0xFF, 0xD8])])
    check(seen["tool"] as? String == "web_search_20260209" && seen["city"] as? String == "Mumbai", "Opus request: search with city, \(seen)")
    check(seen["fallbacks"] as? String == "default" && seen["effort"] as? String == "low" && seen["format"] as? Bool == true, "Opus request: fallbacks, effort, format")
    check(seen["images"] as? Int == 2 && seen["jpeg"] as? Bool == true && seen["task"] as? Bool == true, "screenshots and the task text were sent")
    check(seen["cache"] as? String == "ephemeral" && seen["workspace"] as? String == "wrkspc_1", "cache mark and workspace header")
    seen = await echo(client(base, "echo", model: "claude-haiku-5-5"), task: .screenplay)
    check(seen["tool"] as? String == "web_search_20250305" && seen["fallbacks"] as? String == "" && seen["effort"] as? String == "medium", "Haiku request: \(seen)")
    check(seen["model"] as? String == "claude-haiku-5-5", "Haiku model id")

    _ = ok(await ask(client(base, "keyheader")), "a key that needs x-api-key")
    check(ClaudeClient.useKeyHeader, "the working way is remembered")
    _ = ok(await ask(client(base, "keyheader")), "and used first the next time")
    ClaudeClient.useKeyHeader = false

    if case .failure(let e) = await ask(client(base, "bad")) {
        check((e as? ClaudeError) == .http(401, "invalid x-api-key"), "a refused key: \(e)")
    } else {
        check(false, "a refused key must fail")
    }
    check(!ClaudeClient.useKeyHeader, "after a key refused both ways, back to the documented header")

    _ = ok(await ask(client(base, "nofallback")), "API without fallbacks")
    _ = ok(await ask(client(base, "noformat")), "API without structured output next to search (prose around the JSON)")
    _ = ok(await ask(client(base, "nosearch")), "organisation without web search")
    if let v = ok(await ask(client(base, "pause")), "a paused turn is handed back") {
        check(v.reply.searches == 2 && v.reply.input == 2400, "usage summed over both parts: \(v.reply.searches) searches, \(v.reply.input) in")
    }
    _ = ok(await ask(client(base, "busy")), "an overloaded server is tried again")
    if let v = ok(await ask(client(base, "search")), "answer after search blocks") {
        check(v.answer.name == "Ananya" && v.reply.searches == 2, "the answer is what follows the search")
    }
    if case .failure(let e) = await ask(client(base, "refuse")) {
        check((e as? ClaudeError) == .refused, "refusal: \(e)")
    } else {
        check(false, "a refusal must fail")
    }

    var gone = ClaudeConfig(key: "sk-ant-test-0000-ok")
    gone.base = "http://127.0.0.1:9"
    if case .failure(let e) = await ask(ClaudeClient(config: gone)) {
        if case .network = (e as? ClaudeError) ?? .refused { check(true, "") } else { check(false, "no server should be a network error: \(e)") }
    } else {
        check(false, "no server must fail")
    }
    if case .failure(let e) = await ask(ClaudeClient(config: ClaudeConfig(key: ""))) {
        check((e as? ClaudeError) == .noKey, "no key: \(e)")
    } else {
        check(false, "no key must fail")
    }

    switch await client(base, "ok").check() {
    case .success: check(true, "")
    case .failure(let e): check(false, "key check: \(e)")
    }
    switch await client(base, "keyheader").check() {
    case .success: check(ClaudeClient.useKeyHeader, "key check finds the header that works")
    case .failure(let e): check(false, "key check with x-api-key: \(e)")
    }
    ClaudeClient.useKeyHeader = false
    switch await client(base, "bad").check() {
    case .success: check(false, "a bad key must not pass the check")
    case .failure(let e): check(e == .http(401, "invalid x-api-key") && !ClaudeClient.useKeyHeader, "bad key check: \(e)")
    }
}

@main
struct CoreTests {
    static func main() async {
        let args = CommandLine.arguments
        guard args.count > 1 else {
            print("usage: coretests <library.json> [mock api base]")
            exit(2)
        }
        let lib = Library.load(from: URL(fileURLWithPath: args[1]))
        testModels()
        testTranscript()
        testLibrary(lib)
        testOffline(lib)
        testPrompts()
        testParser()
        testClient()
        if args.count > 2 {
            await testHTTP(args[2])
        } else {
            print("(no stand-in server given: HTTP checks skipped)")
        }
        print("\(checks) checks, \(failures) failed")
        exit(failures == 0 ? 0 : 1)
    }
}

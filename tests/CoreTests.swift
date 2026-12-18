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
    var withSituation = s
    var told = Situation(text: "She went quiet\nafter a week", matchID: m.id)
    told.coach = c
    withSituation.situations = [told]
    let again = (try? JSONEncoder().encode(withSituation)).flatMap { try? JSONDecoder().decode(AppState.self, from: $0) }
    check(again == withSituation && again?.situations.first?.title == "She went quiet", "situations are saved and titled by their first line")
    check(again?.situations.first?.isFlow == false && again?.situations.first?.minutes == 30, "a restart is not a flow")
    let planned = Situation(text: "call tonight", kind: .flow, minutes: 45)
    let plannedBack = (try? JSONEncoder().encode(planned)).flatMap { try? JSONDecoder().decode(Situation.self, from: $0) }
    check(plannedBack?.isFlow == true && plannedBack?.minutes == 45, "a flow keeps its kind and length")
    let older = try? JSONDecoder().decode(Situation.self, from: Data(#"{"id":"1","text":"x","at":0}"#.utf8))
    check(older?.kind == "situation" && older?.minutes == 30, "a situation saved by 1.1 opens as a restart")
    check(state?.situations.isEmpty == true, "an older file has no situations")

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

    // Restart situations: the description picks the playbook.
    check(lib.restarts.count >= 12, "restarts: \(lib.restarts.count)")
    let cases: [(String, String)] = [
        ("We were chatting well and then I got busy and didn't reply for a week", "restart-i-went-quiet"),
        ("Good chat for three days, then she stopped replying. It's been five days.", "restart-she-went-quiet"),
        ("The conversation got boring, just small talk, and it fizzled", "restart-fizzled"),
        ("We met for coffee, it was a nice first date, and since then nothing", "restart-after-date"),
        ("She cancelled our plan last minute, said something came up", "restart-she-cancelled"),
        ("I made a bad joke and I think she got offended", "restart-i-messed-up"),
        ("An old match, we matched months ago and never messaged each other", "restart-old-match"),
        ("We used to talk a lot last year and then lost touch", "restart-lost-touch"),
        ("We moved to WhatsApp and then it went cold", "restart-moved-apps"),
        ("I asked her out and she said maybe, let's see", "restart-asked-out"),
        ("Out of nowhere she texted again after three weeks and apologised", "restart-she-came-back"),
        ("She said she's not interested and unmatched me", "restart-closed"),
        ("Honestly I have no idea, we just stopped", "restart-general"),
        ("", "restart-general"),
    ]
    for (told, want) in cases {
        let got = Matcher.restart(lib.restarts, for: told)?.id ?? "nil"
        check(got == want, "\"\(told)\" -> \(got), expected \(want)")
    }

    // Live conversations: a call unless he describes meeting in person.
    check(lib.flows.count == 2, "flows: \(lib.flows.count)")
    let live: [(String, String)] = [
        ("I matched with her and we chatted for three days on hinge chat and then she gave me her phone number and asked if we could talk today", "flow-call"),
        ("We are doing a video call tomorrow evening", "flow-call"),
        ("We are meeting for coffee on Saturday, our first date", "flow-date"),
        ("Dinner with her next week", "flow-date"),
        ("", "flow-call"),
    ]
    for (told, want) in live {
        let got = Matcher.flow(lib.flows, for: told)?.id ?? "nil"
        check(got == want, "flow for \"\(told.prefix(40))\" -> \(got), expected \(want)")
    }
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

    // A described situation: the playbook becomes a read, restart messages, an approach, what to avoid and beats.
    let quiet = OfflineCoach.situation(lib, text: "I got busy and didn't reply to her for ten days", match: sampleMatch())
    check(quiet.kind == "situation" && quiet.offline, "situation kind")
    check(quiet.replies.count == 3 && quiet.beats.count == 2, "situation lines and beats: \(quiet.replies.count)/\(quiet.beats.count)")
    check(!quiet.nextMove.isEmpty && !quiet.avoid.isEmpty && quiet.read?.temp == "neutral", "situation approach, avoid and read")
    check(quiet.beats.allSatisfy { $0.branches.count >= 2 }, "situation beats have branches")
    let closed = OfflineCoach.situation(lib, text: "She told me she is seeing someone and wants space", match: Match())
    check(closed.read?.temp == "cool" && closed.beats.isEmpty, "a closed door gets no plan to keep going")
    check(closed.replies.allSatisfy { !$0.text.contains("[name]") }, "closing lines have no [name] left: \(closed.replies.map { $0.text })")
    check(closed.nextMove.lowercased().contains("nothing"), "and the advice says when to send nothing")
    var r0 = SeededRandom(1)
    check(OfflineCoach.answer(.situation, lib: lib, match: Match(), situation: "she cancelled", using: &r0).read?.note.hasPrefix("Closest match: she cancelled or postponed the plan.") == true, "answer() routes situations")
    check(quiet.replies.map { $0.tone } == ["Option 1", "Option 2", "Option 3"], "restart messages are numbered")
    check(OfflineCoach.situation(lib, text: "no idea", match: Match()).read?.note.hasPrefix("When it is unclear") == true, "the general playbook is not called a match")

    // A conversation flow: half an hour of call, from the fixed beats and the decks that fit her.
    var f0 = SeededRandom(11)
    let told = "We chatted for three days on Hinge and she gave me her number and asked if we could talk today"
    let call = OfflineCoach.flow(lib, text: told, match: sampleMatch(), minutes: 30, using: &f0)
    check(call.kind == "flow" && call.offline, "flow kind")
    check(call.beats.count >= 14, "a 30 minute flow has at least 14 beats: \(call.beats.count)")
    check(Set(call.beats.map { $0.id }).count == call.beats.count, "no beat twice in a flow")
    check(call.beats.first?.act == "Warm-up · 0 to 3 min", "first act carries its time: \(call.beats.first?.act ?? "")")
    check(call.beats.last?.act == "If it goes quiet · any time", "pocket questions come last")
    let acts = call.beats.map { $0.act }.reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } }
    check(acts.count == 8, "seven phases and the pocket questions: \(acts)")
    check(acts.dropLast().last?.hasSuffix("27 to 30 min") == true, "the last phase ends at 30 minutes: \(acts.dropLast().last ?? "")")
    check(call.beats.first?.say.contains("Hi Ananya") == true, "her name is in the hello: \(call.beats.first?.say ?? "")")
    check(call.replies.count == 3 && call.replies.allSatisfy { $0.tone == "Before" }, "texts to send before")
    check(!call.nextMove.isEmpty && !call.avoid.isEmpty && call.read?.temp == "warm", "how to start, what to avoid, the read")
    check(call.beats.allSatisfy { !$0.say.isEmpty && $0.branches.count >= 2 }, "every flow beat has a line and branches")
    check(call.beats.contains { !$0.share.isEmpty }, "some beats say what he can share")
    var f1 = SeededRandom(11), f2 = SeededRandom(11)
    let long = OfflineCoach.flow(lib, text: told, match: sampleMatch(), minutes: 60, using: &f1)
    let quarter = OfflineCoach.flow(lib, text: told, match: sampleMatch(), minutes: 15, using: &f2)
    check(long.beats.count > call.beats.count && quarter.beats.count < call.beats.count, "longer talks get more beats: \(quarter.beats.count) < \(call.beats.count) < \(long.beats.count)")
    check(long.beats.contains { $0.act.hasSuffix("54 to 60 min") }, "an hour's flow runs to 60 minutes")
    var f3 = SeededRandom(5)
    let date = OfflineCoach.answer(.flow, lib: lib, match: Match(), situation: "first date for coffee on Sunday", minutes: 45, using: &f3)
    check(date.beats.first?.act.hasPrefix("Arriving") == true && date.beats.first?.say.contains("[name]") == false, "a date gets the in-person flow")
    check(OfflineCoach.span(from: 0, share: 0.1, minutes: 30) == "0 to 3 min" && OfflineCoach.span(from: 0.9, share: 0.1, minutes: 45) == "41 to 45 min"
        || OfflineCoach.span(from: 0.9, share: 0.1, minutes: 45) == "40 to 45 min", "time spans: \(OfflineCoach.span(from: 0.9, share: 0.1, minutes: 45))")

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
    let sit = Prompts.user(task: .situation, me: me, match: Match(), situation: "  I went quiet for ten days.  ")
    check(sit.contains("SITUATION\nI went quiet for ten days.") && sit.contains("No saved chat is attached"), "a situation with no chat")
    check(!sit.contains("CHAT SO FAR") && !sit.contains("Profile notes"), "no empty chat sections for a bare situation")
    let sitChat = Prompts.user(task: .situation, me: me, match: m, situation: "She stopped replying")
    check(sitChat.contains("SITUATION\nShe stopped replying") && sitChat.contains("Name: Ananya") && sitChat.contains("CHAT SO FAR"), "a situation about a saved chat carries the chat")
    check(sitChat.contains("LINES HE HAS ALREADY USED"), "and the lines already used")
    check(Prompts.user(task: .situation, me: me, match: Match()).contains("(He did not describe it.)"), "an empty description is said so")
    let rule = Prompts.task(.situation, knownNames: [])
    check(rule.contains("do not coach him to try again") && rule.contains("one message only"), "the restart task keeps its limits")
    let flowTask = Prompts.task(.flow, knownNames: [], minutes: 45)
    check(flowTask.contains("at least 45 minutes") && flowTask.contains("about 22 to 25 beats") && flowTask.contains("If it goes quiet · any time"), "the flow task scales with the minutes")
    check(flowTask.contains("spoken") && flowTask.contains("warm goodbye"), "the flow task is for talking, and lets her end it")
    check(flowTask.contains("Never leave \"replies\" empty") && flowTask.contains("never \"His turn\"") && flowTask.contains("[square brackets]"),
          "the flow task asks for texts beforehand, speaks to him, and marks directions")
    let flowUser = Prompts.user(task: .flow, me: me, match: m, situation: "She gave me her number", minutes: 30)
    check(flowUser.contains("SITUATION\nShe gave me her number") && flowUser.contains("at least 30 minutes") && flowUser.contains("CHAT SO FAR"), "a flow request carries the situation and the chat")
    check(Prompts.user(task: .flow, me: me, match: Match(), situation: "x").contains("No saved chat is attached"), "a flow with no chat")
    check(CoachTask.flow.isSituation && CoachTask.situation.isSituation && !CoachTask.reply.isSituation, "which tasks start from a description")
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
    for key in ["\"transcript\"", "\"replies\"", "\"beats\"", "\"next_move\"", "\"avoid\"", "\"sources\"", "\"read\"", "\"facts\""] {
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
    check(a?.avoid == "", "a missing avoid is empty")
    check(a?.beats.first?.share == "", "a missing share is empty")
    check((try? AnswerParser.parse(#"{"beats":[{"say":"hi","share":" I cook rajma. "}]}"#))?.beats.first?.share == "I cook rajma.", "share is read")
    check((try? AnswerParser.parse(#"{"replies":[{"text":"x"}],"avoid":"  Don't double text. "}"#))?.avoid == "Don't double text.", "avoid is read")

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
    check(Coaching.effort(for: .situation) == "medium" && Coaching.effort(for: .flow) == "medium", "situations and flows get more thought")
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

    // A situation travels in the request, with or without a saved chat.
    do {
        let c = client(base, "echo")
        let bare = try await Coaching.ask(c, task: .situation, me: Me(), match: Match(), situation: "She stopped replying after I asked her out")
        let d = (try? JSONSerialization.jsonObject(with: Data((bare.answer.replies.first?.text ?? "{}").utf8))) as? [String: Any] ?? [:]
        check(d["situation"] as? Bool == true && d["bare"] as? Bool == true && d["effort"] as? String == "medium", "situation request: \(d)")
        check(bare.answer.avoid == "A long apology.", "avoid comes back from the API")
        let about = try await Coaching.ask(c, task: .situation, me: Me(), match: sampleMatch(), situation: "I went quiet")
        let e = (try? JSONSerialization.jsonObject(with: Data((about.answer.replies.first?.text ?? "{}").utf8))) as? [String: Any] ?? [:]
        check(e["situation"] as? Bool == true && e["bare"] as? Bool == false, "situation about a chat: \(e)")
        check(d["flow"] as? Bool == false, "a restart is not a flow")
        let talk = try await Coaching.ask(c, task: .flow, me: Me(), match: sampleMatch(), situation: "She gave me her number", minutes: 30)
        let g = (try? JSONSerialization.jsonObject(with: Data((talk.answer.replies.first?.text ?? "{}").utf8))) as? [String: Any] ?? [:]
        check(g["flow"] as? Bool == true && g["situation"] as? Bool == true && g["effort"] as? String == "medium", "flow request: \(g)")
        check(talk.answer.beats.first?.share == "I grew up with a fish tank.", "share comes back from the API")
    } catch {
        check(false, "situation request failed: \(error)")
    }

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

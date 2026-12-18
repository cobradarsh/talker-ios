import Foundation
import SwiftUI
import UIKit

/// Test hooks, off unless Library/Caches/tk-diag exists in the app's container when the app starts.
/// talker://_diag/<command>?<args> (or lines in Library/Caches/tk-diag-cmd); results in Library/Caches/tk-diag.log.
/// `demo` shows sample data without touching what is saved; nothing here prints the user's own chats.
enum Diag {
    static var enabled = false
    private static let logURL = Paths.caches.appendingPathComponent("tk-diag.log")
    private static let cmdURL = Paths.caches.appendingPathComponent("tk-diag-cmd")
    private static let q = DispatchQueue(label: "tk.diag")
    private static var timer: Timer?

    static func setup() {
        enabled = FileManager.default.fileExists(atPath: Paths.caches.appendingPathComponent("tk-diag").path)
        guard enabled else { return }
        log("launch \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") ?? "") home=\(NSHomeDirectory())")
        // Command file: the app takes the file (deletes it) and runs each line, so the sender can see it was read.
        DispatchQueue.main.async {
            timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
                guard let s = try? String(contentsOf: cmdURL, encoding: .utf8) else { return }
                try? FileManager.default.removeItem(at: cmdURL)
                for line in s.split(separator: "\n").map({ String($0).trimmed }) where !line.isEmpty {
                    if let u = URL(string: "talker://_diag/" + line) { Task { @MainActor in handle(u) } }
                }
            }
        }
    }

    static func log(_ s: String) {
        guard enabled else { return }
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(s)\n"
        q.async {
            if let h = try? FileHandle(forWritingTo: logURL) {
                h.seekToEndOfFile()
                h.write(line.data(using: .utf8)!)
                try? h.close()
            } else {
                try? line.data(using: .utf8)!.write(to: logURL)
            }
        }
    }

    @MainActor
    static func handle(_ url: URL) {
        guard enabled else { return }
        let c = URLComponents(url: url, resolvingAgainstBaseURL: false)
        let cmd = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        var a: [String: String] = [:]
        for i in c?.queryItems ?? [] { a[i.name] = i.value ?? "" }
        let store = Store.shared
        let router = Router.shared
        switch cmd {
        case "state":
            // Counts only: the user's own names and messages stay out of the log.
            let st = store.state
            let lib = store.library
            log("state demo=\(store.demo) matches=\(st.matches.count) messages=\(st.matches.map { $0.messages.count }) me=\(st.me.filled)/6 key=\(store.hasKey) model=\(Pref.d.string(forKey: Pref.model) ?? "-") search=\(Pref.d.bool(forKey: Pref.webSearch)) tab=\(router.tab.rawValue) path=\(router.chatPath.count) busy=\(store.busy.count) errors=\(store.errors.count) situations=\(st.situations.count)")
            log("library decks=\(lib.decks.count) threads=\(lib.allThreads.count) games=\(lib.games.count) openers=\(lib.openers.count) rescues=\(lib.rescues.count) plans=\(lib.plans.count) restarts=\(lib.restarts.count) flows=\(lib.flows.count) problems=\(lib.problems().count)")
        case "keystate":
            let key = store.testKey ?? Secrets.get(Keychain.claudeKey) ?? ""
            log("key test=\(store.testKey != nil) kind=\(key.isEmpty ? "none" : ClaudeKey.kind(key)) length=\(key.count) header=\(Pref.d.bool(forKey: Pref.keyHeader))")
        case "secretcheck":
            // Both places a key can be kept, tried with a made-up value under another name (the real key is not touched).
            let account = "diag-check"
            Keychain.set("probe-1", for: account)
            let keychain = Keychain.get(account) == "probe-1"
            Keychain.set(nil, for: account)
            let stored = Secrets.set("probe-2", for: account)
            let back = Secrets.get(account) == "probe-2"
            let place = Secrets.place(account)
            Secrets.set(nil, for: account)
            log("secretcheck keychain=\(keychain) stored=\(stored) readback=\(back) place=\(place) cleared=\(Secrets.place(account) == "none") key=\(Secrets.place(Keychain.claudeKey))")
        case "checkkey":
            Task { log("checkkey: " + (await store.checkKey())) }
        case "demo":
            store.showDemo(Demo.state(keyed: a["key"] == "1"))
            router.chatPath = []
            router.tab = .chats
            log("demo on")
        case "tab":
            router.tab = MainTab(rawValue: a["name"] ?? "chats") ?? .chats
            log("tab \(router.tab.rawValue)")
        case "open":
            // Opens a match by position in the list (never by name).
            let list = store.sortedMatches
            let i = Int(a["index"] ?? "0") ?? 0
            if list.indices.contains(i) { router.openMatch(list[i].id); log("open \(i)") } else { log("open: no match at \(i)") }
        case "situations":
            // "Restart a chat", optionally for the match at a position in the list.
            let list = store.sortedMatches
            let i = Int(a["match"] ?? "") ?? -1
            router.chatPath = []
            router.situationShown = nil
            router.cueCards = nil
            router.openSituations(for: list.indices.contains(i) ? list[i].id : nil, mode: CoachTask(rawValue: a["mode"] ?? "situation") ?? .situation)
            log("situations match=\(i) mode=\(router.situationMode)")
        case "showsituation":
            let i = Int(a["index"] ?? "0") ?? 0
            let all = store.state.situations
            router.situationShown = all.indices.contains(i) ? all[i].id : nil
            if all.indices.contains(i) { router.situationMode = all[i].kind }
            log("showsituation \(i) of \(all.count)")
        case "cue":
            // The cue cards of a situation's flow; `page` turns to a card, `on=0` closes them.
            let all = store.state.situations
            let i = Int(a["index"] ?? "0") ?? 0
            if a["on"] == "0" || !all.indices.contains(i) {
                router.cueCards = nil
            } else {
                router.cueCards = all[i].id
                let page = Int(a["page"] ?? "0") ?? 0
                router.cuePage = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { router.cuePage = page }
            }
            log("cue \(router.cueCards != nil) beats=\(all.indices.contains(i) ? (all[i].coach?.beats.count ?? 0) : 0)")
        case "situation":
            // Asks about a situation with the demo data (the built-in playbooks, or Claude when a key is set).
            guard store.demo else { log("situation: demo data is needed"); return }
            let list = store.sortedMatches
            let i = Int(a["match"] ?? "") ?? -1
            let kind = CoachTask(rawValue: a["kind"] ?? "situation") ?? .situation
            let minutes = Int(a["minutes"] ?? "30") ?? 30
            router.situationMode = kind.rawValue
            let id = store.restart(a["text"] ?? "", matchID: list.indices.contains(i) ? list[i].id : nil, kind: kind, minutes: minutes)
            router.situationShown = id
            let c = id.flatMap { store.situation($0) }?.coach
            let acts = Set((c?.beats ?? []).map { $0.act }).count
            log("\(kind.rawValue) asked id=\(id != nil) offline=\(c?.offline ?? false) replies=\(c?.replies.count ?? 0) beats=\(c?.beats.count ?? 0) acts=\(acts) read=\(String((c?.read?.note ?? "-").prefix(60)))")
        case "back":
            router.chatPath = []
            router.topicsPath = []
            log("back")
        case "topic":
            router.tab = .topics
            router.topicsPath = [a["key"] ?? "deck:food"]
            log("topic \(a["key"] ?? "")")
        case "new":
            router.tab = .chats
            router.showNewMatch = a["show"] != "0"
            log("new \(router.showNewMatch)")
        case "scroll":
            router.scrollTarget = nil
            let to = a["to"] ?? "top"
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { router.scrollTarget = to; log("scroll \(to)") }
        case "expand":
            router.expandAll = a["on"] != "0"
            log("expand \(router.expandAll)")
        case "offline":
            // The built-in coach for the match in front (demo data only).
            guard store.demo, let id = router.chatPath.last, let task = CoachTask(rawValue: a["task"] ?? "reply") else { log("offline: demo and an open match are needed"); return }
            store.offline(task, for: id)
            let m = store.match(id)
            log("offline \(task.rawValue) replies=\(m?.replies?.replies.count ?? 0) beats=\(m?.screenplay?.beats.count ?? 0)")
        case "coach":
            // A real request for the match in front (demo data only): spends a little of the user's API credit.
            guard store.demo, let id = router.chatPath.last, let task = CoachTask(rawValue: a["task"] ?? "reply") else { log("coach: demo and an open match are needed"); return }
            store.coach(task, for: id)
            log("coach \(task.rawValue) started")
        case "live":
            // Demo requests may use the saved key (real cost) only after this has been switched on.
            store.demoLive = a["on"] == "1"
            log("live \(store.demoLive)")
        case "setkey":
            store.setTestKey(a["value"] ?? "")
            log("setkey test=\(store.testKey != nil)")
        case "base":
            store.apiBase = (a["url"] ?? "").isEmpty ? nil : a["url"]
            log("base \(store.apiBase ?? "default")")
        case "toast":
            store.toast = Toast(text: a["text"] ?? "Copied", app: a["app"])
            log("toast")
        case "thinking":
            // Shows the waiting card on the match in front.
            if let id = router.chatPath.last {
                if a["on"] == "0" { store.busy[id] = nil } else { store.busy[id] = Date(); store.busyTask[id] = .reply }
            }
            log("thinking")
        case "dismiss":
            router.showNewMatch = false
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
                .first { $0.isKeyWindow }?.rootViewController?.dismiss(animated: false)
            log("dismiss")
        case "snapshot":
            snapshot(a["name"] ?? "snap")
        default:
            log("unknown command \(cmd)")
        }
    }

    /// A picture of the app's windows, for checking the layout on the real screen.
    @MainActor
    static func snapshot(_ name: String) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }.filter { !$0.isHidden }.sorted { $0.windowLevel.rawValue < $1.windowLevel.rawValue }
        guard let key = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { log("snapshot: no window"); return }
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = true
        var drew = false
        let img = UIGraphicsImageRenderer(bounds: key.bounds, format: format).image { ctx in
            UIColor.black.setFill()
            ctx.fill(key.bounds)
            for w in windows { drew = w.drawHierarchy(in: w.frame, afterScreenUpdates: true) || drew }
        }
        let u = Paths.caches.appendingPathComponent("tk-snap-\(name).png")
        try? img.pngData()?.write(to: u)
        log("snapshot \(u.lastPathComponent) \(Int(key.bounds.width))x\(Int(key.bounds.height)) drew=\(drew)")
    }
}

/// Sample data for the test hooks: an invented person and invented matches.
enum Demo {
    @MainActor
    static func state(keyed: Bool) -> AppState {
        var s = AppState()
        s.me.name = "Arjun"
        s.me.age = "29"
        s.me.city = "Bengaluru"
        s.me.work = "Product designer at a small fintech"
        s.me.interests = "Filter coffee, long walks, sci-fi novels, cooking on Sundays, badminton"
        s.me.stories = "Got lost in Hampi and found the best sunset; makes a serious rajma; learning the ukulele badly"
        s.me.style = "Dry wit"
        s.me.lookingFor = "Something real, taken slowly"

        var a = Match(name: "Ananya", app: "Hinge",
                      profile: "Prompt: My simple pleasures - filter coffee at 6am, Sunday crosswords, my beagle Momo.\nPrompt: I'll fall for you if - you can plan a trip without a spreadsheet.\nPhotos: trekking in Spiti, with a beagle, at a pottery wheel.")
        a.facts = ["Has a beagle called Momo", "Did the Spiti trek last June", "Takes pottery classes on Saturdays", "Hates coriander"]
        let lines: [(Bool, String)] = [
            (true, "I need to know everything about Momo. Name origin, age, criminal record."),
            (false, "Haha he's 4, named after my favourite food, and his record includes one stolen paratha and a destroyed yoga mat"),
            (true, "A paratha thief. Honestly relatable. Was the yoga mat a protest or just a snack?"),
            (false, "Definitely a protest. He hates when I do anything that isn't about him 😂 do you have pets?"),
        ]
        var t = Date().addingTimeInterval(-3600)
        for l in lines {
            a.messages.append(Msg(mine: l.0, text: l.1, at: t))
            t = t.addingTimeInterval(420)
        }
        var r = Coach()
        r.kind = "reply"
        r.offline = !keyed
        r.cost = keyed ? 0.021 : 0
        r.read = Reading(temp: "warm", note: "She's answering with detail, joking back, and she just asked you a question. That's real interest. Answer hers, then keep the Momo thread alive.")
        r.replies = [
            ReplyOption(tone: "Playful", text: "No pets, which Momo would probably approve of. Less competition. I do have a ukulele I'm bad at, does that count as something that demands attention?", why: "Answers her question, calls back to Momo's jealousy, and hands her something new to tease."),
            ReplyOption(tone: "Curious", text: "Not yet. I grew up wanting a dog and got a fish tank instead. What made you pick a beagle, or did Momo pick you?", why: "A small true story about you, then a question she will enjoy answering."),
            ReplyOption(tone: "Warm", text: "No pets, but I'm now emotionally invested in yours. Does he come along on treks, or is Spiti a Momo-free memory?", why: "Links two things from her profile, which shows you read all of it."),
        ]
        r.nextMove = "You're two good exchanges in. One more round on Momo or Spiti, then float the pottery class: it's a ready-made first date."
        r.beats = [
            Beat(act: "Next thread", title: "The spreadsheet prompt", say: "Also, about your profile: I plan trips with a spreadsheet. Colour-coded. Is this where it ends for us?",
                 why: "Playfully confesses to the exact thing her prompt teases, which invites her to negotiate.",
                 branches: [Branch(ifShe: "She laughs and teases", then: "In my defence, there's a tab just for snacks. You'd like that tab."),
                            Branch(ifShe: "A short reply", then: "Okay, serious question then: best thing you ate in Spiti?")]),
        ]
        r.sources = keyed ? [Source(title: "Spiti Valley trek guide", url: "https://example.com/spiti")] : []
        a.replies = r

        var p = Coach()
        p.kind = "screenplay"
        p.offline = !keyed
        p.read = Reading(temp: "warm", note: "It's flowing. This arc takes you from the dog jokes to an easy first plan.")
        p.beats = [
            Beat(act: "Spark", title: "Momo's opinion", say: "Important: what would Momo think of me? Be honest, I can take it.", why: "Keeps the running joke going and asks for a playful verdict.",
                 branches: [Branch(ifShe: "He'd like you", then: "Good. I'll bring a paratha as a peace offering, just in case."), Branch(ifShe: "He'd be suspicious", then: "Fair. What's the fastest way to earn a beagle's trust?")]),
            Beat(act: "Spark", title: "The spreadsheet confession", say: "Confession: I plan trips with a spreadsheet. Colour-coded. Is this where it ends for us?", why: "Turns her prompt into banter.",
                 branches: [Branch(ifShe: "She teases you", then: "There's a tab just for snacks. You'd like that tab."), Branch(ifShe: "A lukewarm haha", then: "Okay, what's the best unplanned thing that's happened to you on a trip?")]),
            Beat(act: "Get curious", title: "Spiti", say: "What's the moment from Spiti you still think about?", why: "Asks for one moment, so she tells a story.",
                 branches: [Branch(ifShe: "She tells a story", then: "That sounds unreal. I got lost in Hampi once and found the best sunset of my life by accident."), Branch(ifShe: "A short answer", then: "And would you go back, or is it a once-was-perfect place?")]),
            Beat(act: "Get curious", title: "The pottery wheel", say: "How long have you been doing pottery? And is everything you make a bowl, like everyone's first year?", why: "A specific tease about her hobby that isn't about her.",
                 branches: [Branch(ifShe: "She defends her work", then: "I need to see evidence. One photo, your best piece."), Branch(ifShe: "She admits it's all bowls", then: "Bowls are underrated. I'd take a lopsided handmade bowl over a perfect one.")]),
            Beat(act: "Play", title: "Two truths and a lie", say: "Game. Two truths and a lie, I'll go first: I make a serious rajma, I've read Dune four times, I can play the ukulele well.", why: "Shares three real things about you in a playful way.",
                 branches: [Branch(ifShe: "She guesses right", then: "Correct, the ukulele is a crime. Your turn."), Branch(ifShe: "She guesses wrong", then: "The rajma is real and I'm hurt. Your turn.")]),
            Beat(act: "Go deeper", title: "A good ordinary day", say: "What does a really good ordinary day look like for you? Not a holiday, just a Tuesday done right.", why: "A gentle step deeper once the chat is warm.",
                 branches: [Branch(ifShe: "She describes it", then: "That sounds like a good life in miniature. Mine has more coffee and a long walk in it."), Branch(ifShe: "She says she hasn't had one lately", then: "Then you're due one. What's the first thing that would have to change?")]),
            Beat(act: "Make a plan", title: "The pottery date", say: "I'd like to see this pottery thing in person. Is there a class where a beginner can embarrass himself, maybe this Saturday?", why: "A plan built on her own hobby, specific and easy to decline.",
                 branches: [Branch(ifShe: "Yes", then: "Great. Send me the place and time, and I'll bring coffee. Filter, obviously."), Branch(ifShe: "She's busy this week", then: "No problem at all. Tell me when things calm down and we'll pick a day.")]),
        ]
        p.nextMove = "One beat at a time. If she is still replying with detail after the game, go to the plan."
        a.screenplay = p
        a.updated = Date()

        var b = Match(name: "Meera", app: "Bumble",
                      profile: "Bio: Architect. Will judge your playlist. Looking for someone to explore old Bangalore bakeries with.\nPhotos: at a concert, sketching in a cafe.")
        b.updated = Date().addingTimeInterval(-7200)
        var o = Coach()
        o.kind = "opener"
        o.offline = !keyed
        o.read = Reading(temp: "neutral", note: "Nothing sent yet. Her bio hands you two openings: the playlist and the bakeries.")
        o.replies = [
            ReplyOption(tone: "Playful", text: "I'm ready to be judged. First song on my playlist is [song]. How bad is it?", why: "Takes up the challenge in her bio."),
            ReplyOption(tone: "Curious", text: "Old Bangalore bakeries is a very specific mission and I'm in. Which one is first on the list?", why: "Picks up exactly what she said she wants."),
        ]
        b.replies = o

        var c = Match(name: "Riya", app: "Hinge", profile: "")
        c.updated = Date().addingTimeInterval(-86_400)
        c.messages = [Msg(mine: true, text: "Chai or coffee? And I need to know how seriously you take it.", at: Date().addingTimeInterval(-90_000)),
                      Msg(mine: false, text: "coffee", at: Date().addingTimeInterval(-86_400))]
        s.matches = [a, b, c]

        var sit = Situation(text: "Ananya and I were talking every day for a week, mostly about her dog and her Spiti trek. Then work got busy and I didn't reply to her last message for ten days. She had asked if I have pets.", matchID: a.id)
        var w = Coach()
        w.kind = "situation"
        w.offline = !keyed
        w.cost = keyed ? 0.034 : 0
        w.read = Reading(temp: "neutral", note: "The chat was warm and the silence was yours, so the door is very likely still open. From her side it probably looks like you lost interest, which one honest line can fix.")
        w.nextMove = "Send one message this evening. Own the gap in a few words, answer the question she asked, and hand it back to her. If she replies, answer the same day."
        w.avoid = "A long apology, or carrying on as if ten days had not passed."
        w.replies = [
            ReplyOption(tone: "Own it lightly", text: "I owe you an answer from ten days ago: no pets, sadly. Work swallowed me whole. Has Momo committed any new crimes while I was gone?", why: "Names the gap in a few words, answers her question and restarts the running joke."),
            ReplyOption(tone: "Plain and honest", text: "I went quiet on you and I'm sorry, that wasn't about you. I was enjoying this. Can I pick up where we left off?", why: "Short, sincere, and asks rather than assumes."),
            ReplyOption(tone: "Callback", text: "Late reply of the year. In my defence, I thought about your Spiti photos more than once. Did you ever tell me the best moment of that trek?", why: "Shows you remember what she shared and opens a story."),
        ]
        w.beats = [
            Beat(act: "Once she answers", title: "Pick the thread back up", say: "So, where were we. I believe Momo was on trial for a stolen paratha.", why: "Returns to her topic, so the silence reads as your week and not as her.",
                 branches: [Branch(ifShe: "She plays along", then: "The defence rests. What's his best trick, apart from theft?"), Branch(ifShe: "A short reply", then: "Fair, I've earned a short answer. What's been the best part of your week?")]),
            Beat(act: "Make a plan", title: "Sooner this time", say: "Before work eats me again: I'd like to see this pottery class of yours. Saturday?", why: "Uses the gap as a light reason to meet soon.",
                 branches: [Branch(ifShe: "Yes", then: "Great. Send me the place and time, and I'll bring coffee."), Branch(ifShe: "No reply", then: "Leave it there. One message is enough.")]),
        ]
        sit.coach = w

        var call = Situation(text: "Ananya and I matched and chatted for three days on Hinge, mostly about her beagle Momo and her Spiti trek. Today she gave me her number and asked if we could talk tonight.",
                             matchID: a.id, kind: .flow, minutes: 30)
        var rng = SeededRandom(3)
        var flow = OfflineCoach.flow(Store.shared.library, text: call.text, match: a, minutes: 30, using: &rng)
        flow.offline = !keyed
        call.coach = flow
        s.situations = [call, sit]
        return s
    }
}

import Foundation
import SwiftUI
import UIKit

struct Toast: Identifiable, Equatable {
    var id = newID()
    var text: String
    /// A dating app to jump to ("Hinge"), when a line was copied for it.
    var app: String?
}

/// Everything the app knows, kept in one JSON file in the app's own container.
@MainActor
final class Store: ObservableObject {
    static let shared = Store()
    static let inbox = "inbox"
    static let situation = "situation"

    @Published var state = AppState()
    /// Requests in flight: match id (or "inbox") -> when it started.
    @Published var busy: [String: Date] = [:]
    @Published var busyTask: [String: CoachTask] = [:]
    @Published var errors: [String: String] = [:]
    /// Screenshots waiting to go with the next request, as JPEG data.
    @Published var attached: [String: [Data]] = [:]
    @Published var toast: Toast?
    @Published var hasKey = false

    let library: Library
    /// Demo data for the test hooks: shown, never written to disk.
    private(set) var demo = false
    /// Test hook: another address for the API.
    var apiBase: String?
    /// Test hook: a key for the stand-in API, kept in memory only and used only with the demo data.
    private(set) var testKey: String?
    /// Test hook: lets requests made with the demo data use the saved key. Off unless asked for, because every
    /// such request spends the owner's API credit.
    var demoLive = false
    private var saveWork: DispatchWorkItem?

    init() {
        if let url = Bundle.main.url(forResource: "library", withExtension: "json") {
            library = Library.load(from: url)
        } else {
            library = Library()
        }
        load()
        hasKey = !(Secrets.get(Keychain.claudeKey) ?? "").isEmpty
    }

    // MARK: saving

    private func load() {
        let url = Paths.stateFile
        guard let data = try? Data(contentsOf: url) else { return }
        if let s = try? JSONDecoder().decode(AppState.self, from: data) {
            state = s
        } else {
            // Never overwrite a file that could not be read: keep it beside the new one.
            let keep = Paths.support.appendingPathComponent("talker.before-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: url, to: keep)
        }
    }

    func save() {
        guard !demo else { return }
        saveWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveNow() }
        saveWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }

    func saveNow() {
        guard !demo else { return }
        saveWork?.cancel()
        saveWork = nil
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(state) else { return }
        try? data.write(to: Paths.stateFile, options: [.atomic])
    }

    /// Test hook: show sample data without touching the saved file.
    func showDemo(_ s: AppState) {
        saveNow()
        demo = true
        state = s
        busy = [:]
        errors = [:]
        attached = [:]
    }

    // MARK: matches

    func match(_ id: String) -> Match? { state.matches.first { $0.id == id } }

    func update(_ id: String, touch: Bool = true, _ change: (inout Match) -> Void) {
        guard let i = state.matches.firstIndex(where: { $0.id == id }) else { return }
        var m = state.matches[i]
        change(&m)
        if touch { m.updated = Date() }
        state.matches[i] = m
        save()
    }

    @discardableResult
    func addMatch(name: String, app: String, profile: String) -> String {
        let m = Match(name: name.trimmed, app: app, profile: profile.trimmed)
        state.matches.insert(m, at: 0)
        save()
        return m.id
    }

    func delete(_ id: String) {
        state.matches.removeAll { $0.id == id }
        for i in state.situations.indices where state.situations[i].matchID == id { state.situations[i].matchID = nil }
        attached[id] = nil
        errors[id] = nil
        save()
    }

    var sortedMatches: [Match] { state.matches.sorted { $0.updated > $1.updated } }

    func addMessage(_ id: String, mine: Bool, text: String) {
        let t = text.trimmed
        guard !t.isEmpty else { return }
        update(id) { $0.messages.append(Msg(mine: mine, text: t)) }
    }

    func removeMessage(_ id: String, message: String) {
        update(id) { m in m.messages.removeAll { $0.id == message } }
    }

    /// He sent this line: it joins the chat log, and the card it came from is ticked.
    func sent(_ text: String, in id: String) {
        update(id) { m in
            let already = m.messages.last.map { $0.mine && Transcript.similar($0.text, text) } ?? false
            if !already { m.messages.append(Msg(mine: true, text: text)) }
            if var r = m.replies {
                for i in r.replies.indices where r.replies[i].text == text { r.replies[i].used = true }
                for i in r.beats.indices where r.beats[i].say == text { r.beats[i].used = true }
                m.replies = r
            }
            if var s = m.screenplay {
                for i in s.beats.indices where s.beats[i].say == text { s.beats[i].used = true }
                m.screenplay = s
            }
        }
        Haptic.success()
        toast = Toast(text: "Added to the chat as sent")
    }

    func copy(_ text: String, app: String? = nil) {
        UIPasteboard.general.string = text
        Haptic.tap()
        toast = Toast(text: "Copied", app: app.flatMap { DatingApp.url(for: $0) == nil ? nil : $0 })
    }

    func toggleFavourite(_ threadID: String) {
        if let i = state.favourites.firstIndex(of: threadID) { state.favourites.remove(at: i) } else { state.favourites.append(threadID) }
        save()
    }

    // MARK: screenshots

    func attach(_ id: String, _ shots: [Data]) {
        guard !shots.isEmpty else { return }
        attached[id] = Array(((attached[id] ?? []) + shots).suffix(6))
    }

    func detach(_ id: String, at index: Int) {
        guard var list = attached[id], list.indices.contains(index) else { return }
        list.remove(at: index)
        attached[id] = list.isEmpty ? nil : list
    }

    // MARK: the coach

    func claudeConfig() -> ClaudeConfig? {
        let saved = demo && !demoLive ? nil : Secrets.get(Keychain.claudeKey)
        guard let key = (demo ? testKey : nil) ?? saved, !key.isEmpty else { return nil }
        var c = ClaudeConfig(key: key)
        c.workspace = Pref.d.string(forKey: Pref.workspace) ?? ""
        c.model = Pref.d.string(forKey: Pref.model) ?? ClaudeModel.default
        c.webSearch = Pref.d.bool(forKey: Pref.webSearch)
        c.city = state.me.city
        c.country = Locale.current.regionCode ?? "IN"
        c.timeZone = TimeZone.current.identifier
        if let base = apiBase { c.base = base }
        return c
    }

    /// Test hook: only keys of the stand-in API are taken, and the Keychain is never touched.
    func setTestKey(_ key: String) {
        testKey = demo && key.hasPrefix("sk-ant-test-") ? key : nil
        hasKey = testKey != nil || !(Secrets.get(Keychain.claudeKey) ?? "").isEmpty
    }

    func setKey(_ pasted: String) -> Bool {
        guard let key = ClaudeKey.clean(pasted), Secrets.set(key, for: Keychain.claudeKey) else { return false }
        Pref.d.set(false, forKey: Pref.keyHeader)
        hasKey = Secrets.get(Keychain.claudeKey) != nil
        return hasKey
    }

    func removeKey() {
        Secrets.set(nil, for: Keychain.claudeKey)
        hasKey = false
    }

    func checkKey() async -> String {
        guard let cfg = claudeConfig() else { return "No key saved." }
        ClaudeClient.useKeyHeader = Pref.d.bool(forKey: Pref.keyHeader)
        let result = await ClaudeClient(config: cfg).check()
        Pref.d.set(ClaudeClient.useKeyHeader, forKey: Pref.keyHeader)
        switch result {
        case .success(let s): return s
        case .failure(let e): return e.errorDescription ?? "The check failed."
        }
    }

    static func describe(_ error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }

    private func monthKey() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM"
        return f.string(from: Date())
    }

    var spentThisMonth: Double { state.spend[monthKey()] ?? 0 }

    /// Puts an answer into the match: new chat lines, profile notes and facts, then the lines themselves.
    func apply(_ a: CoachAnswer, cost: Double, to id: String, task: CoachTask) {
        update(id) { m in
            if m.name.trimmed.isEmpty, !a.name.isEmpty { m.name = a.name }
            if m.messages.isEmpty, m.profile.trimmed.isEmpty, Match.apps.contains(a.app) { m.app = a.app }
            if !a.profile.isEmpty {
                let have = Transcript.normalize(m.profile), new = Transcript.normalize(String(a.profile.prefix(80)))
                if have.isEmpty { m.profile = a.profile } else if !have.contains(new) { m.profile += "\n" + a.profile }
            }
            m.messages = Transcript.merge(m.messages, with: a.transcript)
            for f in a.facts where !m.facts.contains(where: { Transcript.normalize($0) == Transcript.normalize(f) }) {
                m.facts.append(f)
            }
            if m.facts.count > 40 { m.facts.removeFirst(m.facts.count - 40) }
            var c = Coach()
            c.kind = task.rawValue
            c.read = a.read
            c.replies = a.replies
            c.beats = a.beats
            c.nextMove = a.nextMove
            c.sources = a.sources
            c.cost = cost
            Self.keep(c, in: &m, task: task)
        }
        if cost > 0, !demo {
            state.spend[monthKey(), default: 0] += cost
            save()
        }
    }

    static func keep(_ c: Coach, in m: inout Match, task: CoachTask) {
        switch task {
        case .screenplay:
            m.screenplay = c
        case .more:
            if var s = m.screenplay {
                // The screenplay grows: new beats go on the end and the old ones stay.
                s.beats.append(contentsOf: c.beats)
                if !c.nextMove.isEmpty { s.nextMove = c.nextMove }
                for source in c.sources where !s.sources.contains(source) { s.sources.append(source) }
                s.cost += c.cost
                s.at = Date()
                m.screenplay = s
            } else {
                var first = c
                first.kind = CoachTask.screenplay.rawValue
                m.screenplay = first
            }
        case .reply, .opener, .inbox:
            m.replies = c
        case .situation, .flow:
            break       // kept with the situation, not with the match
        }
    }

    func offline(_ task: CoachTask, for id: String) {
        guard let m = match(id) else { return }
        var rng = SystemRandomNumberGenerator()
        let c = OfflineCoach.answer(task, lib: library, match: m, using: &rng)
        update(id) { Self.keep(c, in: &$0, task: task) }
    }

    func coach(_ task: CoachTask, for id: String) {
        guard busy[id] == nil, let m = match(id) else { return }
        errors[id] = nil
        guard let cfg = claudeConfig() else {
            offline(task, for: id)
            Haptic.tap()
            return
        }
        let shots = attached[id] ?? []
        let me = state.me
        let names = state.matches.map { $0.name }
        busy[id] = Date()
        busyTask[id] = task
        Task {
            let background = UIApplication.shared.beginBackgroundTask(withName: "talker.coach", expirationHandler: nil)
            ClaudeClient.useKeyHeader = Pref.d.bool(forKey: Pref.keyHeader)
            do {
                let result = try await Coaching.ask(ClaudeClient(config: cfg), task: task, me: me, match: m, knownNames: names, jpegs: shots)
                Pref.d.set(ClaudeClient.useKeyHeader, forKey: Pref.keyHeader)
                attached[id] = nil
                apply(result.answer, cost: result.reply.cost, to: id, task: task)
                Diag.log("coach \(task.rawValue) ok replies=\(result.answer.replies.count) beats=\(result.answer.beats.count) transcript=\(result.answer.transcript.count) searches=\(result.reply.searches) in=\(result.reply.input) out=\(result.reply.output) model=\(result.reply.model)")
                Haptic.success()
            } catch {
                errors[id] = Self.describe(error)
                Diag.log("coach \(task.rawValue) failed: \(Self.describe(error))")
                // Something to work with all the same, if this match has nothing yet.
                let empty = task == .screenplay || task == .more ? match(id)?.screenplay == nil : match(id)?.replies == nil
                if empty { offline(task, for: id) }
                Haptic.warn()
            }
            busy[id] = nil
            busyTask[id] = nil
            UIApplication.shared.endBackgroundTask(background)
        }
    }

    /// Screenshots with no match chosen: the reader names her, and the answer goes to that match (or a new one).
    func readInbox() {
        let key = Self.inbox
        let shots = attached[key] ?? []
        guard busy[key] == nil, !shots.isEmpty else { return }
        errors[key] = nil
        guard let cfg = claudeConfig() else {
            errors[key] = "Reading screenshots needs your Claude key (add it in Me). Without it, add a match and type or paste what she said."
            return
        }
        let me = state.me
        let names = state.matches.map { $0.name }
        busy[key] = Date()
        busyTask[key] = .inbox
        Task {
            let background = UIApplication.shared.beginBackgroundTask(withName: "talker.inbox", expirationHandler: nil)
            ClaudeClient.useKeyHeader = Pref.d.bool(forKey: Pref.keyHeader)
            do {
                let result = try await Coaching.ask(ClaudeClient(config: cfg), task: .inbox, me: me, match: Match(), knownNames: names, jpegs: shots)
                Pref.d.set(ClaudeClient.useKeyHeader, forKey: Pref.keyHeader)
                attached[key] = nil
                let id = route(result.answer)
                apply(result.answer, cost: result.reply.cost, to: id, task: .inbox)
                Diag.log("inbox ok -> \(match(id)?.displayName ?? "?") replies=\(result.answer.replies.count) transcript=\(result.answer.transcript.count)")
                Haptic.success()
                Router.shared.openMatch(id)
            } catch {
                errors[key] = Self.describe(error)
                Diag.log("inbox failed: \(Self.describe(error))")
                Haptic.warn()
            }
            busy[key] = nil
            busyTask[key] = nil
            UIApplication.shared.endBackgroundTask(background)
        }
    }

    // MARK: situations

    func situation(_ id: String) -> Situation? { state.situations.first { $0.id == id } }

    func deleteSituation(_ id: String) {
        state.situations.removeAll { $0.id == id }
        save()
    }

    private func keep(_ coach: Coach, forSituation id: String) {
        guard let i = state.situations.firstIndex(where: { $0.id == id }) else { return }
        state.situations[i].coach = coach
        save()
    }

    /// He describes what happened; the answer is the best way back into the conversation. Returns the new
    /// situation's id (shown at once; its lines arrive when Claude has written them).
    /// With `kind` .flow the answer is a script for a live conversation (a call, a date) of about `minutes`.
    @discardableResult
    func restart(_ text: String, matchID: String?, kind: CoachTask = .situation, minutes: Int = 30) -> String? {
        let key = Self.situation
        let told = text.trimmed
        guard busy[key] == nil, !told.isEmpty else { return nil }
        errors[key] = nil
        let entry = Situation(text: told, matchID: matchID, kind: kind, minutes: minutes)
        state.situations.insert(entry, at: 0)
        if state.situations.count > 30 { state.situations.removeLast(state.situations.count - 30) }
        save()
        let match = matchID.flatMap { self.match($0) } ?? Match()
        let library = self.library
        func builtIn() -> Coach {
            var rng = SystemRandomNumberGenerator()
            return OfflineCoach.answer(kind, lib: library, match: match, situation: told, minutes: minutes, using: &rng)
        }
        guard let cfg = claudeConfig() else {
            keep(builtIn(), forSituation: entry.id)
            attached[key] = nil
            Haptic.tap()
            return entry.id
        }
        let shots = attached[key] ?? []
        let me = state.me
        busy[key] = Date()
        busyTask[key] = kind
        Task {
            let background = UIApplication.shared.beginBackgroundTask(withName: "talker.situation", expirationHandler: nil)
            ClaudeClient.useKeyHeader = Pref.d.bool(forKey: Pref.keyHeader)
            do {
                let result = try await Coaching.ask(ClaudeClient(config: cfg), task: kind, me: me, match: match, jpegs: shots,
                                                    situation: told, minutes: minutes)
                Pref.d.set(ClaudeClient.useKeyHeader, forKey: Pref.keyHeader)
                attached[key] = nil
                let a = result.answer
                var c = Coach()
                c.kind = kind.rawValue
                c.read = a.read
                // A flow always comes with something to send beforehand: the built-in texts if none were written.
                c.replies = kind == .flow && a.replies.isEmpty ? builtIn().replies : a.replies
                c.beats = a.beats
                c.nextMove = a.nextMove
                c.avoid = a.avoid
                c.sources = a.sources
                c.cost = result.reply.cost
                keep(c, forSituation: entry.id)
                if c.cost > 0, !demo {
                    state.spend[monthKey(), default: 0] += c.cost
                    save()
                }
                Diag.log("\(kind.rawValue) ok replies=\(a.replies.count) beats=\(a.beats.count) avoid=\(!a.avoid.isEmpty) searches=\(result.reply.searches) in=\(result.reply.input) out=\(result.reply.output)")
                Haptic.success()
            } catch {
                errors[key] = Self.describe(error)
                Diag.log("\(kind.rawValue) failed: \(Self.describe(error))")
                // The built-in playbook all the same, so that he is not left with nothing.
                keep(builtIn(), forSituation: entry.id)
                Haptic.warn()
            }
            busy[key] = nil
            busyTask[key] = nil
            UIApplication.shared.endBackgroundTask(background)
        }
        return entry.id
    }

    /// A line from a situation was sent: tick it there, and add it to the chat it is about.
    func sent(_ text: String, inSituation id: String) {
        guard let i = state.situations.firstIndex(where: { $0.id == id }) else { return }
        if var c = state.situations[i].coach {
            for k in c.replies.indices where c.replies[k].text == text { c.replies[k].used = true }
            for k in c.beats.indices where c.beats[k].say == text { c.beats[k].used = true }
            state.situations[i].coach = c
        }
        if let matchID = state.situations[i].matchID, match(matchID) != nil {
            sent(text, in: matchID)
        } else {
            save()
            Haptic.success()
            toast = Toast(text: "Marked as sent")
        }
    }

    /// The saved match an answer belongs to (by first name), or a new one.
    func route(_ a: CoachAnswer) -> String {
        func first(_ s: String) -> String { Transcript.normalize(s).split(separator: " ").first.map(String.init) ?? "" }
        let name = first(a.name)
        if !name.isEmpty, let m = state.matches.first(where: { first($0.name) == name }) { return m.id }
        let m = Match(name: a.name, app: Match.apps.contains(a.app) ? a.app : "Hinge")
        state.matches.insert(m, at: 0)
        save()
        return m.id
    }
}

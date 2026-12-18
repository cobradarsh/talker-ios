import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The user's own Anthropic key, tidied. A paste often brings more than the key (quotes, "KEY=", a line break).
enum ClaudeKey {
    static func clean(_ pasted: String) -> String? {
        let joined = pasted.components(separatedBy: .whitespacesAndNewlines).joined()
        guard let r = joined.range(of: "sk-ant-[A-Za-z0-9_-]+", options: .regularExpression) else { return nil }
        let key = String(joined[r])
        return key.count >= 20 ? key : nil
    }

    /// What kind of credential it is, without showing any of it.
    static func kind(_ key: String) -> String {
        if key.hasPrefix("sk-ant-api") { return "Anthropic API key" }
        if key.hasPrefix("sk-ant-oat") { return "Claude subscription token (will not work here)" }
        if key.hasPrefix("sk-ant-admin") { return "Admin key (will not work here)" }
        if key.hasPrefix("sk-ant-") { return "Anthropic key" }
        return "not an Anthropic key"
    }
}

struct ClaudeConfig {
    var key: String
    var workspace = ""
    var model = ClaudeModel.default
    var webSearch = true
    var city = ""
    var country = "IN"
    var timeZone = "Asia/Kolkata"
    var base = "https://api.anthropic.com"
}

struct ClaudeModel: Equatable {
    var id: String
    var name: String
    var note: String
    /// US dollars per million tokens.
    var input: Double
    var output: Double

    static let all = [
        ClaudeModel(id: "claude-opus-5-5", name: "Opus 5.5", note: "Best writing", input: 4, output: 20),
        ClaudeModel(id: "claude-sonnet-5-5", name: "Sonnet 5.5", note: "Faster, half the cost", input: 2, output: 10),
        ClaudeModel(id: "claude-haiku-5-5", name: "Haiku 5.5", note: "Fastest, plainer lines", input: 0.1, output: 0.5),
    ]
    static let `default` = "claude-opus-5-5"

    static func named(_ id: String) -> ClaudeModel { all.first { $0.id == id } ?? all[0] }

    /// A rough cost of one answer in US dollars (web searches at one cent each).
    static func cost(model: String, input: Int, output: Int, searches: Int) -> Double {
        // A fallback model may have answered: price by the nearest known model.
        let m = all.first(where: { $0.id == model }) ?? all.first(where: { model.hasPrefix($0.id) }) ?? all[0]
        return Double(input) / 1_000_000 * m.input + Double(output) / 1_000_000 * m.output + Double(searches) * 0.01
    }
}

enum ClaudeError: Error, LocalizedError, Equatable {
    case noKey
    case http(Int, String)
    case refused
    case badResponse(String)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .noKey:
            return "Add your Claude API key in Me first."
        case let .http(code, message):
            let m = message.lowercased()
            if code == 401 || m.contains("invalid x-api-key") || m.contains("invalid bearer") {
                return "Anthropic did not accept the key. Check it in Me, or create a new one at platform.claude.com/settings/keys."
            }
            if m.contains("credit balance") { return "Your Anthropic account is out of credit. Add credit in the Claude Console under Billing." }
            if m.contains("not scoped to a workspace") {
                return "This key is not tied to one workspace. Enter the workspace ID in Me (Claude Console, Workspaces, ID column; it starts with wrkspc_)."
            }
            if code == 429 { return "Anthropic is rate-limiting this key right now. Try again in a minute." }
            if code == 529 || code >= 500 { return "Anthropic's servers are busy. Try again in a moment." }
            return "Claude API error \(code): \(message)"
        case .refused:
            return "Claude declined to write for this one."
        case let .badResponse(m):
            return "Unexpected answer from Claude: \(m)"
        case let .network(m):
            return "No connection: \(m)"
        }
    }
}

struct ClaudeReply {
    var text: String
    var stop: String
    var model: String
    var input = 0
    var output = 0
    var searches = 0
    var cost: Double { ClaudeModel.cost(model: model, input: input, output: output, searches: searches) }
}

/// Raw HTTP to the Messages API (there is no official Swift SDK). One request per answer, not streamed: the
/// app shows a waiting state and the whole answer arrives as one JSON document.
struct ClaudeClient {
    var config: ClaudeConfig
    var session: URLSession = .shared
    /// Seconds to wait before a retry; the tests set it to nothing.
    var pause: (Int) -> Double = { attempt in Double(2 << attempt) }

    static let apiVersion = "2026-10-21"
    static let fallbackBeta = "server-side-fallback-2026-07-01"

    /// How the key travels. The documented way is the Authorization header; x-api-key still works for older kinds
    /// of key. A key refused one way is tried the other way once, and the way that worked is remembered.
    static var useKeyHeader = false

    enum Search: Equatable { case dynamic, basic, none }

    /// The parts of a request that are dropped one at a time when the API says it cannot take them.
    struct Shape: Equatable {
        var fallbacks: Bool
        var format: Bool
        var search: Search

        /// The next thing to try after a 400 with this message, or nil when the message is about something else.
        func next(after message: String) -> Shape? {
            let m = message.lowercased()
            var s = self
            if fallbacks, m.contains("fallback") { s.fallbacks = false; return s }
            if format, m.contains("output_config") || m.contains("format") || m.contains("citation") || m.contains("schema") || m.contains("structured") {
                s.format = false
                return s
            }
            if search != .none, m.contains("web_search") || m.contains("web search") || m.contains("tool") {
                s.search = search == .dynamic ? .basic : .none
                return s
            }
            return nil
        }
    }

    func firstShape(search wanted: Bool) -> Shape {
        let haiku = config.model.contains("haiku")
        // Server-side fallbacks do not exist for Haiku; the newer web search needs Sonnet/Opus class models.
        return Shape(fallbacks: !haiku, format: true, search: !wanted || !config.webSearch ? .none : (haiku ? .basic : .dynamic))
    }

    func body(system: String, messages: [[String: Any]], effort: String, schema: [String: Any]?, shape: Shape, container: String?) -> [String: Any] {
        var output: [String: Any] = ["effort": effort]
        if shape.format, let schema = schema { output["format"] = ["type": "json_schema", "schema": schema] as [String: Any] }
        var body: [String: Any] = [
            "model": config.model,
            "max_tokens": 16000,
            "system": [["type": "text", "text": system, "cache_control": ["type": "ephemeral"]] as [String: Any]],
            "output_config": output,
            "messages": messages,
        ]
        if shape.search != .none {
            var tool: [String: Any] = ["type": shape.search == .dynamic ? "web_search_20260209" : "web_search_20250305",
                                       "name": "web_search", "max_uses": 4]
            var place: [String: Any] = ["type": "approximate", "country": config.country, "timezone": config.timeZone]
            if !config.city.trimmed.isEmpty { place["city"] = config.city.trimmed }
            tool["user_location"] = place
            body["tools"] = [tool]
        }
        if shape.fallbacks { body["fallbacks"] = "default" }
        if let c = container { body["container"] = c }
        return body
    }

    func request(path: String, method: String, shape: Shape?, timeout: TimeInterval) -> URLRequest {
        var req = URLRequest(url: URL(string: config.base + path)!, timeoutInterval: timeout)
        req.httpMethod = method
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(Self.apiVersion, forHTTPHeaderField: "anthropic-version")
        if Self.useKeyHeader {
            req.setValue(config.key, forHTTPHeaderField: "x-api-key")
        } else {
            req.setValue("Bearer " + config.key, forHTTPHeaderField: "Authorization")
        }
        if !config.workspace.trimmed.isEmpty { req.setValue(config.workspace.trimmed, forHTTPHeaderField: "anthropic-workspace-id") }
        if shape?.fallbacks == true { req.setValue(Self.fallbackBeta, forHTTPHeaderField: "anthropic-beta") }
        return req
    }

    private func perform(_ req: URLRequest) async throws -> (code: Int, json: [String: Any], retryAfter: Double?) {
        var lost = 0
        while true {
            do {
                let (data, resp) = try await session.data(for: req)
                let http = resp as? HTTPURLResponse
                let json = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any]) ?? [:]
                let after = (http?.value(forHTTPHeaderField: "retry-after")).flatMap { Double($0) }
                return (http?.statusCode ?? 0, json, after)
            } catch let e as URLError {
                // The app went to the background mid-request (he switched to the dating app): once more.
                if e.code == .networkConnectionLost, lost == 0 { lost += 1; continue }
                throw ClaudeError.network(e.localizedDescription)
            }
        }
    }

    static func message(of json: [String: Any], code: Int) -> String {
        ((json["error"] as? [String: Any])?["message"] as? String) ?? "HTTP \(code)"
    }

    /// The answer's text: what was written after the last tool result (searching leaves notes before it).
    static func finalText(_ content: [[String: Any]]) -> String {
        var lastTool = -1
        for (i, block) in content.enumerated() {
            let type = block["type"] as? String ?? ""
            if type.hasSuffix("tool_result") || type.hasSuffix("tool_use") { lastTool = i }
        }
        func texts(_ blocks: ArraySlice<[String: Any]>) -> String {
            blocks.filter { ($0["type"] as? String) == "text" }.compactMap { $0["text"] as? String }.joined()
        }
        let tail = texts(content[(lastTool + 1)...])
        return tail.trimmed.isEmpty ? texts(content[...]) : tail
    }

    /// Asks once. `content` is the user message's blocks (screenshots first, then the text).
    func send(system: String, content: [[String: Any]], effort: String, schema: [String: Any]?, search: Bool) async throws -> ClaudeReply {
        guard !config.key.isEmpty else { throw ClaudeError.noKey }
        var shape = firstShape(search: search)
        var messages: [[String: Any]] = [["role": "user", "content": content]]
        var container: String?
        var reply = ClaudeReply(text: "", stop: "", model: config.model)
        var pauses = 0, busy = 0, flips = 0, drops = 0
        while true {
            var req = request(path: "/v1/messages", method: "POST", shape: shape, timeout: 300)
            req.httpBody = try JSONSerialization.data(withJSONObject: body(system: system, messages: messages, effort: effort, schema: schema, shape: shape, container: container))
            let (code, json, retryAfter) = try await perform(req)
            if code == 200 {
                let usage = json["usage"] as? [String: Any] ?? [:]
                reply.input += (usage["input_tokens"] as? Int ?? 0) + (usage["cache_creation_input_tokens"] as? Int ?? 0) + (usage["cache_read_input_tokens"] as? Int ?? 0)
                reply.output += usage["output_tokens"] as? Int ?? 0
                reply.searches += (usage["server_tool_use"] as? [String: Any])?["web_search_requests"] as? Int ?? 0
                if let m = json["model"] as? String { reply.model = m }
                let stop = json["stop_reason"] as? String ?? ""
                let blocks = json["content"] as? [[String: Any]] ?? []
                if stop == "refusal" { throw ClaudeError.refused }
                if stop == "pause_turn", pauses < 4 {
                    // The server's search loop paused: hand its turn back unchanged and it carries on.
                    pauses += 1
                    messages.append(["role": "assistant", "content": blocks])
                    if let id = (json["container"] as? [String: Any])?["id"] as? String { container = id }
                    continue
                }
                reply.stop = stop
                reply.text = Self.finalText(blocks)
                if reply.text.trimmed.isEmpty { throw ClaudeError.badResponse("empty answer (\(stop))") }
                return reply
            }
            let message = Self.message(of: json, code: code)
            if code == 401 || code == 403, flips == 0 {
                flips += 1
                Self.useKeyHeader.toggle()
                continue
            }
            if code == 400, drops < 4, let next = shape.next(after: message) {
                drops += 1
                shape = next
                continue
            }
            if [408, 409, 429, 500, 502, 503, 504, 529].contains(code), busy < 2 {
                let wait = min(retryAfter ?? pause(busy), 20)
                busy += 1
                if wait > 0 { try await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000)) }
                continue
            }
            if flips > 0, code == 401 || code == 403 { Self.useKeyHeader.toggle() }   // neither way worked: back to the documented one
            throw ClaudeError.http(code, message)
        }
    }

    /// Asks Anthropic whether the key is accepted (free: it only lists models).
    func check() async -> Result<String, ClaudeError> {
        guard !config.key.isEmpty else { return .failure(.noKey) }
        do {
            var (code, json, _) = try await perform(request(path: "/v1/models?limit=1", method: "GET", shape: nil, timeout: 30))
            if code == 401 || code == 403 {
                Self.useKeyHeader.toggle()
                (code, json, _) = try await perform(request(path: "/v1/models?limit=1", method: "GET", shape: nil, timeout: 30))
                if code == 401 || code == 403 { Self.useKeyHeader.toggle() }
            }
            if code == 200 { return .success("Anthropic accepted the key.") }
            return .failure(.http(code, Self.message(of: json, code: code)))
        } catch let e as ClaudeError {
            return .failure(e)
        } catch {
            return .failure(.network(error.localizedDescription))
        }
    }
}

/// Builds the request for one coaching task and reads the answer.
enum Coaching {
    static func effort(for task: CoachTask) -> String {
        switch task {
        case .reply, .opener, .inbox: return "low"
        case .screenplay, .more, .situation, .flow: return "medium"
        }
    }

    static func content(text: String, jpegs: [Data]) -> [[String: Any]] {
        var blocks: [[String: Any]] = jpegs.map { jpeg in
            let source: [String: Any] = ["type": "base64", "media_type": "image/jpeg", "data": jpeg.base64EncodedString()]
            return ["type": "image", "source": source]
        }
        blocks.append(["type": "text", "text": text])
        return blocks
    }

    static func ask(_ client: ClaudeClient, task: CoachTask, me: Me, match: Match, knownNames: [String] = [], jpegs: [Data] = [],
                    situation: String = "", minutes: Int = 30, now: Date = Date()) async throws -> (answer: CoachAnswer, reply: ClaudeReply) {
        let text = Prompts.user(task: task, me: me, match: match, knownNames: knownNames, images: jpegs.count, situation: situation,
                                minutes: minutes, now: now)
        let reply = try await client.send(system: Prompts.system, content: content(text: text, jpegs: jpegs),
                                          effort: effort(for: task), schema: Prompts.schema, search: true)
        do {
            return (try AnswerParser.parse(reply.text), reply)
        } catch {
            throw ClaudeError.badResponse(String(reply.text.trimmed.prefix(160)))
        }
    }
}

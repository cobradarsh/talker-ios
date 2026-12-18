"""A stand-in for the Anthropic API on this machine, for the client tests and the simulator check.

python3 tests/mock_api.py <port>

The last part of the key picks the behaviour ("sk-ant-test-0000-<scenario>"):
  ok          a normal answer
  keyheader   refuses the Authorization header (401) and accepts x-api-key
  bad         refuses the key either way
  nofallback  400 while the request has "fallbacks" or the fallback beta header
  noformat    400 while the request has both a JSON schema and web search; then answers with prose around the JSON
  nosearch    400 while the request has any web search tool
  pause       first a paused turn (search in progress), then the answer when the turn is handed back
  refuse      stop_reason "refusal"
  busy        529 once, then a normal answer
  search      an answer after search blocks, split over two text blocks
  echo        an answer whose first reply describes the request that was sent
  slow        a normal answer after 3 seconds
"""
import json
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

ANSWER = {
    "name": "Ananya",
    "app": "Hinge",
    "profile": "",
    "transcript": [
        {"who": "me", "text": "I need to know everything about Momo."},
        {"who": "her", "text": "Haha he's 4 and named after my favourite food"},
    ],
    "facts": ["Has a beagle called Momo"],
    "read": {"temp": "warm", "note": "She answered with detail and a joke."},
    "replies": [
        {"tone": "Playful", "text": "A dog named after food. I respect the priorities.", "why": "Calls back to her answer."},
        {"tone": "Curious", "text": "Did Momo pick you or did you pick Momo?", "why": "Easy to answer."},
        {"tone": "Warm", "text": "\"He sounds like great company.\"", "why": "Kind and simple."},
    ],
    "beats": [
        {"act": "Spark", "title": "Momo's verdict", "say": "What would Momo think of me?", "why": "Keeps the joke going.",
         "branches": [{"if": "He'd like you", "then": "I'll bring a paratha."}, {"if": "A short haha", "then": "Okay, what's his best trick?"}],
         "share": "I grew up with a fish tank."},
    ],
    "next_move": "One more round on Momo, then the pottery class.",
    "avoid": "A long apology.",
    "sources": [{"title": "Beagle", "url": "https://example.com/beagle"}],
}

SEEN = {}


def message(text_blocks, stop="end_turn", model="claude-opus-5-5", searches=0, extra=None):
    body = {
        "id": "msg_mock", "type": "message", "role": "assistant", "model": model,
        "content": text_blocks, "stop_reason": stop,
        "usage": {"input_tokens": 1000, "output_tokens": 500, "cache_read_input_tokens": 200,
                  "cache_creation_input_tokens": 0, "server_tool_use": {"web_search_requests": searches}},
    }
    if extra:
        body.update(extra)
    return body


def text(s):
    return {"type": "text", "text": s}


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        sys.stderr.write("mock: " + fmt % args + "\n")

    def send(self, code, body, headers=None):
        data = json.dumps(body).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        for k, v in (headers or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(data)

    def error(self, code, msg, kind="invalid_request_error", headers=None):
        self.send(code, {"type": "error", "error": {"type": kind, "message": msg}}, headers)

    def key(self):
        auth = self.headers.get("Authorization", "")
        if auth.startswith("Bearer "):
            return auth[7:], "bearer"
        return self.headers.get("x-api-key", ""), "header"

    def allowed(self):
        key, how = self.key()
        scenario = key.rsplit("-", 1)[-1]
        if not key.startswith("sk-ant-") or scenario == "bad":
            self.error(401, "invalid x-api-key", "authentication_error")
            return None
        if scenario == "keyheader" and how == "bearer":
            self.error(401, "Invalid bearer token", "authentication_error")
            return None
        return scenario

    def do_GET(self):
        if self.path == "/health":
            return self.send(200, {"ok": True})
        if self.path.startswith("/v1/models"):
            if self.allowed() is None:
                return
            return self.send(200, {"data": [{"id": "claude-opus-5-5"}], "has_more": False})
        self.error(404, "not found", "not_found_error")

    def do_POST(self):
        length = int(self.headers.get("Content-Length", "0"))
        raw = self.rfile.read(length)
        if self.path != "/v1/messages":
            return self.error(404, "not found", "not_found_error")
        scenario = self.allowed()
        if scenario is None:
            return
        try:
            body = json.loads(raw)
        except ValueError:
            return self.error(400, "mock: body is not JSON")
        # The request must be well formed whatever the scenario.
        problems = []
        if self.headers.get("anthropic-version") != "2026-10-21":
            problems.append("anthropic-version")
        if not body.get("model", "").startswith("claude-"):
            problems.append("model")
        if not isinstance(body.get("max_tokens"), int):
            problems.append("max_tokens")
        msgs = body.get("messages") or []
        if not msgs or msgs[0].get("role") != "user" or not isinstance(msgs[0].get("content"), list):
            problems.append("messages")
        if not isinstance(body.get("system"), list):
            problems.append("system")
        effort = (body.get("output_config") or {}).get("effort")
        if effort not in ("low", "medium", "high"):
            problems.append("effort")
        for forbidden in ("temperature", "top_p", "top_k", "thinking"):
            if forbidden in body:
                problems.append(forbidden)
        if ("fallbacks" in body) != ("server-side-fallback-2026-07-01" in self.headers.get("anthropic-beta", "")):
            problems.append("fallbacks without its beta header (or the header without fallbacks)")
        if problems:
            return self.error(400, "mock: malformed request: " + ", ".join(problems))

        tools = body.get("tools") or []
        has_format = "format" in (body.get("output_config") or {})
        count = SEEN.get(scenario, 0)
        SEEN[scenario] = count + 1
        answer = json.dumps(ANSWER)

        if scenario == "nofallback" and "fallbacks" in body:
            return self.error(400, "fallbacks: Extra inputs are not permitted")
        if scenario == "noformat":
            if has_format and tools:
                return self.error(400, "output_config.format: structured outputs cannot be combined with citations")
            return self.send(200, message([text("Here is what I would send.\n\n```json\n" + answer + "\n```\nGood luck!")]))
        if scenario == "nosearch" and tools:
            return self.error(400, "tools.0: web search is not enabled for this organization (web_search)")
        if scenario == "pause":
            if len(msgs) == 1:
                return self.send(200, message([
                    {"type": "server_tool_use", "id": "srvtoolu_1", "name": "web_search", "input": {"query": "beagle facts"}},
                ], stop="pause_turn", searches=1, extra={"container": {"id": "container_mock"}}))
            ok = msgs[1].get("role") == "assistant" and msgs[1]["content"][0].get("type") == "server_tool_use" \
                and body.get("container") == "container_mock"
            if not ok:
                return self.error(400, "mock: the paused turn was not handed back unchanged")
            return self.send(200, message([text(answer)], searches=1))
        if scenario == "refuse":
            return self.send(200, message([], stop="refusal", extra={"stop_details": {"type": "refusal", "category": None}}))
        if scenario == "busy" and count == 0:
            return self.error(529, "Overloaded", "overloaded_error", {"retry-after": "0"})
        if scenario == "search":
            half = len(answer) // 2
            return self.send(200, message([
                text("Let me check that band. {\"not\": \"the answer\"}"),
                {"type": "server_tool_use", "id": "srvtoolu_1", "name": "web_search", "input": {"query": "x"}},
                {"type": "web_search_tool_result", "tool_use_id": "srvtoolu_1", "content": []},
                text(answer[:half]), text(answer[half:]),
            ], searches=2))
        if scenario == "echo":
            content = msgs[0]["content"]
            images = [b for b in content if b.get("type") == "image"]
            texts = [b.get("text", "") for b in content if b.get("type") == "text"]
            tool = tools[0] if tools else {}
            seen = {
                "tool": tool.get("type", "none"),
                "city": (tool.get("user_location") or {}).get("city", ""),
                "fallbacks": body.get("fallbacks", ""),
                "effort": effort,
                "format": has_format,
                "images": len(images),
                "jpeg": all(b["source"].get("media_type") == "image/jpeg" and b["source"].get("type") == "base64" for b in images),
                "task": "TASK" in "".join(texts) and "ABOUT HIM" in "".join(texts),
                "situation": "SITUATION\n" in "".join(texts),
                "flow": "conversation flow" in "".join(texts) and "If it goes quiet" in "".join(texts),
                "bare": "No saved chat is attached" in "".join(texts),
                "cache": body["system"][0].get("cache_control", {}).get("type", ""),
                "model": body["model"],
                "workspace": self.headers.get("anthropic-workspace-id", ""),
            }
            echoed = dict(ANSWER)
            echoed["replies"] = [{"tone": "Echo", "text": json.dumps(seen), "why": ""}]
            return self.send(200, message([text(json.dumps(echoed))], model=body["model"]))
        if scenario == "slow":
            time.sleep(3)
        return self.send(200, message([text(answer)]))


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 18765
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()

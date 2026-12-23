#!/usr/bin/env python3
"""Mock Anthropic and OpenAI compatible LLM endpoints for offline e2e tests."""

import json
import os
import sys
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LOG = os.environ.get("MOCK_LOG", "/tmp/mock-llm-requests.jsonl")
ANTHROPIC_TOKEN = os.environ.get("MOCK_ANTHROPIC_TOKEN", "test-token")
OPENAI_TOKEN = os.environ.get("MOCK_OPENAI_TOKEN", "test-key")
ANTHROPIC_REPLY = os.environ.get("MOCK_ANTHROPIC_REPLY", "OK")
OPENAI_REPLY = os.environ.get("MOCK_OPENAI_REPLY", '{"items": ["return a + b"]}')


def log_request(record):
    with open(LOG, "a", encoding="utf-8") as fh:
        fh.write(json.dumps(record) + "\n")


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, fmt, *args):
        sys.stderr.write("mock: " + fmt % args + "\n")

    def _send(self, status, content_type, body):
        data = body.encode() if isinstance(body, str) else body
        self.send_response(status)
        self.send_header("content-type", content_type)
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def _json(self, status, payload):
        self._send(status, "application/json", json.dumps(payload))

    def _record(self, body):
        log_request(
            {
                "method": self.command,
                "path": self.path,
                "headers": {k.lower(): v for k, v in self.headers.items()},
                "body": body,
            }
        )

    def do_GET(self):
        self._record({})
        if self.path.endswith("/models"):
            self._json(
                200, {"data": [{"id": "example-model", "type": "model"}]}
            )
        else:
            self._json(404, {"error": "not found"})

    def do_POST(self):
        length = int(self.headers.get("content-length", "0"))
        raw = self.rfile.read(length)
        try:
            body = json.loads(raw or b"{}")
        except ValueError:
            body = {}
        self._record(body)
        path = self.path.split("?", 1)[0]

        if path.endswith("/messages"):
            self._anthropic(body)
        elif path.endswith("/chat/completions"):
            self._openai(body)
        else:
            self._json(404, {"error": "unknown endpoint"})

    def _anthropic(self, body):
        auth = self.headers.get("authorization", "")
        if auth != f"Bearer {ANTHROPIC_TOKEN}":
            self._json(
                401,
                {
                    "type": "error",
                    "error": {"type": "authentication_error", "message": "bad token"},
                },
            )
            return
        model = body.get("model", "example-model")
        text = ANTHROPIC_REPLY
        if not body.get("stream"):
            self._json(
                200,
                {
                    "id": "msg_mock_1",
                    "type": "message",
                    "role": "assistant",
                    "model": model,
                    "content": [{"type": "text", "text": text}],
                    "stop_reason": "end_turn",
                    "stop_sequence": None,
                    "usage": {"input_tokens": 1, "output_tokens": 1},
                },
            )
            return
        events = [
            (
                "message_start",
                {
                    "type": "message_start",
                    "message": {
                        "id": "msg_mock_1",
                        "type": "message",
                        "role": "assistant",
                        "model": model,
                        "content": [],
                        "stop_reason": None,
                        "stop_sequence": None,
                        "usage": {"input_tokens": 1, "output_tokens": 1},
                    },
                },
            ),
            (
                "content_block_start",
                {
                    "type": "content_block_start",
                    "index": 0,
                    "content_block": {"type": "text", "text": ""},
                },
            ),
            (
                "content_block_delta",
                {
                    "type": "content_block_delta",
                    "index": 0,
                    "delta": {"type": "text_delta", "text": text},
                },
            ),
            ("content_block_stop", {"type": "content_block_stop", "index": 0}),
            (
                "message_delta",
                {
                    "type": "message_delta",
                    "delta": {"stop_reason": "end_turn", "stop_sequence": None},
                    "usage": {"output_tokens": 1},
                },
            ),
            ("message_stop", {"type": "message_stop"}),
        ]
        payload = "".join(
            f"event: {name}\ndata: {json.dumps(data, separators=(',', ':'))}\n\n"
            for name, data in events
        )
        self._send(200, "text/event-stream", payload)

    def _openai(self, body):
        auth = self.headers.get("authorization", "")
        if auth != f"Bearer {OPENAI_TOKEN}":
            self._json(401, {"error": {"message": "bad token"}})
            return
        model = body.get("model", "mock-model")
        if not body.get("stream"):
            self._json(
                200,
                {
                    "id": "chatcmpl_mock_1",
                    "object": "chat.completion",
                    "model": model,
                    "choices": [
                        {
                            "index": 0,
                            "message": {"role": "assistant", "content": OPENAI_REPLY},
                            "finish_reason": "stop",
                        }
                    ],
                },
            )
            return
        chunks = []
        for i in range(0, len(OPENAI_REPLY), 8):
            chunks.append(
                {
                    "id": "chatcmpl_mock_1",
                    "object": "chat.completion.chunk",
                    "model": model,
                    "choices": [
                        {
                            "index": 0,
                            "delta": {"content": OPENAI_REPLY[i : i + 8]},
                            "finish_reason": None,
                        }
                    ],
                }
            )
        chunks.append(
            {
                "id": "chatcmpl_mock_1",
                "object": "chat.completion.chunk",
                "model": model,
                "choices": [{"index": 0, "delta": {}, "finish_reason": "stop"}],
            }
        )
        payload = (
            "".join(
                f"data: {json.dumps(chunk, separators=(',', ':'))}\n\n"
                for chunk in chunks
            )
            + "data: [DONE]\n\n"
        )
        self._send(200, "text/event-stream", payload)


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 18080
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()

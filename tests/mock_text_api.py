"""Verify text and command request bodies against a loopback Telegram stub."""

import json
import os
import subprocess
import sys
import threading
from http.server import ThreadingHTTPServer

from mock_telegram import TelegramStub, message


EXPECTED = [
    ("sendMessage", {"chat_id": 42, "text": "plain 2 < 3"}),
    (
        "sendMessage",
        {
            "chat_id": "@fixture_channel",
            "text": "<b>русский &lt;&amp;&gt; &quot;test&quot;</b>",
            "parse_mode": "HTML",
            "disable_notification": False,
        },
    ),
    ("sendMessage", {"chat_id": 42, "text": "legacy reply", "reply_parameters": {"message_id": 7}}),
    (
        "sendMessage",
        {
            "chat_id": 42,
            "text": "explicit reply",
            "parse_mode": "HTML",
            "reply_parameters": {
                "message_id": 8,
                "allow_sending_without_reply": True,
                "quote": "quoted",
            },
        },
    ),
    (
        "sendMessage",
        {
            "chat_id": 42,
            "text": "cross-chat reply",
            "reply_parameters": {"message_id": 9, "chat_id": "@fixture_channel"},
        },
    ),
    (
        "editMessageText",
        {
            "chat_id": "@fixture_channel",
            "message_id": 99,
            "text": "<b>edited</b>",
            "parse_mode": "HTML",
        },
    ),
    ("deleteMessage", {"chat_id": "@fixture_channel", "message_id": 99}),
    (
        "setMyCommands",
        {
            "commands": [
                {"command": "start", "description": "Start the bot"},
                {"command": "help", "description": "Show help"},
            ],
        },
    ),
    ("setMyCommands", {"commands": []}),
    ("sendChatAction", {"chat_id": 42, "action": "typing"}),
    (
        "sendChatAction",
        {"chat_id": "@fixture_group", "action": "upload_photo", "message_thread_id": 17},
    ),
    ("sendChatAction", {"chat_id": 42, "action": "rejected"}),
    ("sendMessage", {"chat_id": -1009876543210, "text": "context answer"}),
    (
        "sendMessage",
        {
            "chat_id": -1009876543210,
            "text": "context reply",
            "reply_parameters": {"message_id": 7},
        },
    ),
]


class TextApiStub(TelegramStub):
    def do_POST(self):
        prefix = "/botTEST_ONLY/"
        if not self.path.startswith(prefix):
            self.send_json(status=404, error_code=404, description="fixture route missing")
            return
        method = self.path.removeprefix(prefix)
        fields = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        self.server.post_requests.append((method, fields))
        if method in {"sendMessage", "editMessageText"}:
            self.send_json(message(99, text=fields["text"]))
        elif fields.get("action") == "rejected":
            self.send_json(status=400, error_code=400, description="Bad action")
        elif method in {"deleteMessage", "setMyCommands", "sendChatAction"}:
            self.send_json(True)
        else:
            self.send_json(status=404, error_code=404, description="fixture route missing")


def main():
    with ThreadingHTTPServer(("127.0.0.1", 0), TextApiStub) as server:
        server.post_requests = []
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            subprocess.run(
                [sys.argv[1]],
                check=True,
                timeout=30,
                env={
                    **os.environ,
                    "MOJOGRAM_TEST_API_BASE": f"http://127.0.0.1:{server.server_port}",
                },
            )
        finally:
            server.shutdown()
            worker.join()
        assert server.post_requests == EXPECTED, server.post_requests
        print("Telegram text API integration passed")


if __name__ == "__main__":
    main()

"""Runs the Mojo integration tests against a loopback-only Telegram stub."""

import json
import os
import subprocess
import sys
import tempfile
import threading
from email import policy
from email.parser import BytesParser
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from urllib.parse import parse_qs, urlsplit


CHAT = {"id": 42, "type": "private"}
USER = {"id": 7, "is_bot": False, "first_name": "Test"}
ME = {
    "id": 999,
    "is_bot": True,
    "first_name": "Mojogram",
    "username": "FixtureBot",
    "active_usernames": ["FixtureAlias"],
}
DOWNLOAD = b"\x00a\xff\n"
UPLOAD = b"mojogram-boundary-0\x00\xff\r\n"


def message(message_id, **content):
    return {"message_id": message_id, "chat": CHAT, "from": USER, **content}


def update(update_id, **content):
    return {"update_id": update_id, "message": message(update_id, **content)}


def callback(update_id, *, callback_id="button-id", data="status", target="chat"):
    query = {"id": callback_id, "from": USER, "chat_instance": "instance", "data": data}
    if target == "inline":
        query["inline_message_id"] = "fixture-inline"
    elif target == "deleted":
        query["message"] = {"chat": CHAT, "message_id": 99, "date": 0}
    else:
        query["message"] = message(99, date=1_800_000_000)
    return {
        "update_id": update_id,
        "callback_query": query,
    }


class TelegramStub(BaseHTTPRequestHandler):
    def log_message(self, *_args):
        pass

    def send_payload(self, status, payload, content_type):
        self.send_response(status)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        try:
            self.wfile.write(payload)
        except (BrokenPipeError, ConnectionResetError):
            pass

    def send_json(self, result=None, *, status=200, **fields):
        payload = {"ok": status < 300, **fields}
        if status < 300:
            payload["result"] = result
        self.send_payload(status, json.dumps(payload).encode(), "application/json")

    def do_GET(self):
        url = urlsplit(self.path)
        if url.path == "/file/botTEST_ONLY/documents/test.bin":
            self.send_payload(200, DOWNLOAD, "application/octet-stream")
            return
        method = url.path.removeprefix("/botTEST_ONLY/")
        query = parse_qs(url.query)
        if method == "getMe":
            self.server.identity_requests += 1
            if self.server.identity_requests == 3:
                self.send_json(
                    status=503, error_code=503, description="getMe unavailable: TEST_ONLY",
                )
            else:
                self.send_json(ME)
        elif method == "getFile":
            file_id = query["file_id"][0]
            file = {
                "file_id": file_id,
                "file_unique_id": "unique",
                "file_path": "documents/test.bin",
            }
            if file_id == "doc-id":
                file["file_size"] = len(DOWNLOAD)
            self.send_json(file)
        elif method == "getUpdates":
            self.server.poll_requests.append(query)
            attempt = len(self.server.poll_requests)
            if attempt == 1:
                self.send_json(
                    status=429, error_code=429, description="slow down",
                    parameters={"retry_after": 1},
                )
            elif attempt == 2:
                self.send_json([
                    update(100, text="/start@fIxTuReAlIaS argument"),
                    update(101, text="/start@other_bot"),
                    update(102, text="/start123"),
                    update(103, text="fail"),
                    callback(104),
                ])
            elif attempt == 3:
                self.send_json([
                    {"update_id": 103, "message": message(103, text="retry")},
                    callback(104),
                    update(105, document={"file_id": "doc-id", "file_unique_id": "unique"}),
                    callback(106, callback_id="unknown", data="unknown"),
                    callback(107, callback_id="expired", data="unknown"),
                    callback(108, callback_id="menu-available", data="menu"),
                    callback(109, callback_id="menu-deleted", data="menu", target="deleted"),
                    callback(110, callback_id="menu-inline", data="menu", target="inline"),
                    {"update_id": 111},
                ])
            elif attempt == 4:
                self.send_json([update(200, text="discard me")])
            elif attempt == 5:
                self.send_json([])
            elif attempt == 6:
                self.send_json(status=401, error_code=401, description="Unauthorized")
            elif attempt == 7:
                self.send_json(status=409, error_code=409, description="Conflict")
            elif attempt == 8:
                self.send_json(
                    status=429, error_code=429, description="slow down",
                    parameters={"retry_after": 5},
                )
                # Let the client enter backoff before requesting stop.
                threading.Event().wait(0.25)
                self.server.stop_flag.touch()
            elif attempt == 9:
                # Exceeds the HTTP allowance for a zero-second Telegram poll.
                threading.Event().wait(6)
                self.send_json([])
            else:
                self.send_json(status=500, error_code=500, description="Unexpected poll")
        else:
            self.send_json(status=404, error_code=404, description="fixture route missing")

    def do_POST(self):
        method = self.path.removeprefix("/botTEST_ONLY/")
        body = self.rfile.read(int(self.headers["Content-Length"]))
        content_type = self.headers["Content-Type"]
        if content_type.startswith("multipart/form-data"):
            mime = BytesParser(policy=policy.default).parsebytes(
                f"Content-Type: {content_type}\r\n\r\n".encode() + body
            )
            fields = {}
            for part in mime.iter_parts():
                name = part.get_param("name", header="content-disposition")
                fields[name] = (part.get_filename(), part.get_payload(decode=True))
            self.server.post_requests.append((method, fields))
            self.send_json(message(99))
            return
        fields = json.loads(body)
        self.server.post_requests.append((method, fields))
        if method == "answerCallbackQuery" and fields["callback_query_id"] == "expired":
            self.send_json(status=400, error_code=400, description="query is too old")
        elif method in {"answerCallbackQuery", "deleteMessage"}:
            self.send_json(True)
        else:
            content = {"text": fields["text"]} if "text" in fields else {}
            self.send_json(message(99, **content))


def main():
    with ThreadingHTTPServer(("127.0.0.1", 0), TelegramStub) as server:
        server.poll_requests = []
        server.post_requests = []
        server.identity_requests = 0
        worker = threading.Thread(target=server.serve_forever, daemon=True)
        worker.start()
        try:
            with tempfile.TemporaryDirectory() as tmp:
                upload = Path(tmp) / "sample.bin"
                upload.write_bytes(UPLOAD)
                server.stop_flag = Path(tmp) / "stop"
                result = subprocess.run(
                    [sys.argv[1]], timeout=30,
                    env={
                        **os.environ,
                        "MOJOGRAM_TEST_API_BASE": f"http://127.0.0.1:{server.server_port}",
                        "MOJOGRAM_TEST_UPLOAD_FILE": str(upload),
                        "MOJOGRAM_TEST_STOP_PATH": str(server.stop_flag),
                    },
                    stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT,
                    text=True,
                )
                print(result.stdout, end="")
                result.check_returncode()
                assert "TEST_ONLY" not in result.stdout
                assert "Retrying getMe in 1s" in result.stdout
                assert "Retrying getUpdates in 5s" in result.stdout
                assert "Dispatch failed at update_id=103" in result.stdout
                assert "Polling stopped at offset=112" in result.stdout
        finally:
            server.shutdown()
            worker.join()
        offsets = [int(query["offset"][0]) for query in server.poll_requests]
        assert server.identity_requests == 9, server.identity_requests
        assert offsets == [0, 0, 103, -1, 201, 201, 0, 0, 0], offsets
        assert [query["timeout"] for query in server.poll_requests] == [["1"]] * 8 + [["0"]]
        assert all(
            json.loads(query["allowed_updates"][0]) == ["message", "callback_query"]
            for query in server.poll_requests
        )
        expected = [
            ("sendMessage", {
                "chat_id": 42,
                "text": "hello",
                "reply_parameters": {"message_id": 7},
                "reply_markup": {"inline_keyboard": [[{"text": "Press", "callback_data": "status"}]]},
            }),
            ("sendMessage", {"chat_id": 42, "text": "reply", "reply_parameters": {"message_id": 8}}),
            ("deleteMessage", {"chat_id": 42, "message_id": 99}),
            ("sendPhoto", {"chat_id": 42, "photo": "photo-id", "caption": "caption"}),
            ("sendDocument", {"chat_id": (None, b"42"), "document": ("sample.bin", UPLOAD)}),
            ("sendMessage", {"chat_id": 42, "text": "Как тебя зовут?"}),
            ("sendMessage", {"chat_id": 42, "text": "Тебя зовут Ada? Ответь «да» или «нет»."}),
            ("sendMessage", {"chat_id": 42, "text": "Рад знакомству, Ada!"}),
            ("sendMessage", {"chat_id": 42, "text": "Как тебя зовут?"}),
            ("sendMessage", {"chat_id": 42, "text": "Диалог отменён."}),
            ("sendMessage", {"chat_id": 42, "text": "command"}),
            ("sendMessage", {"chat_id": 42, "text": "/start123"}),
            ("sendMessage", {"chat_id": 42, "text": "retry"}),
            ("answerCallbackQuery", {"callback_query_id": "button-id", "text": "ack"}),
            ("editMessageText", {"chat_id": 42, "message_id": 99, "text": "clicked"}),
            ("sendDocument", {"chat_id": 42, "document": "doc-id"}),
            ("answerCallbackQuery", {"callback_query_id": "unknown"}),
            ("answerCallbackQuery", {"callback_query_id": "expired"}),
            ("answerCallbackQuery", {"callback_query_id": "menu-available"}),
            ("editMessageText", {"chat_id": 42, "message_id": 99, "text": "Бот работает"}),
            ("answerCallbackQuery", {"callback_query_id": "menu-deleted"}),
            ("answerCallbackQuery", {"callback_query_id": "menu-inline"}),
        ]
        assert server.post_requests == expected, server.post_requests
        print("Telegram mock integration passed")


if __name__ == "__main__":
    main()

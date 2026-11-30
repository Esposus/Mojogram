from std.time import time

from emberjson import Array, Object, Value, from_json
from floki.headers import Headers
from floki.response import Response
from floki.session import Session
from floki.timeout import Timeout

from .errors import TelegramError
from .files import _multipart, _safe_file_path
from .message_options import BotCommand, ChatId, ParseMode, ReplyParameters, TextOptions
from .state import MemoryStorage
from .types import (
    BotFullInfo,
    InlineKeyboardMarkup,
    Message,
    MessageId,
    TelegramResponse,
    TelegramFile,
    Update,
    User,
)


def _decode_response[
    T: Defaultable & Copyable & Deinitable
](status: Int, body: String, method: String, token: String) raises TelegramError -> T:
    var data: TelegramResponse[T]
    try:
        data = from_json[TelegramResponse[T]](body)
    except:
        if status < 200 or status >= 300:
            raise TelegramError(
                "http", method.copy(), status, None, "Invalid error response", 0
            )
        raise TelegramError(
            "decode", method.copy(), status, None, "Invalid Telegram JSON response", 0
        )

    if not data.ok or status < 200 or status >= 300:
        var description = data.description.or_else("Telegram rejected the request")
        if token != "":
            description = description.replace(token, "[REDACTED]")
        var retry_after = 0
        if data.parameters:
            retry_after = data.parameters.value().retry_after.or_else(0)
        raise TelegramError(
            "api" if not data.ok else "http",
            method.copy(),
            status,
            data.error_code,
            description^,
            retry_after,
        )
    if not data.result:
        raise TelegramError("decode", method.copy(), status, None, "Missing result", 0)
    return data.result.value().copy()


struct Bot:
    """Provides synchronous access to the Telegram Bot API."""

    var client: Session
    var token: String
    var _api_base: String
    var user_id: Optional[Int]
    var dialogs: MemoryStorage

    def __init__(
        out self,
        var token: String,
        api_base: String = "https://api.telegram.org",
    ) raises:
        self.client = Session(
            allow_redirects=False, timeout=Timeout(connect=5.0, total=90.0)
        )
        self._api_base = api_base.copy()
        self.user_id = None
        self.dialogs = MemoryStorage()
        self.token = token^

    def _api_url(self) -> String:
        return self._api_base + "/bot" + self.token + "/"

    def _decode[
        T: Defaultable & Copyable & Deinitable
    ](self, response: Response, method: String) raises TelegramError -> T:
        var status = Int(response.status.code)
        var body: String
        try:
            body = String(response.as_text())
        except:
            var kind = "decode" if status >= 200 and status < 300 else "http"
            raise TelegramError(
                kind^, method.copy(), status, None, "Unreadable response body", 0
            )
        return _decode_response[T](status, body, method, self.token)

    def _get[
        T: Defaultable & Copyable & Deinitable
    ](
        mut self,
        method: String,
        query: Dict[String, String] = {},
        *,
        total_timeout: Optional[Float64] = None,
    ) raises TelegramError -> T:
        var response: Response
        var previous_timeout = self.client.timeout.total
        if total_timeout and total_timeout.value() > 0.0:
            var requested = total_timeout.value()
            var configured = previous_timeout.or_else(requested)
            self.client.timeout.total = (
                min(requested, configured) if configured > 0.0 else requested
            )
        try:
            response = self.client.get(self._api_url() + method, query_parameters=query)
        except:
            raise TelegramError(
                "transport", method.copy(), 0, None, "HTTP request failed", 0
            )
        finally:
            self.client.timeout.total = previous_timeout
        return self._decode[T](response, method)

    def _post[
        T: Defaultable & Copyable & Deinitable
    ](
        mut self, method: String, data: Object, *, retry_rate_limit: Bool = False
    ) raises TelegramError -> T:
        for attempt in range(3 if retry_rate_limit else 1):
            var response: Response
            try:
                response = self.client.post(self._api_url() + method, data=data.copy())
            except:
                raise TelegramError(
                    "transport", method.copy(), 0, None, "HTTP request failed", 0
                )

            try:
                return self._decode[T](response, method)
            except error:
                if (
                    retry_rate_limit
                    and attempt < 2
                    and error.is_rate_limit()
                    and error.retry_after > 0
                ):
                    time.sleep(Float64(error.retry_after))
                    continue
                raise error^
        raise TelegramError("api", method.copy(), 0, None, "Retry limit exceeded", 0)

    def get_updates(
        mut self, offset: Int = 0, timeout_seconds: Int = 60
    ) raises TelegramError -> List[Update]:
        """Gets pending updates using Telegram long polling."""
        return self._get[List[Update]](
            "getUpdates",
            {
                "offset": String(offset),
                "timeout": String(timeout_seconds),
                "allowed_updates": '["message","callback_query"]',
            },
            total_timeout=Float64(max(timeout_seconds, 0)) + 5.0,
        )

    def get_me(mut self) raises TelegramError -> User:
        """Returns the legacy User view of the bot identity."""
        var user = self._get[User]("getMe")
        self.user_id = user.id
        return user^

    def get_me_info(
        mut self, *, total_timeout: Optional[Float64] = None
    ) raises TelegramError -> BotFullInfo:
        """Returns the full bot identity, capabilities and active usernames."""
        var identity = self._get[BotFullInfo]("getMe", total_timeout=total_timeout)
        self.user_id = identity.id
        return identity^

    def _add_keyboard(
        self, mut data: Object, method: String, keyboard: Optional[InlineKeyboardMarkup]
    ) raises TelegramError:
        if not keyboard:
            return
        var rows = Array()
        for row in keyboard.value().inline_keyboard:
            var buttons = Array()
            for button in row:
                var size = button.callback_data.byte_length()
                if size < 1 or size > 64:
                    raise TelegramError(
                        "input",
                        method.copy(),
                        0,
                        None,
                        "callback_data must be 1–64 bytes",
                        0,
                    )
                var fields: Object = {
                    "text": button.text,
                    "callback_data": button.callback_data,
                }
                buttons.append(Value(fields^))
            rows.append(Value(buttons^))
        var markup = Object()
        markup["inline_keyboard"] = Value(rows^)
        data["reply_markup"] = Value(markup^)

    def send_message(
        mut self,
        chat_id: ChatId,
        text: String,
        *,
        keyboard: Optional[InlineKeyboardMarkup] = None,
        reply_to: Optional[Int] = None,
        options: TextOptions = TextOptions(),
        reply_parameters: Optional[ReplyParameters] = None,
    ) raises TelegramError -> Message:
        """Sends a text message with optional formatting, reply, and buttons."""
        var data: Object = {"chat_id": chat_id._to_json(), "text": text}
        options._add_to(data)
        if reply_parameters:
            if reply_to:
                raise TelegramError(
                    "input", "sendMessage", 0, None, "Specify one reply target", 0
                )
            data["reply_parameters"] = reply_parameters.value()._to_json()
        elif reply_to:
            data["reply_parameters"] = ReplyParameters(reply_to.value())._to_json()
        self._add_keyboard(data, "sendMessage", keyboard)
        return self._post[Message]("sendMessage", data)

    def reply_text(
        mut self,
        chat_id: ChatId,
        reply_message_id: Int,
        text: String,
        *,
        keyboard: Optional[InlineKeyboardMarkup] = None,
        options: TextOptions = TextOptions(),
    ) raises TelegramError -> Message:
        """Sends a text reply to a message in the same chat."""
        return self.send_message(
            chat_id, text, keyboard=keyboard, reply_to=reply_message_id, options=options
        )

    def reply_text(
        mut self,
        chat_id: ChatId,
        reply_parameters: ReplyParameters,
        text: String,
        *,
        keyboard: Optional[InlineKeyboardMarkup] = None,
        options: TextOptions = TextOptions(),
    ) raises TelegramError -> Message:
        """Sends a text reply with explicit Telegram reply parameters."""
        return self.send_message(
            chat_id,
            text,
            keyboard=keyboard,
            options=options,
            reply_parameters=reply_parameters.copy(),
        )

    def edit_message_text(
        mut self,
        chat_id: ChatId,
        message_id: Int,
        text: String,
        *,
        keyboard: Optional[InlineKeyboardMarkup] = None,
        parse_mode: Optional[ParseMode] = None,
    ) raises TelegramError -> Message:
        """Edits a message previously sent by the bot in a chat."""
        var data: Object = {
            "chat_id": chat_id._to_json(),
            "message_id": message_id,
            "text": text,
        }
        if parse_mode:
            data["parse_mode"] = parse_mode.value()._to_json()
        self._add_keyboard(data, "editMessageText", keyboard)
        return self._post[Message]("editMessageText", data)

    def delete_message(
        mut self, chat_id: ChatId, message_id: Int
    ) raises TelegramError -> Bool:
        """Deletes a chat message if Telegram permits the bot to do so."""
        return self._post[Bool](
            "deleteMessage", {"chat_id": chat_id._to_json(), "message_id": message_id}
        )

    def set_my_commands(
        mut self, commands: List[BotCommand]
    ) raises TelegramError -> Bool:
        """Replaces the default command list displayed by Telegram clients."""
        var entries = Array()
        for command in commands:
            var entry: Object = {
                "command": command.command,
                "description": command.description,
            }
            entries.append(Value(entry^))
        return self._post[Bool]("setMyCommands", {"commands": Value(entries^)})

    def send_chat_action(
        mut self,
        chat_id: ChatId,
        action: String = "typing",
        *,
        message_thread_id: Optional[Int] = None,
    ) raises TelegramError -> Bool:
        """Displays a temporary activity status in a supported chat."""
        var data: Object = {"chat_id": chat_id._to_json(), "action": action}
        if message_thread_id:
            data["message_thread_id"] = Value(message_thread_id.value())
        return self._post[Bool]("sendChatAction", data)

    def answer_callback_query(
        mut self, callback_id: String, text: Optional[String] = None
    ) raises TelegramError -> Bool:
        """Acknowledges a callback and optionally displays a notification."""
        var data: Object = {"callback_query_id": callback_id}
        if text:
            data["text"] = Value(text.value().copy())
        return self._post[Bool]("answerCallbackQuery", data)

    def copy_message(
        mut self, chat_id: Int, from_chat_id: Int, message_id: Int
    ) raises TelegramError -> Int:
        var copied = self._post[MessageId](
            "copyMessage",
            {
                "chat_id": chat_id,
                "from_chat_id": from_chat_id,
                "message_id": message_id,
            },
            retry_rate_limit=True,
        )
        return copied.message_id

    def forward_message(
        mut self, chat_id: Int, from_chat_id: Int, message_id: Int
    ) raises TelegramError -> Message:
        return self._post[Message](
            "forwardMessage",
            {
                "chat_id": chat_id,
                "from_chat_id": from_chat_id,
                "message_id": message_id,
            },
            retry_rate_limit=True,
        )

    def send_photo(
        mut self, chat_id: Int, file_id: String, *, caption: Optional[String] = None
    ) raises TelegramError -> Message:
        """Sends a photo by an existing Telegram file ID."""
        return self._send_media("sendPhoto", "photo", chat_id, file_id, caption)

    def send_document(
        mut self, chat_id: Int, file_id: String, *, caption: Optional[String] = None
    ) raises TelegramError -> Message:
        """Sends a document by an existing Telegram file ID."""
        return self._send_media("sendDocument", "document", chat_id, file_id, caption)

    def _send_media(
        mut self,
        method: String,
        key: String,
        chat_id: Int,
        file_id: String,
        caption: Optional[String],
    ) raises TelegramError -> Message:
        var data: Object = {"chat_id": chat_id}
        data[key.copy()] = Value(file_id.copy())
        if caption:
            data["caption"] = Value(caption.value().copy())
        return self._post[Message](method, data)

    def upload_photo(
        mut self,
        chat_id: Int,
        path: String,
        *,
        filename: String = "photo",
        max_bytes: Int = 10_000_000,
    ) raises TelegramError -> Message:
        """Uploads a local photo as multipart form data."""
        return self._upload("sendPhoto", "photo", chat_id, path, filename, max_bytes)

    def upload_document(
        mut self,
        chat_id: Int,
        path: String,
        *,
        filename: String = "document",
        max_bytes: Int = 50_000_000,
    ) raises TelegramError -> Message:
        """Uploads a local document as multipart form data."""
        return self._upload(
            "sendDocument", "document", chat_id, path, filename, max_bytes
        )

    def _upload(
        mut self,
        method: String,
        field: String,
        chat_id: Int,
        path: String,
        filename: String,
        max_bytes: Int,
    ) raises TelegramError -> Message:
        var headers = Headers()
        var body = _multipart(headers, chat_id, field, path, filename, max_bytes)
        var response: Response
        try:
            response = self.client.post(
                self._api_url() + method, data=Span(body), headers=headers^
            )
        except:
            raise TelegramError(
                "transport", method.copy(), 0, None, "HTTP upload failed", 0
            )
        return self._decode[Message](response, method)

    def get_file(mut self, file_id: String) raises TelegramError -> TelegramFile:
        """Obtains a Telegram file's metadata and download path."""
        return self._get[TelegramFile]("getFile", {"file_id": file_id.copy()})

    def download_file(
        mut self, file_id: String, *, max_bytes: Int = 20_000_000
    ) raises TelegramError -> List[Byte]:
        """Downloads and returns at most max_bytes bytes."""
        if max_bytes <= 0:
            raise TelegramError(
                "input", "download", 0, None, "Invalid download limit", 0
            )
        var file = self.get_file(file_id)
        if not file.file_path or not _safe_file_path(file.file_path.value()):
            raise TelegramError(
                "decode", "download", 0, None, "Invalid Telegram file path", 0
            )
        if file.file_size and file.file_size.value() > max_bytes:
            raise TelegramError(
                "input", "download", 0, None, "File exceeds download limit", 0
            )

        var response: Response
        try:
            self.client.raise_if_error(
                self.client.easy.max_filesize(max_bytes), "Maximum file size"
            )
            response = self.client.get(
                self._api_base + "/file/bot" + self.token + "/" + file.file_path.value()
            )
        except:
            raise TelegramError(
                "transport",
                "download",
                0,
                None,
                "HTTP download failed or exceeded limit",
                0,
            )

        var status = Int(response.status.code)
        if status < 200 or status >= 300:
            raise TelegramError(
                "http", "download", status, None, "Telegram file download failed", 0
            )
        if response.content_length() > max_bytes:
            raise TelegramError(
                "input", "download", status, None, "File exceeds download limit", 0
            )
        return response^.take_body()

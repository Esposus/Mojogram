"""Parameters for sending messages and configuring commands."""

from std.utils import Variant

from emberjson import Object, Value


struct ChatId(Copyable):
    """A numeric chat ID or an @username supported by a Telegram method."""

    var _value: Variant[Int, String]

    @implicit
    def __init__(out self, id: Int):
        self._value = Variant[Int, String](id)

    def __init__(out self, name: String):
        self._value = Variant[Int, String](name.copy())

    def _to_json(self) -> Value:
        if self._value.isa[Int]():
            return Value(self._value[Int])
        return Value(self._value[String].copy())


@fieldwise_init
struct ParseMode(ImplicitlyCopyable):
    """Selects Telegram's text formatting mode."""

    comptime HTML = Self("HTML")

    var _name: StaticString

    def _to_json(self) -> Value:
        return Value(String(self._name))


struct TextOptions(Copyable):
    """Optional formatting and notification settings for a text message."""

    var parse_mode: Optional[ParseMode]
    var disable_notification: Optional[Bool]

    def __init__(
        out self,
        *,
        parse_mode: Optional[ParseMode] = None,
        disable_notification: Optional[Bool] = None,
    ):
        self.parse_mode = parse_mode
        self.disable_notification = disable_notification

    def _add_to(self, mut data: Object):
        if self.parse_mode:
            data["parse_mode"] = self.parse_mode.value()._to_json()
        if self.disable_notification:
            data["disable_notification"] = Value(self.disable_notification.value())


struct ReplyParameters(Copyable):
    """References a message, with optional cross-chat addressing and a quote."""

    var message_id: Int
    var chat_id: Optional[ChatId]
    var allow_sending_without_reply: Optional[Bool]
    var quote: Optional[String]

    def __init__(
        out self,
        message_id: Int,
        *,
        var chat_id: Optional[ChatId] = None,
        allow_sending_without_reply: Optional[Bool] = None,
        var quote: Optional[String] = None,
    ):
        self.message_id = message_id
        self.chat_id = chat_id^
        self.allow_sending_without_reply = allow_sending_without_reply
        self.quote = quote^

    def _to_json(self) -> Value:
        var data: Object = {"message_id": self.message_id}
        if self.chat_id:
            data["chat_id"] = self.chat_id.value()._to_json()
        if self.allow_sending_without_reply:
            data["allow_sending_without_reply"] = Value(
                self.allow_sending_without_reply.value()
            )
        if self.quote:
            data["quote"] = Value(self.quote.value().copy())
        return Value(data^)


@fieldwise_init
struct BotCommand(Copyable):
    """A command name without a slash and its description in the Telegram menu."""

    var command: String
    var description: String


def escape_html(text: String) -> String:
    """Escapes untrusted text before inserting it into Telegram HTML markup."""
    return (
        text.replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace('"', "&quot;")
    )

from .client import Bot
from .types import Update


comptime Handler = def(mut Bot, Update) raises thin -> None
comptime UpdateFilter = def(Update) thin -> Bool


@fieldwise_init
struct Command(Copyable):
    """Contains the parsed name, optional username, and arguments."""

    var name: String
    var username: String
    var arguments: String


def _space(byte: UInt8) -> Bool:
    return byte == 32 or (byte >= 9 and byte <= 13)


def _command_char(byte: UInt8) -> Bool:
    return (
        (byte >= 65 and byte <= 90)
        or (byte >= 97 and byte <= 122)
        or (byte >= 48 and byte <= 57)
        or byte == 95
    )


def parse_command(text: String) -> Optional[Command]:
    """Parses a slash command at the beginning of a message."""
    var bytes = text.as_bytes()
    if len(bytes) < 2 or bytes[0] != 47:
        return None

    var i = 1
    while i < len(bytes) and _command_char(bytes[i]):
        i += 1
    if i == 1:
        return None
    var name_end = i

    var username = String()
    if i < len(bytes) and bytes[i] == 64:
        i += 1
        var start = i
        while i < len(bytes) and _command_char(bytes[i]):
            i += 1
        if i == start:
            return None
        username = String(StringSlice(unsafe_from_utf8=bytes[start:i])).lower()
    if i < len(bytes) and not _space(bytes[i]):
        return None
    while i < len(bytes) and _space(bytes[i]):
        i += 1
    return Command(
        String(StringSlice(unsafe_from_utf8=bytes[1:name_end])).lower(),
        username^,
        String(StringSlice(unsafe_from_utf8=bytes[i:])),
    )


def _message_command(update: Update) -> Optional[Command]:
    if update.message:
        ref text = update.message.value().text
        if text:
            return parse_command(text.value())
    return None


def _addresses_bot(
    command: Command, bot_username: String, bot_aliases: List[String]
) -> Bool:
    if command.username == "" or command.username == bot_username.lower():
        return True
    for alias in bot_aliases:
        if command.username == alias.lower():
            return True
    return False


@fieldwise_init
struct CommandRoute(Copyable):
    var command: String
    var handler: Handler


struct MessageFilter(Copyable):
    """Combines configured conditions and an optional predicate with AND."""

    var text: Optional[String]
    var chat_id: Optional[Int]
    var user_id: Optional[Int]
    var predicate: Optional[UpdateFilter]

    def __init__(
        out self,
        *,
        var text: Optional[String] = None,
        chat_id: Optional[Int] = None,
        user_id: Optional[Int] = None,
        predicate: Optional[UpdateFilter] = None,
    ):
        self.text = text^
        self.chat_id = chat_id
        self.user_id = user_id
        self.predicate = predicate

    def matches(self, update: Update) -> Bool:
        if not update.message:
            return False
        ref message = update.message.value()
        if self.text and (
            not message.text or message.text.value() != self.text.value()
        ):
            return False
        if self.chat_id and message.chat.id != self.chat_id.value():
            return False
        if self.user_id and (
            not message.`from` or message.`from`.value().id != self.user_id.value()
        ):
            return False
        if self.predicate:
            return self.predicate.value()(update)
        return True


@fieldwise_init
struct MessageRoute(Copyable):
    var handler: Handler
    var filter: MessageFilter


@fieldwise_init
struct CallbackRoute(Copyable):
    var handler: Handler
    var data: Optional[String]


struct Router(Copyable):
    """Routes updates using first-match semantics."""

    var commands: List[CommandRoute]
    var messages: List[MessageRoute]
    var callbacks: List[CallbackRoute]

    def __init__(out self):
        self.commands = List[CommandRoute]()
        self.messages = List[MessageRoute]()
        self.callbacks = List[CallbackRoute]()

    def on_command(mut self, command: String, handler: Handler):
        """Registers a case-insensitive command name with or without a slash."""
        self.commands.append(
            CommandRoute(String(command.removeprefix("/")).lower(), handler)
        )

    def on_message(
        mut self, handler: Handler, var filter: MessageFilter = MessageFilter()
    ):
        """Registers a handler for text or other message content."""
        self.messages.append(MessageRoute(handler, filter^))

    def on_callback(mut self, handler: Handler, var data: Optional[String] = None):
        """Registers a callback handler, optionally matching data exactly."""
        self.callbacks.append(CallbackRoute(handler, data^))

    def dispatch(
        self,
        mut bot: Bot,
        update: Update,
        bot_username: String = "",
        bot_aliases: List[String] = [],
    ) raises -> Bool:
        """Runs the first matching handler, giving commands precedence over messages."""
        if update.callback_query:
            return self._dispatch_callback(bot, update)

        if not update.message:
            return False
        var parsed = _message_command(update)
        if parsed:
            ref command = parsed.value()
            if not _addresses_bot(command, bot_username, bot_aliases):
                return False
            if self._dispatch_command(bot, update, command.name):
                return True
        return self._dispatch_message(bot, update)

    def _dispatch_command(
        self, mut bot: Bot, update: Update, name: String
    ) raises -> Bool:
        for route in self.commands:
            if route.command == name:
                route.handler(bot, update)
                return True
        return False

    def _dispatch_message(self, mut bot: Bot, update: Update) raises -> Bool:
        for route in self.messages:
            if route.filter.matches(update):
                route.handler(bot, update)
                return True
        return False

    def _dispatch_callback(self, mut bot: Bot, update: Update) raises -> Bool:
        ref callback = update.callback_query.value()
        for route in self.callbacks:
            if not route.data or (
                callback.data and callback.data.value() == route.data.value()
            ):
                route.handler(bot, update)
                return True
        return False

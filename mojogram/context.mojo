from .client import Bot
from .errors import TelegramError
from .types import Message


struct MessageContext[bot_origin: MutOrigin]:
    """Send text to the chat of an incoming message through a borrowed bot."""

    var _bot: Pointer[Bot, Self.bot_origin]
    var _chat_id: Int
    var _message_id: Int

    def __init__(out self, ref[Self.bot_origin] bot: Bot, message: Message):
        self._bot = Pointer(to=bot)
        self._chat_id = message.chat.id
        self._message_id = message.message_id

    def answer(mut self, text: String) raises TelegramError -> Message:
        """Send a new message in the same chat."""
        return self._bot[].send_message(self._chat_id, text)

    def reply(mut self, text: String) raises TelegramError -> Message:
        """Reply to the incoming message in the same chat."""
        return self._bot[].reply_text(self._chat_id, self._message_id, text)

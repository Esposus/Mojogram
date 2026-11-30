"""In-memory state for multi-step conversations."""


@fieldwise_init
struct DialogState(Copyable):
    var step: String
    var data: Dict[String, String]


struct MemoryStorage:
    """Stores dialog state per bot, chat, and user until the process restarts."""

    var _states: Dict[String, DialogState]

    def __init__(out self):
        self._states = Dict[String, DialogState]()

    def _key(self, bot_id: Int, chat_id: Int, user_id: Int) -> String:
        return String(t"{bot_id}/{chat_id}/{user_id}")

    def get(self, bot_id: Int, chat_id: Int, user_id: Int) -> Optional[DialogState]:
        return self._states.get(self._key(bot_id, chat_id, user_id))

    def set(mut self, bot_id: Int, chat_id: Int, user_id: Int, var state: DialogState):
        self._states[self._key(bot_id, chat_id, user_id)] = state^

    def clear(mut self, bot_id: Int, chat_id: Int, user_id: Int) raises:
        var key = self._key(bot_id, chat_id, user_id)
        if key in self._states:
            _ = self._states.pop(key)

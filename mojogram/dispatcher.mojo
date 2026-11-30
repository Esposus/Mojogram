"""Routes updates across ordered routers."""

from .client import Bot
from .router import Router, _addresses_bot, _message_command
from .types import Update


struct Dispatcher:
    var routers: List[Router]

    def __init__(out self):
        self.routers = List[Router]()

    def include_router(mut self, var router: Router):
        self.routers.append(router^)

    def dispatch(
        self,
        mut bot: Bot,
        update: Update,
        bot_username: String = "",
        bot_aliases: List[String] = [],
    ) raises -> Bool:
        """Runs the first match, searching commands before message routes.

        An unmatched callback gets a blank acknowledgment and returns False.
        Matched handlers are responsible for acknowledging their own callbacks.
        """
        if update.callback_query:
            for router in self.routers:
                if router._dispatch_callback(bot, update):
                    return True
            try:
                _ = bot.answer_callback_query(update.callback_query.value().id)
            except error:
                # Telegram can reject an expired or invalid callback ID.
                if error.code.or_else(0) != 400:
                    raise error
            return False

        if not update.message:
            return False
        var parsed = _message_command(update)
        if parsed:
            ref command = parsed.value()
            if not _addresses_bot(command, bot_username, bot_aliases):
                return False
            for router in self.routers:
                if router._dispatch_command(bot, update, command.name):
                    return True

        for router in self.routers:
            if router._dispatch_message(bot, update):
                return True
        return False

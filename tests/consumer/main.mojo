from mojogram import (
    Bot,
    ChatId,
    Dispatcher,
    MessageContext,
    Polling,
    PollingOptions,
    ReplyParameters,
    Router,
    TextOptions,
    Update,
)
from mojogram.router import Handler


def reply(mut bot: Bot, update: Update) raises:
    ref message = update.message.value()
    var context = MessageContext(bot, message)
    _ = context.answer("Message received")
    _ = bot.send_message(
        ChatId(message.chat.id),
        "Reply",
        options=TextOptions(disable_notification=True),
        reply_parameters=ReplyParameters(message.message_id),
    )


def main() raises:
    var handler: Handler = reply
    var router = Router()
    router.on_command("start", handler)
    var dispatcher = Dispatcher()
    dispatcher.include_router(router^)
    var polling = Polling(Bot("TEST_ONLY"), dispatcher^)
    polling.start(options=PollingOptions(max_batches=0))
    print("Installed Mojogram consumer passed")

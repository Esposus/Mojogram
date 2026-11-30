from std.os import getenv

from mojogram import Bot, Dispatcher, Polling, Router, Update
from mojogram.context import MessageContext


def start(mut bot: Bot, update: Update) raises:
    var message = MessageContext(bot, update.message.value())
    _ = message.answer("Send a text message and I'll reply to it.")


def echo(mut bot: Bot, update: Update) raises:
    ref incoming = update.message.value()
    if not incoming.text:
        return
    var message = MessageContext(bot, incoming)
    _ = message.reply(incoming.text.value())


def main() raises:
    var token = getenv("TOKEN")
    if token == "":
        raise Error("Set the TOKEN environment variable before starting the bot")

    var bot = Bot(token^)
    var router = Router()
    router.on_command("start", start)
    router.on_message(echo)

    var dispatcher = Dispatcher()
    dispatcher.include_router(router^)
    var polling = Polling(bot^, dispatcher^)
    polling.start()
